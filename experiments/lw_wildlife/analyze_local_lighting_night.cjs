// Analyze and render completed OFF/ON night replays. Never runs or changes a simulation.
// node THIS_FILE ROOT OUTPUT_JSON OUTPUT_PNG [SHARP_MODULE_PATH]
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');

const MODES = ['off', 'on'];
const GATES = ['normal', 'sleeping', 'house_idle', 'paused', 'collapsed', 'capacity_sleep'];
const COLORS = ['#1874ce', '#149568', '#d58412', '#bd4da8', '#7956bb', '#dc5245'];
const CAMP_ENTRY_RADIUS = 1.25; // Reporting boundary requested for this experiment, world units.
const readJson = filename => JSON.parse(fs.readFileSync(filename, 'utf8').replace(/^\uFEFF/, ''));
const optionalJson = filename => fs.existsSync(filename) ? readJson(filename) : null;
const finite = value => typeof value === 'number' && Number.isFinite(value);
const point = value => Array.isArray(value) && value.length >= 2 && value.slice(0, 2).every(finite)
  ? value.slice(0, 2) : value && finite(value.x) && finite(value.z) ? [value.x, value.z]
    : value && point(value.position || value.center || value.home);
const distance = (left, right) => Math.hypot(left[0] - right[0], left[1] - right[1]);
const increment = (record, key, amount = 1) => { record[key] = (record[key] || 0) + amount; };
const numberMap = value => value && typeof value === 'object' && !Array.isArray(value)
  && Object.values(value).every(finite) ? value : null;
const canonical = value => JSON.stringify(value, (_, item) => item && typeof item === 'object'
  && !Array.isArray(item) ? Object.fromEntries(Object.keys(item).sort().map(key => [key, item[key]])) : item);
const same = (left, right) => canonical(left) === canonical(right);
const compact = value => JSON.parse(JSON.stringify(value));

function rows(filename) {
  return fs.readFileSync(filename, 'utf8').replace(/^\uFEFF/, '').split(/\r?\n/).filter(line => line.trim()).map((line, index) => {
    let row;
    try { row = JSON.parse(line); } catch (error) { throw new Error(`${filename}:${index + 1}: ${error.message}`); }
    assert.ok(finite(row.us) && typeof row.actor === 'string', `${filename}:${index + 1}: expected numeric us and actor`);
    return row;
  });
}

function isFinished(metrics, completion) {
  if (completion) {
    assert.ok(completion.success !== false && completion.completed !== false && completion.finished !== false,
      'Completion marker explicitly indicates failure');
    assert.ok(!['failed', 'error', 'running'].includes(String(completion.status || '').toLowerCase()),
      'Completion marker is not successful');
    return true;
  }
  return metrics.finished === true || metrics.completed === true || metrics.status === 'completed';
}

function finalCounts(replay, actor) {
  for (const candidate of [replay.metrics.end_counts?.[actor], replay.metrics.final_counts?.[actor],
    replay.metrics.actors?.[actor]?.counts, replay.result?.counts?.[actor], replay.result?.actors?.[actor]?.counts]) {
    if (numberMap(candidate)) return candidate;
  }
  return null;
}

function counterDifference(end, start) {
  if (!numberMap(end) || !numberMap(start)) return null;
  const delta = Object.fromEntries([...new Set([...Object.keys(start), ...Object.keys(end)])].sort()
    .map(key => [key, (end[key] || 0) - (start[key] || 0)]));
  assert.ok(Object.values(delta).every(value => value >= 0), 'Cumulative counters decreased during the night');
  return delta;
}

function geometryFor(replay, input) {
  const scene = input.scene || {};
  const camp = point(replay.start.camp) || point(replay.start.home) || point(scene.home);
  assert.ok(camp, 'Camp coordinates missing from night_start.json and input.json');
  const houses = replay.start.houses || replay.start.personal_houses || replay.result?.world_checkpoint?.personal_houses || [];
  const torches = replay.start.torches || replay.start.camp_torches || replay.result?.world_checkpoint?.camp_torches || [];
  const worldObjects = replay.start.objects || [...(scene.visual_landmarks || []), ...(scene.obstacles || []), ...(scene.low_obstacles || [])];
  const settings = replay.start.local_lighting_settings || scene.local_lighting_settings || {};
  const radiusScale = finite(settings.radius_scale) ? settings.radius_scale : 20;
  const maximumRadius = finite(settings.max_radius) ? settings.max_radius : 12;
  const emitterKeys = new Set();
  const emitters = [...torches, ...worldObjects].filter(object => {
    if (!point(object) || !(object.light_source > 0 || object.light_radius > 0 || object.radius_squared > 0)) return false;
    const key = canonical([point(object), object.light_source, object.light_radius, object.radius_squared]);
    if (emitterKeys.has(key)) return false;
    emitterKeys.add(key); return true;
  }).map(object => ({ ...object, position: point(object), extent: finite(object.light_radius) ? object.light_radius
    : finite(object.radius_squared) ? Math.sqrt(object.radius_squared)
      : Math.min(maximumRadius, radiusScale * Math.sqrt(object.light_source)) }));
  return { camp, houses, torches, emitters, obstacles: [...(scene.obstacles || []), ...(scene.low_obstacles || [])],
    provenance: { camp: point(replay.start.camp) || point(replay.start.home) ? 'night_start.json' : 'input.json',
      houses: replay.start.houses || replay.start.personal_houses ? 'night_start.json' : 'result fallback or absent',
      torches: replay.start.torches || replay.start.camp_torches ? 'night_start.json' : 'result fallback or absent',
      radius_scale: radiusScale, maximum_radius: maximumRadius,
      other_emitters: replay.start.objects ? 'night_start.objects' : 'input.scene visual_landmarks/obstacles' } };
}

function visibilitySummary(observations) {
  const summary = { thinking_samples: observations.length, denominator: 'logged thinking ticks only; gated actors have no observation sample' };
  for (const key of ['home_visible', 'shape_features', 'lights', 'skyline_features', 'food_visible', 'obstacle_hits']) {
    const entries = observations.map(row => row[key]).filter(value => typeof value === 'boolean' || finite(value));
    summary[key] = { samples: entries.length, positive_fraction: entries.length ? entries.filter(value => Number(value) > 0).length / entries.length : null,
      mean: entries.length ? entries.reduce((sum, value) => sum + Number(value), 0) / entries.length : null };
  }
  for (const key of ['sampled_range', 'rho']) {
    const entries = observations.map(row => row[key]).filter(finite);
    summary[key] = { samples: entries.length, mean: entries.length ? entries.reduce((sum, value) => sum + value, 0) / entries.length : null,
      minimum: entries.length ? Math.min(...entries) : null, maximum: entries.length ? Math.max(...entries) : null };
  }
  return summary;
}

function analyzeActor(replay, actor) {
  const track = replay.positions.filter(row => row.actor === actor);
  const actions = replay.actions.filter(row => row.actor === actor);
  const observations = replay.observations.filter(row => row.actor === actor);
  assert.ok(track.length, `${replay.mode}/${actor}: no position samples`);
  assert.equal(track[0].us, replay.start.us, `${replay.mode}/${actor}: initial night position sample missing`);
  const gateSeconds = Object.fromEntries(GATES.map(gate => [gate, 0]));
  const gateSamples = {}, actionCounts = {}, statuses = {}, configuredRules = {};
  let insideSeconds = 0, sampledDistance = 0, maximumGap = 0;
  for (let index = 0; index < track.length; index++) {
    const row = track[index];
    assert.ok(point(row.position), `${replay.mode}/${actor}: invalid position`);
    increment(gateSamples, row.gate || 'unknown');
    if (index + 1 === track.length) continue;
    const next = track[index + 1];
    assert.ok(next.us > row.us, `${replay.mode}/${actor}: duplicate or unordered positions`);
    const seconds = (next.us - row.us) / 1e6;
    maximumGap = Math.max(maximumGap, seconds);
    // The replay logger attaches the gate used during a tick to its END row.
    increment(gateSeconds, next.gate || 'unknown', seconds);
    if (row.house_inside === true) insideSeconds += seconds;
    sampledDistance += distance(row.position, next.position);
  }
  for (const row of actions) {
    increment(actionCounts, row.action || 'unknown'); increment(statuses, row.status || 'unknown');
    if (row.configured_rule) increment(configuredRules, typeof row.configured_rule === 'string' ? row.configured_rule : canonical(row.configured_rule));
  }
  const walks = actions.filter(row => row.action === 'walk');
  const walkDistance = walks.reduce((total, row) => total + (finite(row.distance) ? row.distance
    : point(row.before) && point(row.after) ? distance(row.before, row.after) : 0), 0);
  const missingWalkDistance = walks.filter(row => !finite(row.distance) && !(point(row.before) && point(row.after))).length;
  const startCounts = replay.start.counts?.[actor] || replay.start.actors?.[actor]?.counts;
  const counterDelta = counterDifference(finalCounts(replay, actor), startCounts);
  const firstCamp = track.find(row => (finite(row.camp_distance) ? row.camp_distance : distance(row.position, replay.geometry.camp)) <= CAMP_ENTRY_RADIUS);
  const firstHouse = track.find(row => row.house_inside === true);
  if (finite(replay.metrics.night_end_us)) assert.equal(track.at(-1).us, replay.metrics.night_end_us,
    `${replay.mode}/${actor}: position log does not reach the declared night end`);
  const secondsFromStart = row => row ? (row.us - replay.start.us) / 1e6 : null;
  return { night_counts: counterDelta || actionCounts, night_counts_source: counterDelta ? 'end cumulative counts minus night_start.counts' : 'normal executed action log only',
    cumulative_count_delta: counterDelta, executed_action_counts: actionCounts, executed_action_total: actions.length,
    status_counts: statuses, configured_rule_counts: configuredRules,
    walk_distance: missingWalkDistance ? null : walkDistance, walk_distance_missing_rows: missingWalkDistance,
    sampled_path_distance: sampledDistance, blocked_actions: actions.filter(row => /blocked/i.test(row.status || '')).length,
    zero_displacement_walks: walks.filter(row => (finite(row.distance) ? row.distance : point(row.before) && point(row.after) ? distance(row.before, row.after) : Infinity) <= 1e-9).length,
    first_camp_entry_seconds: secondsFromStart(firstCamp), first_house_entry_seconds: secondsFromStart(firstHouse),
    inside_own_house_seconds: insideSeconds, gate_seconds: gateSeconds, gate_sample_counts: gateSamples,
    sleep_gate_seconds: gateSeconds.sleeping + gateSeconds.capacity_sleep,
    sampled_interval_seconds: (track.at(-1).us - track[0].us) / 1e6, position_samples: track.length, maximum_sample_gap_seconds: maximumGap,
    start_position: track[0].position, final_position: track.at(-1).position, final_us: track.at(-1).us, final_gate: track.at(-1).gate,
    final_house_inside: track.at(-1).house_inside, visibility: visibilitySummary(observations) };
}

function firstDivergence(off, on, stream, fields, actor = null) {
  const mapFor = replay => new Map(replay[stream].filter(row => actor === null || row.actor === actor)
    .map(row => [`${row.us - replay.start.us}|${row.actor}`, row]));
  const offMap = mapFor(off), onMap = mapFor(on);
  const keys = [...new Set([...offMap.keys(), ...onMap.keys()])].sort((left, right) => {
    const [leftTime, leftActor] = left.split('|'), [rightTime, rightActor] = right.split('|');
    return Number(leftTime) - Number(rightTime) || leftActor.localeCompare(rightActor);
  });
  for (const key of keys) {
    const left = offMap.get(key), right = onMap.get(key);
    const projection = row => row ? Object.fromEntries(fields.map(field => [field, row[field] ?? null])) : null;
    const leftRecord = projection(left), rightRecord = projection(right);
    if (!same(leftRecord, rightRecord)) {
      const [time, actorId] = key.split('|');
      return { seconds_from_night_start: Number(time) / 1e6, actor: actorId,
        differing_fields: !left || !right ? ['sample_presence'] : fields.filter(field => !same(leftRecord[field], rightRecord[field])),
        off: leftRecord, on: rightRecord };
    }
  }
  return null;
}

function analyzeRoot(root) {
  const input = readJson(path.join(root, 'input.json'));
  const conditions = optionalJson(path.join(root, 'conditions.json'));
  const rootCompletion = optionalJson(path.join(root, 'completed.json'));
  const replays = {};
  for (const mode of MODES) {
    const directory = path.join(root, mode), metrics = readJson(path.join(directory, 'metrics.json'));
    const completion = optionalJson(path.join(directory, 'completed.json'));
    assert.ok(isFinished(metrics, completion), `${mode}: replay must have completed.json or explicit finished/completed metrics`);
    const start = readJson(path.join(directory, 'night_start.json'));
    assert.ok(finite(start.us), `${mode}: night_start.us missing`);
    const needsResultFallback = !metrics.end_counts || !(start.houses || start.personal_houses) || !(start.torches || start.camp_torches);
    const replay = { mode, start, metrics, completion,
      result: needsResultFallback ? optionalJson(path.join(directory, 'run', 'result.json')) : null,
      positions: rows(path.join(directory, 'positions.jsonl')), actions: rows(path.join(directory, 'actions.jsonl')),
      observations: rows(path.join(directory, 'observations.jsonl')) };
    for (const stream of ['positions', 'actions', 'observations']) {
      assert.ok(replay[stream].every(row => row.us >= start.us), `${mode}: ${stream} includes pre-night samples`);
    }
    replay.geometry = geometryFor(replay, input); replays[mode] = replay;
  }
  const actors = [...new Set(MODES.flatMap(mode => replays[mode].positions.map(row => row.actor)))].sort();
  const comparisonFields = ['us', 'positions', 'yaw', 'body', 'counts', 'rng_probes', 'daylight_positions_sha256', 'houses', 'torches'];
  const availableFields = comparisonFields.filter(field => replays.off.start[field] !== undefined || replays.on.start[field] !== undefined);
  const startChecks = Object.fromEntries(availableFields.map(field => [field, same(replays.off.start[field], replays.on.start[field])]));
  const divergenceFields = { positions: ['position', 'yaw', 'gate', 'house_inside'],
    actions: ['action', 'status', 'before', 'after', 'purpose', 'method', 'configured_rule', 'target'],
    observations: ['home_visible', 'shape_features', 'lights', 'skyline_features', 'food_visible', 'obstacle_hits', 'sampled_range', 'rho'] };
  const divergence = actor => Object.fromEntries(Object.entries(divergenceFields)
    .map(([stream, fields]) => [stream, firstDivergence(replays.off, replays.on, stream, fields, actor)]));
  const summary = { schema: 'local-lighting-night-analysis-v1', root: path.resolve(root), conditions,
    reporting: { camp_entry_radius: CAMP_ENTRY_RADIUS, time_unit: 'seconds', distance_unit: 'world units',
      gate_duration: 'tick-end gate row labels the preceding interval; initial row contributes no gate duration',
      house_duration: 'left position sample held until next position sample; no extrapolation after final row',
      arrival_precision: 'first logged position sample, including t=0; no interpolation',
      blocked_definition: 'executed action status contains blocked',
      sleep_definition: 'sleeping plus capacity_sleep gates; house_idle remains separate',
      brightness: 'schematic approximate unshadowed light extent; not observer visibility or a shadow render' },
    start_comparison: { available_field_equality: startChecks, all_available_fields_equal: Object.values(startChecks).every(Boolean),
      missing_fields: comparisonFields.filter(field => !availableFields.includes(field)),
      root_completed_comparison: rootCompletion,
      isolated_change_comparison_supported: rootCompletion?.same_night_start === true && Object.values(startChecks).every(Boolean),
      full_internal_state_or_rng_equivalence_proven: false },
    modes: {}, first_divergence: divergence(null), actor_first_divergence: Object.fromEntries(actors.map(actor => [actor, divergence(actor)])) };
  for (const mode of MODES) {
    const replay = replays[mode];
    summary.modes[mode] = { night_start_us: replay.start.us,
      metrics: Object.fromEntries(Object.entries(replay.metrics).filter(([key]) => !['final_agents', 'end_counts', 'final_counts'].includes(key))),
      geometry_provenance: replay.geometry.provenance, actors: Object.fromEntries(actors.map(actor => [actor, analyzeActor(replay, actor)])) };
  }
  return { summary, replays, actors };
}

function renderSvg(analysis) {
  const { summary, replays, actors } = analysis;
  const esc = value => String(value).replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;' }[char]));
  const fmt = (value, decimals = 1) => value === null || value === undefined ? '—' : Number(value).toFixed(decimals);
  const shortActor = actor => actor.replace(/^npc_/, '').toUpperCase();
  const camp = replays.off.geometry.camp;
  let campHalf = 8;
  for (const mode of MODES) for (const house of replays[mode].geometry.houses) {
    const position = point(house); if (position) campHalf = Math.max(campHalf, Math.abs(position[0] - camp[0]) + 2, Math.abs(position[1] - camp[1]) + 2);
  }
  campHalf = Math.ceil(campHalf / 2) * 2;
  const campLimits = [camp[0] - campHalf, camp[0] + campHalf, camp[1] - campHalf, camp[1] + campHalf];
  const allPoints = MODES.flatMap(mode => replays[mode].positions.map(row => row.position));
  const outside = allPoints.some(position => position[0] < campLimits[0] || position[0] > campLimits[1] || position[1] < campLimits[2] || position[1] > campLimits[3]);
  const extrema = allPoints.reduce((bounds, position) => [Math.min(bounds[0], position[0]), Math.max(bounds[1], position[0]),
    Math.min(bounds[2], position[1]), Math.max(bounds[3], position[1])], [...campLimits]);
  const wideCenter = [(extrema[0] + extrema[1]) / 2, (extrema[2] + extrema[3]) / 2];
  const wideHalf = Math.ceil(Math.max(extrema[1] - extrema[0], extrema[3] - extrema[2]) * 0.55 / 5) * 5;
  const wideLimits = [wideCenter[0] - wideHalf, wideCenter[0] + wideHalf, wideCenter[1] - wideHalf, wideCenter[1] + wideHalf];
  const width = 1600, panelHeight = 710, tableY = outside ? 1590 : 860, height = tableY + 270;
  const svg = [`<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">`,
    `<rect width="${width}" height="${height}" fill="#f0f3f6"/><g font-family="Segoe UI,Arial,sans-serif" fill="#203448">`];
  const text = (x, y, value, size = 17, extra = '') => svg.push(`<text x="${x}" y="${y}" font-size="${size}" ${extra}>${esc(value)}</text>`);
  text(32, 42, 'Night paths: local illumination OFF / ON', 30, 'font-weight="700"');
  text(32, 73, `${summary.start_comparison.isolated_change_comparison_supported ? 'Recorded night-start checks passed' : 'Night-start equivalence not confirmed'} • paired panels use identical axes and scale`, 18);
  for (let index = 0; index < actors.length; index++) {
    const x = 35 + index * 185;
    svg.push(`<path d="M${x},105h32" stroke="${COLORS[index % COLORS.length]}" stroke-width="4"/>`);
    text(x + 42, 111, shortActor(actors[index]), 19, `fill="${COLORS[index % COLORS.length]}" font-weight="700"`);
  }
  text(825, 111, 'S ○ start    E ▶ end    ✦ torch    ○ house footprint', 18);
  function panel(mode, index, y, limits, overview) {
    const replay = replays[mode], geometry = replay.geometry;
    const x = 25 + index * 790, plotSize = 590, plotX = x + 92, plotY = y + 62;
    const [xmin, xmax, zmin, zmax] = limits, scale = plotSize / (xmax - xmin);
    const X = value => plotX + (value - xmin) * scale, Y = value => plotY + (zmax - value) * scale;
    const clip = `${mode}-${overview ? 'wide' : 'camp'}`;
    svg.push(`<rect x="${x}" y="${y}" width="760" height="${panelHeight}" rx="12" fill="#fff"/>`);
    text(x + 22, y + 35, `${mode.toUpperCase()} — ${overview ? 'all recorded paths' : 'camp and houses'}`, 23, 'font-weight="700"');
    svg.push(`<defs><clipPath id="${clip}"><rect x="${plotX}" y="${plotY}" width="${plotSize}" height="${plotSize}"/></clipPath></defs>`,
      `<rect x="${plotX}" y="${plotY}" width="${plotSize}" height="${plotSize}" fill="#f7f9fb" stroke="#d5dde4"/><g clip-path="url(#${clip})">`);
    if (mode === 'on') for (const emitter of geometry.emitters) {
      for (let band = 5; band >= 1; band--) svg.push(`<circle cx="${X(emitter.position[0])}" cy="${Y(emitter.position[1])}" r="${emitter.extent * scale * band / 5}" fill="#f5ca55" opacity=".065"/>`);
      svg.push(`<circle cx="${X(emitter.position[0])}" cy="${Y(emitter.position[1])}" r="${emitter.extent * scale}" fill="none" stroke="#cda541" stroke-dasharray="4 5" stroke-opacity=".4"/>`);
    }
    const tickStep = (xmax - xmin) <= 24 ? 2 : (xmax - xmin) <= 70 ? 10 : 20;
    for (let value = Math.ceil(xmin / tickStep) * tickStep; value <= xmax; value += tickStep) svg.push(`<path d="M${X(value)},${plotY}v${plotSize}" stroke="#dfe5eb" stroke-opacity=".7"/>`);
    for (let value = Math.ceil(zmin / tickStep) * tickStep; value <= zmax; value += tickStep) svg.push(`<path d="M${plotX},${Y(value)}h${plotSize}" stroke="#dfe5eb" stroke-opacity=".7"/>`);
    for (const obstacle of geometry.obstacles) if (point(obstacle) && finite(obstacle.radius)) svg.push(`<circle cx="${X(obstacle.x)}" cy="${Y(obstacle.z)}" r="${Math.max(.7, obstacle.radius * scale)}" fill="#c3ccd0" opacity=".7"/>`);
    svg.push(`<circle cx="${X(geometry.camp[0])}" cy="${Y(geometry.camp[1])}" r="${CAMP_ENTRY_RADIUS * scale}" fill="#bfd4e7" fill-opacity=".4" stroke="#758fa8" stroke-dasharray="5 4"/>`);
    for (const house of geometry.houses) {
      const position = point(house); if (!position) continue;
      svg.push(`<circle cx="${X(position[0])}" cy="${Y(position[1])}" r="${Math.max(3, (house.radius || .6) * scale)}" fill="#e4d7c6" stroke="#967a58" stroke-width="1.5"/>`);
      if (!overview) text(X(position[0]) + 10, Y(position[1]) - 13, `House ${shortActor(house.owner || house.id || '')}`, 14);
    }
    for (const torch of geometry.torches) {
      const position = point(torch); if (!position) continue;
      svg.push(`<path d="M${X(position[0]) - 4},${Y(position[1])}h8M${X(position[0])},${Y(position[1]) - 4}v8" stroke="#c17b00" stroke-width="2.5"/>`);
    }
    for (let actorIndex = 0; actorIndex < actors.length; actorIndex++) {
      const actor = actors[actorIndex], color = COLORS[actorIndex % COLORS.length];
      const track = replay.positions.filter(row => row.actor === actor);
      const moving = track.filter((row, rowIndex) => rowIndex === 0 || distance(row.position, track[rowIndex - 1].position) > 1e-10);
      svg.push(`<path d="${moving.map((row, rowIndex) => `${rowIndex ? 'L' : 'M'}${X(row.position[0]).toFixed(2)},${Y(row.position[1]).toFixed(2)}`).join('')}" fill="none" stroke="${color}" stroke-width="${overview ? 1.5 : 1.8}" stroke-opacity=".72"/>`);
      const initial = track[0].position, final = track.at(-1).position;
      svg.push(`<circle cx="${X(initial[0])}" cy="${Y(initial[1])}" r="6" fill="#fff" stroke="${color}" stroke-width="2.5"/>`);
      const firstMovement = moving[1]?.position;
      if (firstMovement) {
        const initialDirection = Math.atan2(-(firstMovement[1] - initial[1]), firstMovement[0] - initial[0]) * 180 / Math.PI;
        svg.push(`<g transform="translate(${X(initial[0])},${Y(initial[1])}) rotate(${initialDirection})"><path d="M7,0H21M21,0L16,-4M21,0L16,4" fill="none" stroke="${color}" stroke-width="2"/></g>`);
      }
      const finalPrior = [...track].reverse().find(row => distance(row.position, final) > 1e-8)?.position;
      const direction = finalPrior ? Math.atan2(-(final[1] - finalPrior[1]), final[0] - finalPrior[0]) * 180 / Math.PI : 0;
      svg.push(`<path d="M8,0L-6,-5L-6,5Z" transform="translate(${X(final[0])},${Y(final[1])}) rotate(${direction})" fill="${color}" stroke="#fff" stroke-width="1"/>`);
      text(X(initial[0]) + 9, Y(initial[1]) + 17 + actorIndex * 3, `S ${shortActor(actor)}`, 13, `fill="${color}"`);
      text(X(final[0]) + 9, Y(final[1]) - 8 - actorIndex * 3, `E ${shortActor(actor)}`, 13, `fill="${color}"`);
    }
    if (overview) svg.push(`<rect x="${X(campLimits[0])}" y="${Y(campLimits[3])}" width="${(campLimits[1] - campLimits[0]) * scale}" height="${(campLimits[3] - campLimits[2]) * scale}" fill="none" stroke="#596c7b" stroke-dasharray="6 4"/>`);
    svg.push('</g>');
    for (let value = Math.ceil(xmin / tickStep) * tickStep; value <= xmax; value += tickStep) text(X(value) - 8, plotY + plotSize + 24, fmt(value, 0), 14);
    for (let value = Math.ceil(zmin / tickStep) * tickStep; value <= zmax; value += tickStep) text(plotX - 42, Y(value) + 5, fmt(value, 0), 14);
    text(plotX + plotSize + 13, plotY + plotSize + 24, 'x', 17);
    text(plotX - 28, plotY - 12, 'z', 17);
    text(x + 22, y + panelHeight - 15, mode === 'on' ? 'Yellow: approximate unshadowed light extent; shadows omitted.' : 'Torches remain visible beacons; local light field disabled.', 15);
  }
  MODES.forEach((mode, index) => panel(mode, index, 130, campLimits, false));
  if (outside) MODES.forEach((mode, index) => panel(mode, index, 860, wideLimits, true));
  text(32, tableY + 16, 'Per actor • OFF → ON', 21, 'font-weight="700"');
  const headings = ['Actor', 'Walk distance', 'Walk / rest actions', 'Blocked', 'First house (s)', 'House time (s)', 'Sleep gates (s)'];
  const columns = [35, 140, 385, 665, 835, 1075, 1325];
  headings.forEach((heading, index) => text(columns[index], tableY + 48, heading, 16, 'font-weight="600"'));
  actors.forEach((actor, actorIndex) => {
    const pair = MODES.map(mode => summary.modes[mode].actors[actor]);
    const values = [shortActor(actor), pair.map(item => fmt(item.walk_distance)).join(' → '),
      pair.map(item => `${item.executed_action_counts.walk || 0} / ${item.executed_action_counts.rest || 0}`).join(' → '),
      pair.map(item => item.blocked_actions).join(' → '), pair.map(item => fmt(item.first_house_entry_seconds)).join(' → '),
      pair.map(item => fmt(item.inside_own_house_seconds, 0)).join(' → '), pair.map(item => fmt(item.sleep_gate_seconds, 0)).join(' → ')];
    values.forEach((value, columnIndex) => text(columns[columnIndex], tableY + 78 + actorIndex * 27, value, 16,
      columnIndex === 0 ? `fill="${COLORS[actorIndex % COLORS.length]}" font-weight="700"` : ''));
  });
  text(32, height - 48, 'Tracks: logged positions. Gates: tick-end labels. House time: sampled position estimate. Blank arrival means no recorded entry.', 16);
  text(32, height - 22, 'Camp dashed circle: distance ≤ 1.25. Sleeping and capacity_sleep count as sleep gates; house_idle is reported separately in JSON.', 15);
  svg.push('</g></svg>');
  return svg.join('\n');
}

async function main() {
  const [root, outputJson, outputPng, sharpPath] = process.argv.slice(2);
  assert.ok(root && outputJson && outputPng, 'ROOT OUTPUT_JSON OUTPUT_PNG [SHARP_MODULE_PATH] required');
  const outputSvg = outputPng.replace(/\.png$/i, '') + '.svg';
  const outputs = [outputJson, outputPng, outputSvg].map(filename => path.resolve(filename));
  assert.equal(new Set(outputs).size, 3, 'Output filenames must be distinct');
  for (const filename of outputs) assert.ok(!fs.existsSync(filename), `Refusing to overwrite existing output: ${filename}`);
  const analysis = analyzeRoot(path.resolve(root));
  const source = renderSvg(analysis);
  const sharp = require(sharpPath || 'sharp');
  const png = await sharp(Buffer.from(source)).png().toBuffer();
  for (const filename of outputs) fs.mkdirSync(path.dirname(filename), { recursive: true });
  // Exclusive creation preserves earlier analysis artifacts and all replay inputs.
  fs.writeFileSync(outputSvg, source, { flag: 'wx' });
  fs.writeFileSync(outputPng, png, { flag: 'wx' });
  fs.writeFileSync(outputJson, JSON.stringify(compact(analysis.summary), null, 2) + '\n', { flag: 'wx' });
  console.log(JSON.stringify({ output_json: path.resolve(outputJson), output_png: path.resolve(outputPng), output_svg: path.resolve(outputSvg),
    start_comparison: analysis.summary.start_comparison, first_divergence: analysis.summary.first_divergence,
    actors: Object.fromEntries(MODES.map(mode => [mode, Object.fromEntries(Object.entries(analysis.summary.modes[mode].actors)
      .map(([actor, item]) => [actor, { night_counts: item.night_counts, walk_distance: item.walk_distance,
        blocked_actions: item.blocked_actions, first_camp_entry_seconds: item.first_camp_entry_seconds,
        first_house_entry_seconds: item.first_house_entry_seconds, inside_own_house_seconds: item.inside_own_house_seconds,
        gate_seconds: item.gate_seconds, final_position: item.final_position }]))])) }, null, 2));
}

module.exports = { analyzeRoot, renderSvg, visibilitySummary, counterDifference, firstDivergence, isFinished };
if (require.main === module) main().catch(error => { console.error(error.stack || error); process.exitCode = 1; });
