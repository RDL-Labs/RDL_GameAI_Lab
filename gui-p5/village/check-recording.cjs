// Run with node gui-p5/village/check-recording.cjs. No browser or Julia needed.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const {createHash} = require("node:crypto");
const report = require("../../experiments/island_lw/village_encounters.json");
const read = name => fs.readFileSync(path.join(__dirname, name), "utf8");
const {doors, inbound, villagePoint, villageEncounters, villageTrack} = vm.runInNewContext(
  [read("recorded.js"), read("recording.js"),
    "({doors:villageRecording, inbound:villageReturnRecording, villagePoint, villageEncounters, villageTrack})"].join("\n"));
function check(start, frames, sha, expected) {
  const row = report.rows.find(r => r.start === start && r.seed === 20261009 && r.layout === "four_houses");
  const source = path.resolve(__dirname, "../../outputs/village-encounters-v1/" + start + "-20261009-four_houses.json");
  const raw = JSON.stringify(frames);
  if (fs.existsSync(source)) assert.deepEqual(JSON.parse(raw), JSON.parse(fs.readFileSync(source, "utf8")));
  // Pin the normalized trace even in checkouts without the generated outputs.
  assert.equal(createHash("sha256").update(raw).digest("hex"), sha);
  assert.equal(frames.length, report.seconds);
  const track = villageTrack(frames);
  frames.forEach(({sec, positions, active, actions, sight}, t) => {
    assert.equal(sec, t);
    assert.deepEqual([positions.length, active.length, actions.length, sight.length], [4,4,4,6]);
    assert.ok(actions.every(a => typeof a === "string" && a.length));
    assert.ok(active.every(a => typeof a === "boolean"));
    positions.forEach((p,i) => {
      assert.ok(p.length === 2 && p.every(Number.isFinite));
      const point = villagePoint(p), actor = track[t][i];
      assert.notEqual(point, p);
      assert.deepEqual([...point], [2*p[0], 12-2*p[1]]);
      assert.deepEqual([actor.x,actor.z,actor.action,actor.active], [...point,actions[i],active[i]]);
    });
    let k = 0;
    for (let i=0; i<4; i++) for (let j=i+1; j<4; j++) {
      const code = sight[k++];
      assert.ok([0,1,2,3].includes(code) && (!(code & 1) || active[i]) && (!(code & 2) || active[j]));
    }
  });

  // Independently read from the raw trace per village_report.jl. Skip pose 0.
  // Count the first mutual sight per uninterrupted close pass in the clearing.
  const events = Array.from(villageEncounters(frames), e => [e.sec,e.i,e.j]);
  assert.deepEqual(events, expected);
  assert.equal(events.length, row.mutual);
  assert.deepEqual([...new Set(events.map(([,i,j]) => "ABCD"[i]+"ABCD"[j]))].sort(), row.met_pairs);
  assert.equal(JSON.stringify(frames), raw, "rendering must preserve the recording");
  console.log("PASS", start, frames.length, "frames,", events.length, "mutual encounters,",
    fs.existsSync(source) ? "original trace matched" : "pinned trace matched (original absent)");
}

check("doors", doors, "aa4636d2251d92afbeb062eb67ac4f775adb1c7ebacc5263ab580a63ecd8da66",
  [[12,2,3],[21,2,3],[36,2,3],[41,1,3],[53,2,3],[70,2,3],[210,2,3]]);
check("return", inbound, "4b817e50adcf1030c103a007e7addea0c2095c09f40bdfa4876c92ef77e5d416",
  [[11,0,1],[11,1,2],[13,0,2],[15,0,1],[17,1,3],[118,1,3]]);
