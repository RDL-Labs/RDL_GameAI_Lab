// Convert one four-house far trial. Keep recorded exposure and contact timing,
// but leave map data, diagnostics and the other condition outside the replay.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {extractVillageRecording} = require("./extract-outing.cjs");

function extractFar(raw, world) {
  const {seconds, seed, source_sha, geometry_sha, field_sha, layout, home} = world;
  assert.deepEqual(home, [0, 6], "Unexpected origin for villagePoint");
  assert.match(field_sha, /^[a-f0-9]{64}$/);
  assert.ok(Number.isInteger(seconds) && seconds > 0);
  const recording = extractVillageRecording({
    ...raw, seed, source_sha, geometry_sha, layout,
    mode:raw.label, seconds:raw.stats.seconds
  }, seconds, "far");
  // Frames describe the start of the second. An absent view is unknown,
  // including when the actor is inactive. Do not synthesize a gaze or sleep.
  let views = 0;
  for (const {actions, active, gaze, sight} of recording.frames) {
    assert.equal(actions.length, 4);
    assert.equal(active.length, 4);
    assert.equal(sight.length, 6);
    assert.equal(gaze.length, 4);
    for (const view of gaze) {
      if (view === null) continue;
      assert.ok([view.yaw, view.down, view.width].every(Number.isFinite));
      if (view.foot) assert.ok([view.foot.yaw, view.foot.down, view.foot.width].every(Number.isFinite));
      views++;
    }
  }
  assert.equal(views, raw.stats.frames);
  let picked = 0, stored = 0;
  for (const [i, person] of recording.people.entries()) {
    const receipt = new Set();
    for (const {depart, arrival} of person.trips) {
      assert.ok(Number.isInteger(depart) && depart > 0 && depart <= seconds);
      assert.ok(arrival === null || Number.isInteger(arrival) && arrival >= depart && arrival <= seconds);
    }
    for (const {op, t, x, z} of person.pickups) {
      assert.equal(recording.frames[t-1]?.actions[i], "pickup");
      assert.deepEqual([x, z], raw.resolved[t-1].paths[i].at(-1));
      assert.ok(!receipt.has(op), "Duplicate pickup");
      receipt.add(op);
    }
    for (const {t, refs} of person.deposits) {
      assert.equal(recording.frames[t-1]?.actions[i], "deposit");
      for (const ref of refs) assert.ok(receipt.delete(ref), "Unknown or repeated deposit");
    }
    assert.equal(person.pickups.length - receipt.size, person.unloaded);
    picked += person.pickups.length;
    stored += person.unloaded;
  }
  assert.equal(picked, raw.stats.picks);
  assert.equal(stored, raw.stats.unloaded);
  return {...recording, field_sha};
}

function readFar(dir) {
  const read = name => JSON.parse(fs.readFileSync(path.join(dir, name + ".json"), "utf8"));
  return extractFar(read("far"), read("world"));
}

module.exports = {extractFar, readFar};
