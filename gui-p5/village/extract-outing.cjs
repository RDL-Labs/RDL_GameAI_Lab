// node gui-p5/village/extract-outing.cjs [20261009-learned.json] [--check]
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const report = require("../../experiments/island_lw/peer_passage/trust_outings.json");
const source = path.resolve(__dirname, "../../outputs/peer-passage/trust-outings/20261009-learned.json");
// Match the endpoint check in trust_outings.jl. Splitting a velocity at
// another pair's contact can change the last bit of an unaffected path.
const endpointToleranceLW = 1e-10;

function extractRecording(raw, expectedSeconds = 600, expectedMode = "learned") {
  const {seed, mode, source_sha, trial, resolved, seconds} = raw;
  assert.deepEqual([seed, mode, source_sha, seconds], [20261009, expectedMode, report.source_sha, expectedSeconds]);
  assert.equal(trial.length, seconds);
  assert.equal(resolved.length, seconds);
  const finalPositions = resolved.at(-1).paths.map(points => points.at(-1));
  const frames = resolved.map(({times, paths}, sec) => {
    assert.equal(trial[sec].sec, sec);
    assert.equal(paths.length, 4);
    assert.equal(times[0], 0);
    assert.equal(times.at(-1), 1);
    assert.ok(times.every((t, k) => Number.isFinite(t) && (!k || t > times[k-1])));
    assert.ok(paths.every(points => points.length === times.length &&
      points.every(p => p.length === 2 && p.every(Number.isFinite))));
    assert.deepEqual(paths.map(points => points[0]), trial[sec].positions);
    const next = trial[sec+1]?.positions ?? finalPositions;
    if (times.length === 2) assert.deepEqual(paths.map(points => points.at(-1)), next);
    else paths.forEach((points, i) => {
      const [x, z] = points.at(-1);
      assert.ok(Math.hypot(x - next[i][0], z - next[i][1]) < endpointToleranceLW);
    });
    // Keep the common contact clock only when a step has interior samples.
    return times.length === 2 ? trial[sec] : {...trial[sec], motion: {times, paths}};
  });
  const people = raw.people.map(({actor, trips, pickups, deposits, unloaded}) =>
    ({actor, trips, pickups, deposits, unloaded}));
  assert.deepEqual(people.map(p => p.actor), ["npc_a", "npc_b", "npc_c", "npc_d"]);
  return {seed, mode, source_sha, frames, finalPositions, people};
}

function extract(raw) {
  const recording = extractRecording(raw);
  assert.equal(raw.geometry_sha, undefined);
  assert.equal(raw.layout, undefined);
  assert.ok(recording.frames.every(f => !f.motion));
  const {seed, mode, people} = recording;
  assert.deepEqual(people, report.runs.find(r => r.seed === seed && r.mode === mode).people);
  return recording;
}

function extractObstacles(raw) {
  // Full-day RGBD recordings include cognitive state changes for all actors.
  // Keep the 600-second contract for the original obstacle recordings.
  return extractVillageRecording(raw, raw.cognition ? 17280 : 600, "learned");
}

function extractVillageRecording(raw, expectedSeconds, expectedMode) {
  assert.match(raw.geometry_sha, /^[a-f0-9]{64}$/);
  const recording = {...extractRecording(raw, expectedSeconds, expectedMode), geometry_sha: raw.geometry_sha};
  // Unrecorded approaches stay unknown. Never infer them from later receipts.
  for (const {actor, sec, episode, ref, appearance} of raw.approaches ?? []) {
    const person = recording.people.find(p=>p.actor===actor);
    assert.ok(person && Number.isInteger(sec) && sec>=0 && sec<raw.seconds);
    const entries = person.approaches ??= [];
    const last = entries.at(-1);
    assert.ok(Number.isInteger(episode) && episode>0 && Number.isInteger(ref) && ref>=0);
    assert.ok(!last || (sec>last.sec && episode>last.episode));
    assert.equal(typeof appearance,'string');
    entries.push({sec,episode,ref,appearance});
  }
  // Keep actual state transitions, not one copy of the state per frame.
  // A resident can be inactive outside. This is not an indoor flag.
  if (raw.cognition) {
    recording.cognition = {};
    for (const {actor} of recording.people) {
      const changes = raw.cognition[actor];
      assert.equal(changes[0].sec, 0);
      recording.cognition[actor] = changes.map(({sec, state}, k) => {
        assert.ok(Number.isInteger(sec) && sec < raw.seconds && (!k || changes[k-1].sec < sec));
        assert.equal(typeof state, "string");
        return {sec, state};
      });
    }
  }
  // Successful transfers already have receipts in people. Compact consecutive
  // explicit failures, never infer failure from an absent or older record.
  for (const {actor, sec, action, status} of raw.storage ?? []) {
    if (!(action === "pickup" && status === "not_found" ||
          action === "deposit" && status === "unavailable")) continue;
    const i = recording.people.findIndex(p => p.actor === actor);
    assert.equal(recording.frames[sec]?.actions[i], action);
    const failures = recording.people[i].failures ??= [];
    const last = failures.at(-1);
    assert.ok(!last || sec >= last.end);
    if (last?.end === sec) last.end++;
    else failures.push({sec, end:sec+1});
  }
  if (Object.hasOwn(raw, "layout")) {
    const {villageLayout} = require("./layout.js");
    assert.ok(raw.layout, "Missing obstacle recording layout");
    const layout = villageLayout(raw.layout);
    // The local trial starts each actor at their own fire-side entrance.
    // Match PERSONAL_HOUSE_DEFAULTS.radius in src/lw/world/personal_houses.jl.
    const houseRadiusLW = 0.6;
    for (const [i, id] of ["A", "B", "C", "D"].entries()) {
      const [dx, dz] = layout.houses[id];
      const fraction = 1 - houseRadiusLW / Math.hypot(dx, dz);
      const [x, z] = recording.frames[0].positions[i];
      assert.ok(Math.hypot(x - report.home[0] - fraction * dx,
        z - report.home[1] - fraction * dz) < endpointToleranceLW,
        "Recording does not start at house " + id);
    }
    recording.layout = layout;
  }
  return recording;
}

if (require.main === module) {
  const file = process.argv.slice(2).find(arg => arg !== "--check") ?? source;
  const {seed, mode, source_sha, frames, finalPositions, people} = extract(JSON.parse(fs.readFileSync(file, "utf8")));
  const script = [
    "// Generated by extract-outing.cjs. Positions before each action, receipts after it.",
    "const villageOuting = {",
    `  seed:${seed}, mode:${JSON.stringify(mode)}, source_sha:${JSON.stringify(source_sha)},`,
    "  frames:[",
    frames.map(f => JSON.stringify(f)).join(",\n"),
    "  ],",
    "  finalPositions:" + JSON.stringify(finalPositions) + ",",
    "  people:" + JSON.stringify(people),
    "};", ""
  ].join("\n");
  const target = path.join(__dirname, "outing-data.js");
  if (process.argv.includes("--check")) {
    assert.ok(fs.readFileSync(target, "utf8").replaceAll("\r\n", "\n") === script, "outing-data.js is stale");
  } else fs.writeFileSync(target, script);
  console.log("PASS outing extraction", seed, mode, frames.length, "frames");
}

module.exports = {extract, extractObstacles, extractVillageRecording, source};
