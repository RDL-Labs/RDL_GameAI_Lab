// Observer-only comparison of completed runs. No runtime imports or replay.
// node compare_activity.cjs BASELINE_RUN CURRENT_RUN OUTPUT_JSON
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const [baselineRoot, currentRoot, outputPath] = process.argv.slice(2);
if (!outputPath) throw new Error('usage: compare_activity.cjs BASELINE_RUN CURRENT_RUN OUTPUT_JSON');
if (fs.existsSync(outputPath)) throw new Error(`output already exists: ${outputPath}`);
const read = file => JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
const add = (object, key, amount = 1) => { object[key] = (object[key] ?? 0) + amount; };
const sum = values => values.reduce((total, value) => total + value, 0);
const difference = (after = {}, before = {}) => Object.fromEntries(
  [...new Set([...Object.keys(after), ...Object.keys(before)])].map(key => [key, (after[key] ?? 0) - (before[key] ?? 0)]));
const tally = (rows, key) => { const counts = {}; for (const row of rows) add(counts, key(row)); return counts; };
const range = values => values.length ? {min: Math.min(...values), max: Math.max(...values), median: [...values].sort((a, b) => a - b)[Math.floor(values.length / 2)]} : null;
const bodyBrief = body => Object.fromEntries(['alive', 'incapacitated', 'sugar', 'fat', 'tissue', 'amino', 'energy', 'body_demand', 'activity_capacity'].map(key => [key, body?.[key] ?? null]));
const snapshotBrief = physical => ({
  position: physical?.position,
  personal_stock: physical?.personal_stock,
  personal_stock_total: Array.isArray(physical?.personal_stock) ? sum(physical.personal_stock) : (typeof physical?.personal_stock === 'number' ? physical.personal_stock : null),
  inventory: physical?.inventory,
  body: bodyBrief(physical?.body),
});

function summarize(root) {
  const input = read(path.join(root, 'input.json'));
  const conditions = read(path.join(root, 'conditions.json'));
  const completion = read(path.join(root, 'completed.json'));
  assert.equal(completion.completed, true, `${root}: completion flag`);
  const result = read(path.join(root, 'run/result.json'));
  assert.equal(result.daily.length, conditions.requested_days, `${root}: days`);
  assert.equal(completion.completed_days, conditions.requested_days, `${root}: completed days`);
  const actors = input.scene.experimental_actor_ids;
  const dayUs = input.clock.day_us;
  assert.equal(result.ended_us, result.daily.length * dayUs, `${root}: final clock`);
  const days = [];
  for (let dayIndex = 0; dayIndex < result.daily.length; dayIndex++) {
    const daily = result.daily[dayIndex];
    const previous = result.daily[dayIndex - 1];
    const startUs = dayIndex * dayUs;
    const endUs = startUs + dayUs;
    const actorRows = {};
    for (const actor of actors) {
      // assist_feed is an auxiliary receipt, not an action transition.
      const events = result.events.filter(event => event.actor === actor && event.action !== 'assist_feed');
      const counters = difference(daily.counts[actor], previous?.counts?.[actor]);
      const actionSeconds = {}, purposeSeconds = {}, statusSeconds = {}, restMethodSeconds = {};
      const eventReceipts = {};
      for (let eventIndex = 0; eventIndex < events.length; eventIndex++) {
        const event = events[eventIndex];
        const fromUs = Math.max(startUs, event.us);
        const toUs = Math.min(endUs, events[eventIndex + 1]?.us ?? result.ended_us);
        if (event.us >= startUs && event.us < endUs) add(eventReceipts, `${event.action}|${event.status}`);
        if (toUs <= fromUs) continue;
        const seconds = (toUs - fromUs) / 1e6;
        add(actionSeconds, event.action, seconds);
        add(purposeSeconds, `${event.action}|${event.purpose_family ?? 'none'}`, seconds);
        add(statusSeconds, `${event.action}|${event.status}`, seconds);
        if (event.action === 'rest') add(restMethodSeconds, event.method ?? 'none', seconds);
      }
      for (const action of new Set([...Object.keys(counters), ...Object.keys(actionSeconds)])) {
        assert.equal(actionSeconds[action] ?? 0, counters[action] ?? 0, `${root}/${dayIndex + 1}/${actor}/${action}`);
      }
      assert.equal(sum(Object.values(actionSeconds)), dayUs / 1e6, `${root}/${dayIndex + 1}/${actor}: full day`);
      const first = result.day_starts[dayIndex][actor];
      const final = daily.physical[actor];
      actorRows[actor] = {
        counts: counters,
        action_purpose_seconds: purposeSeconds,
        action_status_seconds: statusSeconds,
        rest_method_seconds: restMethodSeconds,
        transition_receipts: eventReceipts,
        pickup_success_ticks: statusSeconds['pickup|picked_up'] ?? 0,
        pickup_not_found_ticks: statusSeconds['pickup|not_found'] ?? 0,
        fish_success_ticks: statusSeconds['fish|picked_up'] ?? 0,
        fish_no_catch_ticks: statusSeconds['fish|no_catch'] ?? 0,
        ate_ticks: statusSeconds['eat|ate'] ?? 0,
        home_activity: daily.home_activity?.actors?.[actor] ?? null,
        start: snapshotBrief(first),
        end: snapshotBrief(final),
        night: daily.night_activity?.[actor] ?? null,
        house_attention_delta: Object.fromEntries(['sleep_ticks', 'travel_ticks', 'idle_ticks', 'entries'].map(key => [key, (final.house_attention?.[key] ?? 0) - (first.house_attention?.[key] ?? 0)])),
        house_wakeups_delta: difference(final.house_attention?.wakeups, first.house_attention?.wakeups),
      };
    }
    const countTotals = {}, statusTotals = {}, purposeTotals = {}, nightCognitionTotals = {}, homeActivityTotals = {};
    for (const row of Object.values(actorRows)) {
      for (const [key, value] of Object.entries(row.counts)) add(countTotals, key, value);
      for (const [key, value] of Object.entries(row.action_status_seconds)) add(statusTotals, key, value);
      for (const [key, value] of Object.entries(row.action_purpose_seconds)) add(purposeTotals, key, value);
      for (const [key, value] of Object.entries(row.night?.cognition ?? {})) add(nightCognitionTotals, key, value);
      for (const [key, value] of Object.entries(row.home_activity ?? {})) if (typeof value === 'number') add(homeActivityTotals, key, value);
    }
    days.push({day: dayIndex + 1, performance: daily.performance, totals: {counts: countTotals, status_seconds: statusTotals, purpose_seconds: purposeTotals, night_cognition: nightCognitionTotals, home_activity: homeActivityTotals}, actors: actorRows});
  }
  const retainedAcquisition = {};
  for (const actor of actors) {
    const acquisition = result.mb_map?.[actor]?.acquisition ?? {};
    const models = acquisition.time_models ?? null;
    const trials = acquisition.trials ?? [];
    const records = acquisition.records ?? [];
    retainedAcquisition[actor] = {
      time_models_recorded: models !== null,
      time_models: models,
      time_model_totals: models === null ? null : {
        model_count: Object.keys(models).length,
        completed: sum(Object.values(models).map(model => model.completed ?? 0)),
        censored: sum(Object.values(models).map(model => model.censored ?? 0)),
        center_ratio_range: range(Object.values(models).map(model => model.center_ratio)),
        spread_ratio_range: range(Object.values(models).map(model => model.spread_ratio)),
        lower_bound_ratio_range: range(Object.values(models).map(model => model.lower_bound_ratio)),
        largest_censored_bounds: Object.entries(models).map(([key, model]) => ({key, ...model})).sort((a, b) => b.lower_bound_ratio - a.lower_bound_ratio).slice(0, 5),
      },
      retained_trial_count: trials.length,
      retained_trial_status: tally(trials, trial => trial.status ?? 'unknown'),
      retained_trials: trials.map(trial => Object.fromEntries(['id', 'method', 'site', 'started_us', 'last_us', 'status', 'evidence', 'elapsed', 'forecast', 'H', 'time_forecast', 'time_model_key', 'time_learned'].map(key => [key, trial[key] ?? null]))),
      retained_decision_count: records.length,
      retained_review_reasons: tally(records, record => record.review_reason ?? 'none'),
      retained_record_time_range: records.length ? [records[0].us, records.at(-1).us] : null,
    };
  }
  const allCounts = {}, allStatus = {}, allPurposes = {}, allNight = {}, allHome = {};
  for (const day of days) {
    for (const [key, value] of Object.entries(day.totals.counts)) add(allCounts, key, value);
    for (const [key, value] of Object.entries(day.totals.status_seconds)) add(allStatus, key, value);
    for (const [key, value] of Object.entries(day.totals.purpose_seconds)) add(allPurposes, key, value);
    for (const [key, value] of Object.entries(day.totals.night_cognition)) add(allNight, key, value);
    for (const [key, value] of Object.entries(day.totals.home_activity)) add(allHome, key, value);
  }
  return {input, summary: {
    root: path.resolve(root), source_head: conditions.source_head,
    days_requested: conditions.requested_days, actors, day_us: dayUs,
    verified_actor_days: days.length * actors.length,
    totals: {counts: allCounts, status_seconds: allStatus, purpose_seconds: allPurposes, night_cognition: allNight, home_activity: allHome},
    days, retained_acquisition: retainedAcquisition,
  }};
}

const baseline = summarize(baselineRoot);
const current = summarize(currentRoot);
assert.deepEqual(current.input, baseline.input, 'run input values differ');
assert.deepEqual(current.summary.actors, baseline.summary.actors, 'actors differ');
assert.equal(current.summary.days.length, baseline.summary.days.length, 'day counts differ');
const comparisons = current.summary.days.map((day, index) => {
  const before = baseline.summary.days[index];
  return {day: day.day,
    count_delta: difference(day.totals.counts, before.totals.counts),
    status_seconds_delta: difference(day.totals.status_seconds, before.totals.status_seconds),
    purpose_seconds_delta: difference(day.totals.purpose_seconds, before.totals.purpose_seconds),
    night_cognition_delta: difference(day.totals.night_cognition, before.totals.night_cognition),
    home_activity_delta: difference(day.totals.home_activity, before.totals.home_activity),
    actor_count_deltas: Object.fromEntries(current.summary.actors.map(actor => [actor, difference(day.actors[actor].counts, before.actors[actor].counts)])),
  };
});
const output = {
  schema: 'forecast-margin-ten-day-activity-v1',
  input_values_identical: true,
  verified_actor_days: baseline.summary.verified_actor_days + current.summary.verified_actor_days,
  baseline: baseline.summary, current: current.summary, comparisons,
  notes: [
    'The same observer code processes both completed runs. It does not import the simulation, replay, modify checkpoints, or change source/input/result files.',
    'Action transition intervals carry the preceding event across day boundaries; assist_feed auxiliary receipts are excluded. Every action interval total is reconciled against saved cumulative daily counters.',
    'Action/purpose/status values are simulated seconds, equal to execution ticks for these one-second runs. They are not CPU seconds. Transition receipts are separate and can undercount repeated identical actions.',
    'pickup success excludes incidental item_pickup; fish success is counted separately from fishing time/no-catch. A local food success is not a completed parent goal or a physical transfer to another actor.',
    'home_activity.unload_count and unloaded_units are observer counters for positive physical unloading; deposit execution counts also include empty deposits. They are not interchangeable.',
    'rest includes different behaviors and is not synonymous with cognition gating. Night cognition and house counters are reported separately; internal sleep maintenance is not inferred from them.',
    'Only day-boundary positions and body readouts are used. No full trajectories, unnecessary-walk classification, or CPU attribution is inferred.',
    'Acquisition decisions/trials are retained bounded final histories; counts are not full-run totals. Missing baseline time_models means the field was unrecorded, not zero learning. Stored model counters describe this new mechanism only; completed can include exploration finding a candidate, not just acquiring food. Method/site keys are retained.',
    'A single fresh run per version changes behavior, experience and RNG consumption. The ten-day timing comparison cannot isolate direct computation cost, useful activity or avoidable behavior.',
  ],
};
fs.mkdirSync(path.dirname(path.resolve(outputPath)), {recursive: true});
fs.writeFileSync(outputPath, JSON.stringify(output, null, 2), {flag: 'wx'});
console.log(JSON.stringify({output: path.resolve(outputPath), input_values_identical: true, verified_actor_days: output.verified_actor_days,
  baseline_totals: baseline.summary.totals, current_totals: current.summary.totals,
  current_time_model_totals: Object.fromEntries(current.summary.actors.map(actor => [actor, current.summary.retained_acquisition[actor].time_model_totals]))}, null, 2));
