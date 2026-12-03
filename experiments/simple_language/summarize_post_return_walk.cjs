// Read-only reconstruction of executed actions and observed home crossings.
// No simulator, random draws, or original result files are changed.
const fs = require('fs');
const path = require('path');
const assert = require('assert/strict');
const argumentsList = process.argv.slice(2);
assert(argumentsList.length >= 2, 'usage: RUN_ROOT [RUN_ROOT ...] OUTPUT_JSON');
const outputPath = argumentsList.pop();
const add = (object, key, amount) => { object[key ?? 'none'] = (object[key ?? 'none'] ?? 0) + amount; };
const total = object => Object.values(object).reduce((a, b) => a + b, 0);

function summarizeIntervals(intervals, start, end) {
  if (start == null) return null;
  const summary = { elapsed_ticks: (end - start) / 1e6, actions: {}, walk_purposes: {}, walk_rules: {}, walk_methods: {} };
  for (const interval of intervals) {
    const ticks = Math.max(0, Math.min(end, interval.end) - Math.max(start, interval.start)) / 1e6;
    if (!ticks) continue;
    add(summary.actions, interval.event.action, ticks);
    if (interval.event.action === 'walk') {
      add(summary.walk_purposes, interval.event.purpose_family, ticks);
      add(summary.walk_rules, interval.event.configured_rule, ticks);
      add(summary.walk_methods, interval.event.method, ticks);
    }
  }
  assert.equal(total(summary.actions), summary.elapsed_ticks);
  summary.walk = summary.actions.walk ?? 0;
  summary.pickup_success = intervals.reduce((amount, interval) => amount +
    (interval.event.action === 'pickup' && interval.event.status === 'picked_up' ?
      Math.max(0, Math.min(end, interval.end) - Math.max(start, interval.start)) / 1e6 : 0), 0);
  summary.fish_success = intervals.reduce((amount, interval) => amount +
    (interval.event.action === 'fish' && interval.event.status === 'picked_up' ?
      Math.max(0, Math.min(end, interval.end) - Math.max(start, interval.start)) / 1e6 : 0), 0);
  return summary;
}

function analyze(root) {
  const read = name => JSON.parse(fs.readFileSync(path.join(root, name), 'utf8').replace(/^\uFEFF/, ''));
  const result = read('run/result.json');
  const input = read('input.json');
  const actorIds = input.scene.experimental_actor_ids;
  const dayUs = input.clock.day_us;
  const home = input.scene.home;
  const inside = position => Math.hypot(position[0] - home[0], position[1] - home[1]) <= 1.25;
  const actorIntervals = Object.fromEntries(actorIds.map(actor => {
    const events = result.events.filter(event => event.actor === actor);
    return [actor, events.map((event, index) => ({ event, start: event.us, end: events[index + 1]?.us ?? result.ended_us }))];
  }));
  const rows = [];
  for (let dayIndex = 0; dayIndex < result.daily.length; dayIndex++) {
    const start = dayIndex * dayUs, end = start + dayUs, day = result.daily[dayIndex];
    for (const actor of actorIds) {
      const intervals = actorIntervals[actor].filter(interval => interval.start < end && interval.end > start);
      const summary = summarizeIntervals(intervals, start, end);
      const previousCounts = result.daily[dayIndex - 1]?.counts[actor] ?? {};
      for (const action of new Set([...Object.keys(summary.actions), ...Object.keys(day.counts[actor])])) {
        assert.equal(summary.actions[action] ?? 0, (day.counts[actor][action] ?? 0) - (previousCounts[action] ?? 0), `${root} day${dayIndex + 1} ${actor} ${action}`);
      }
      const homeEvents = day.home_activity.events.filter(event => event.actor === actor).sort((a, b) => a.us - b.us);
      const returns = homeEvents.filter(event => event.kind === 'returns');
      const departures = homeEvents.filter(event => event.kind === 'departures');
      const unloads = homeEvents.filter(event => event.kind === 'unload');
      const homeCounts = day.home_activity.actors[actor];
      assert.equal(homeCounts.returns, returns.length);
      assert.equal(homeCounts.departures, departures.length);
      assert.equal(homeCounts.unload_count, unloads.length);
      assert.equal(homeCounts.unloaded_units, unloads.reduce((n, event) => n + event.amount, 0));
      let boundaryInside = inside(result.day_starts[dayIndex][actor].position);
      let boundaryStart = start, insideWalk = 0;
      for (const event of homeEvents.filter(event => event.kind !== 'unload')) {
        assert(event.us >= boundaryStart && event.us <= end);
        if (boundaryInside) insideWalk += summarizeIntervals(intervals, boundaryStart, event.us).walk;
        assert.notEqual(event.kind === 'returns', boundaryInside, 'crossings must alternate');
        boundaryInside = event.kind === 'returns';
        assert.equal(inside(event.position), boundaryInside);
        boundaryStart = event.us;
      }
      if (boundaryInside) insideWalk += summarizeIntervals(intervals, boundaryStart, end).walk;
      assert.equal(boundaryInside, day.home_activity.totals[actor].inside);

      const attention = day.physical[actor].house_attention;
      const previousAttention = result.daily[dayIndex - 1]?.physical[actor].house_attention ?? {};
      const houseTransitions = (attention?.records ?? []).filter(event => event.us >= start && event.us < end);
      const houseArrivals = houseTransitions.filter(event => event.to === 'idle');
      assert.equal(houseArrivals.length, (attention?.entries ?? 0) - (previousAttention.entries ?? 0), 'daily house arrivals must not have been truncated');
      const wakeEpisodes = houseTransitions.filter(event => event.from === 'idle' && event.to === 'active' && event.us > start).map(event => {
        const finish = houseArrivals.find(arrival => arrival.us >= event.us)?.us ?? end;
        const activity = summarizeIntervals(intervals, event.us, finish);
        return { at_tick: (event.us - start) / 1e6, until_tick: (finish - start) / 1e6, reason: event.reason,
          walk: activity.walk, walk_purposes: activity.walk_purposes, walk_rules: activity.walk_rules,
          pickup_success: activity.pickup_success, fish_success: activity.fish_success, actions: activity.actions };
      });
      const firstUnload = unloads[0]?.us;
      const lastUnload = unloads.at(-1)?.us;
      const houseAfterUnload = houseArrivals.find(event => event.us >= firstUnload)?.us;
      const eventAt = us => {
        const interval = intervals.find(item => item.start <= us && item.end > us);
        if (!interval) return null;
        const event = interval.event;
        return { action: event.action, status: event.status, purpose: event.purpose_family, method: event.method, rule: event.configured_rule };
      };
      const visits = returns.map(event => {
        const nextDeparture = departures.find(other => other.us >= event.us);
        const finish = nextDeparture?.us ?? end;
        return { at_tick: (event.us - start) / 1e6, load: event.load, until_departure_ticks: (finish - event.us) / 1e6,
          left_same_day: !!nextDeparture, unloads: unloads.filter(other => other.us >= event.us && other.us <= finish).length,
          entry_action: eventAt(event.us - 1e6), after_entry: eventAt(event.us), departure_action: nextDeparture ? eventAt(finish - 1e6) : null,
          walk_before_departure: summarizeIntervals(intervals, event.us, finish).walk };
      });
      rows.push({ day: dayIndex + 1, actor, walk: summary.walk, walk_purposes: summary.walk_purposes,
        walk_rules: summary.walk_rules, home_counts: homeCounts, empty_returns: returns.filter(event => event.load === 0).length,
        inside_common_home_walk: insideWalk, outside_common_home_walk: summary.walk - insideWalk,
        first_return_tick: returns.length ? (returns[0].us - start) / 1e6 : null,
        first_unload_tick: firstUnload == null ? null : (firstUnload - start) / 1e6,
        last_unload_tick: lastUnload == null ? null : (lastUnload - start) / 1e6,
        after_first_return: summarizeIntervals(intervals, returns[0]?.us, end),
        after_first_unload: summarizeIntervals(intervals, firstUnload, end),
        after_last_unload: summarizeIntervals(intervals, lastUnload, end),
        first_unload_to_house: summarizeIntervals(intervals, firstUnload, houseAfterUnload ?? end),
        reached_house_after_unload: houseAfterUnload != null,
        after_first_house_idle: summarizeIntervals(intervals, houseArrivals[0]?.us, end),
        house_walk: summary.walk_methods.personal_house_return ?? 0,
        house_travel_ticks: (attention?.travel_ticks ?? 0) - (previousAttention.travel_ticks ?? 0),
        house_inside_at_end: day.physical[actor].personal_house.inside,
        house_wake_episodes: wakeEpisodes,
        house_transitions: houseTransitions.map(event => ({ ...event, local_tick: (event.us - start) / 1e6 })), visits });
    }
  }
  function aggregate(selected) {
    const sum = f => selected.reduce((n, row) => n + f(row), 0);
    const walk = sum(row => row.walk);
    const wakeWalk = {};
    for (const row of selected) for (const episode of row.house_wake_episodes) add(wakeWalk, episode.reason, episode.walk);
    return { actor_days: selected.length, walk, house_wake_episode_walk: wakeWalk,
      inside_common_home_walk: sum(row => row.inside_common_home_walk),
      outside_common_home_walk: sum(row => row.outside_common_home_walk),
      after_first_return_walk: sum(row => row.after_first_return?.walk ?? 0),
      after_first_unload_walk: sum(row => row.after_first_unload?.walk ?? 0),
      after_last_unload_walk: sum(row => row.after_last_unload?.walk ?? 0),
      no_unload_actor_days: selected.filter(row => !row.home_counts.unload_count).length,
      no_unload_days_walk: sum(row => row.home_counts.unload_count ? 0 : row.walk),
      house_return_walk: sum(row => row.house_walk),
      after_first_house_idle_walk: sum(row => row.after_first_house_idle?.walk ?? 0),
      first_unload_to_house_walk: sum(row => row.first_unload_to_house?.walk ?? 0),
      returns: sum(row => row.home_counts.returns), empty_returns: sum(row => row.empty_returns),
      unloads: sum(row => row.home_counts.unload_count), unloaded_units: sum(row => row.home_counts.unloaded_units) };
  }
  return { root, seed: input.config.seed, all_days: aggregate(rows), ordinary_days_2_to_10: aggregate(rows.filter(row => row.day > 1)), rows };
}
const report = {
  scope: 'Saved-output reconstruction only; simulator and source unchanged.',
  definitions: {
    walk: 'Executed walk ticks (one simulation second each), including blocked attempts; not distance or measured CPU time.',
    return: 'Crossing into radius 1.25 around shared home. Neither unloading nor personal-house arrival.',
    after_return: 'First observed boundary return that day until day end. Includes subsequent departures and new activities.',
    after_unload: 'First/last positive unloading that day until day end. No unload that day means null, not zero-duration successful return.',
    inside_walk: 'Action-start occupancy reconstructed from observed crossings at tick completion; the entering step belongs outside and exiting step inside.',
    house: 'Personal-house idle transition and personal_house_return executed method, distinct from shared-home crossings.',
    limits: 'No continuous positions, causal source comparison or new wall-time measurement. First-day training is separated. Within-day windows do not cover next-day walking.'
  },
  runs: argumentsList.map(analyze)
};
report.validation = { actor_days: report.runs.reduce((n, run) => n + run.rows.length, 0),
  all_action_counts_exact: true, all_home_counts_exact: true, crossing_order_and_positions_consistent: true,
  all_house_arrival_records_match_counter_deltas: true };
fs.writeFileSync(outputPath, JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({ validation: report.validation, runs: report.runs.map(run => ({ root: run.root, all_days: run.all_days,
  ordinary: run.ordinary_days_2_to_10, top_post_unload: run.rows.filter(row => row.day > 1 && row.after_first_unload).sort((a, b) => b.after_first_unload.walk - a.after_first_unload.walk).slice(0, 5).map(row => ({ day: row.day, actor: row.actor, walk: row.walk, after_first_unload: row.after_first_unload.walk, after_last_unload: row.after_last_unload.walk, house_walk: row.house_walk, unloaded: row.home_counts.unloaded_units })) })) }, null, 2));
