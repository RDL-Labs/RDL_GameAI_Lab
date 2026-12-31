// node gui-p5/village/check-outing.cjs [path/to/day-435/input.json]
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {createHash} = require("node:crypto");
const {extract, source} = require("./extract-outing.cjs");
const report = require("../../experiments/island_lw/peer_passage/trust_outings.json");
const village = require("../../experiments/island_lw/village_encounters.json");
const sha = bytes => createHash("sha256").update(bytes).digest("hex");
const read = name => fs.readFileSync(path.join(__dirname, name + ".js"), "utf8");
const {data, villagePoint, villageBounds: bounds, shoreAt, villageTrack, villagePose, villageOutcomes, villageProgress} = vm.runInNewContext(
  ["district", "outskirts", "recording", "outing-data"].map(read).join("\n") +
  "\n({data:JSON.stringify(villageOuting), villagePoint, villageBounds, shoreAt, villageTrack, villagePose, villageOutcomes, villageProgress})");
const outing = JSON.parse(data);
const {frames, finalPositions, people, seed, mode, source_sha} = outing;
assert.deepEqual([seed, mode, source_sha, frames.length], [20261009, "learned", report.source_sha, 600]);
assert.equal(source_sha, village.input_sha256);
assert.equal(frames.length, report.seconds);
const run = report.runs.find(row => row.seed === seed && row.mode === mode);
assert.deepEqual(people, run.people);
assert.deepEqual(people.map(p => p.actor), ["npc_a", "npc_b", "npc_c", "npc_d"]);
// Keep a separate endpoint. No choice or observation is recorded at second 600.
const track = villageTrack(frames, finalPositions);
assert.equal(track.length, frames.length + 1);
// Synthetic contact, slide and stop within one step. Seeking across the
// contact must use the recorded segments in both directions.
const motion = {times:[0,.25,.75,1], paths:[[[0,6],[1,6],[1,7],[1,7]]]};
const contact = villageTrack([{sec:0, positions:[[0,6]], actions:["walk"], active:[true], motion}], [[1,7]]);
for (const [phase, x, z] of [[.125,1,0],[.25,2,0],[.5,2,-1],[.9,2,-2],[.125,1,0]]) {
  const pose = villagePose(contact[0][0], phase);
  assert.deepEqual([pose.x, pose.z, pose.action], [x, z, "walk"]);
}
assert.equal(villagePose(contact[0][0], .75).speed, 0);
assert.equal(villagePose(contact[1][0], 0).action, null);
function positions(t) {
  return t === frames.length ? finalPositions : frames[t].positions;
}
for (let t = 0; t <= frames.length; t++) {
  assert.equal(positions(t).length, 4);
  for (const [i, p] of positions(t).entries()) {
    assert.ok(p.length === 2 && p.every(Number.isFinite));
    const [x, z] = villagePoint(p);
    assert.ok(x >= bounds.west && x <= bounds.east && z >= bounds.north && z <= bounds.south && z > shoreAt(x));
    const pose = track[t][i];
    assert.deepEqual([pose.x, pose.z, pose.action, pose.active],
      [x, z, frames[t]?.actions[i] ?? null, frames[t]?.active[i] ?? false]);
  }
  if (t === frames.length) break;
  const {sec, active, actions, sight} = frames[t];
  assert.equal(sec, t);
  assert.ok(active.length === 4 && active.every(a => typeof a === "boolean"));
  assert.ok(actions.length === 4 && actions.every(a => typeof a === "string" && a.length));
  assert.equal(sight.length, 6);
  let k = 0;
  for (let i = 0; i < 4; i++) for (let j = i + 1; j < 4; j++) {
    const mask = sight[k++];
    assert.ok([0,1,2,3].includes(mask) && (!(mask & 1) || active[i]) && (!(mask & 2) || active[j]));
  }
}

// A receipt at t follows the action selected at t-1. A pickup is successful
// only with a receipt, and delivered refs identify the exact collected units.
people.forEach((person, i) => {
  const distance = t => Math.hypot(...positions(t)[i].map((v, j) => v - report.home[j]));
  for (const {depart, arrival} of person.trips) {
    assert.ok(0 < depart && depart < arrival && arrival <= frames.length);
    assert.ok(distance(depart-1) <= report.clearing && distance(depart) > report.clearing);
    assert.ok(distance(arrival-1) > report.deposit && distance(arrival) <= report.deposit);
  }
  const collected = new Map();
  for (const {t, x, z, op} of person.pickups) {
    assert.equal(frames[t-1].actions[i], "pickup");
    assert.deepEqual(positions(t)[i], [x, z]);
    assert.ok(!collected.has(op));
    collected.set(op, t);
  }
  const delivered = new Set();
  for (const {t, refs} of person.deposits) {
    assert.equal(frames[t-1].actions[i], "deposit");
    assert.ok(distance(t) <= report.deposit);
    for (const ref of refs) {
      assert.ok(collected.get(ref) < t && !delivered.has(ref));
      delivered.add(ref);
    }
  }
  assert.equal(delivered.size, person.unloaded);
});
const trips = people.flatMap(p => p.trips);
const totals = [trips.length, trips.filter(t => t.arrival != null).length, trips.filter(t => t.load > 0).length,
  people.flatMap(p => p.pickups).length, people.reduce((n,p) => n+p.unloaded, 0)];
assert.deepEqual(totals, [run.departures, run.returns, run.loaded, run.pickups, run.unloaded]);
assert.deepEqual(totals, [6,6,4,9,5]);
const events = villageOutcomes(people);
assert.equal(events.length, 25); // 6 departures, 6 returns, 9 pickups, 4 deposits
const progress = (t, actor) => {
  const {picked, unloaded} = villageProgress(events, t, actor);
  return [picked, unloaded];
};
assert.deepEqual(progress(20, 1), [0,0]);
assert.deepEqual(progress(21, 1), [1,0]);
assert.deepEqual(progress(27, 1), [1,0]);
assert.deepEqual(progress(28, 1), [2,0]);
assert.deepEqual(progress(61, 1), [2,0]);
assert.deepEqual(progress(62, 1), [2,1]);
assert.deepEqual(progress(490, 2), [3,2]);
assert.deepEqual(progress(600, -1), [9,5]);
assert.deepEqual(Array.from(events.find(e => e.sec === 490 && e.i === 2).sources, pickup => pickup.t), [397,423]);
// Seek backwards across the deposit and the pickup. No future receipts remain.
assert.deepEqual(progress(489, 2), [3,0]);
assert.equal(villageProgress(events, 489, 2).next.sec, 490);
assert.deepEqual(progress(422, 2), [2,0]);
assert.deepEqual(progress(0, -1), [0,0]);
assert.deepEqual(progress(490, 2), [3,2]);
assert.equal(JSON.stringify(outing), data, "view must preserve the recording");
assert.equal(sha(data), "bc47e04aed728905b9fb50c3530645a5a933f2940ad152242ee700c4865da782");
if (fs.existsSync(source)) {
  assert.deepEqual(outing, extract(JSON.parse(fs.readFileSync(source, "utf8"))));
  console.log("PASS original trace, resolved paths, endpoint and receipts");
}
if (process.argv[2]) {
  assert.equal(sha(fs.readFileSync(process.argv[2])), source_sha);
  console.log("PASS day 435 input SHA-256");
}
console.log("PASS pinned outing, 600 steps, 6 returns, 4 loaded, 9 pickups, 5 units unloaded");
