// Offline replay of the 600 s near-food trial. The first measured run of
// each arm supplies the trace. The two measured runs supply its mean time.
const assert = require('node:assert/strict');
const {createHash} = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const {extractVillageRecording} = require('./extract-outing.cjs');
const extractField = require('./extract-far-field.cjs');
const {villageLayout} = require('./layout.js');

// run_godot.jl exports the spheres from vision.jl:plant_parts in site order.
// The first crop colour identifies the model, including dormant plants.
const crops = new Map([
  [0xc2163d, ['red_berry_cluster', '木苺']],
  [0xd38230, ['brown_capped_ovoid', 'ドングリ']],
  [0xed3424, ['red_round_fruit', '果実']],
  [0xffe1d6, ['ridged_shell', '貝']]
]);
function plantSite({bare, crop, stock}) {
  const [u,,v,,color] = crop[0];
  assert.ok(crops.has(color), 'Unknown crop model');
  const [appearance, kind] = crops.get(color);
  // Shells have no stem. Undo the offset of the first shell from its site.
  const [x,,z] = appearance === 'ridged_shell' ? [u + .10, 0, v - .08] : bare[0];
  assert.ok(Number.isFinite(x) && Number.isFinite(z) && Number.isInteger(stock) && stock >= 0);
  // The shared renderer calls the displayed stock "far". No depletion
  // mask was applied to the food-detour experiment.
  return {x, z, appearance, kind, stock, far:stock};
}

function matchSites(people, sites, plants, reach) {
  const remaining = sites.map(s => s.stock);
  // A visual track ref is local to an observer, never a world site index.
  // Infer a source only if stock, type and actual reach leave one possibility.
  const pickups = people.flatMap(p => p.pickups).sort((a,b) => a.t-b.t);
  for (const pickup of pickups) {
    const candidates = [];
    const inReach = (x,z) => Math.hypot(x-pickup.x,z-pickup.z) <= reach;
    for (const [i,site] of sites.entries()) {
      if (!remaining[i] || site.kind !== pickup.kind) continue;
      // sensor.jl:acorn_contact_site checks loose nuts, not the trunk.
      const reachable = site.appearance === 'brown_capped_ovoid'
        ? plants[i].crop.some(([x,,z,,color]) => color === 0xd38230 && inReach(x,z))
        : inReach(site.x,site.z);
      if (reachable) candidates.push(i);
    }
    assert.equal(candidates.length, 1, 'Non-unique pickup source for ' + pickup.op);
    pickup.siteIndex = candidates[0];
    remaining[pickup.siteIndex]--;
  }
}

function extractRun(raw, conditions, metric, sites, plants) {
  const {seed, mode, seconds, source_sha, geometry_sha, layout, actors} = conditions;
  const {label, stats, residents} = metric;
  assert.deepEqual(raw.conditions, {...conditions, foot_width:conditions.fovea.width,
    acorn_contact:true, acorn_detour:true, food_detour:label === 'all-1'});
  assert.deepEqual(raw.stats, stats);
  assert.equal(stats.seconds, seconds);
  assert.equal(raw.start, 'return');
  // Unlike the doorway recordings, the return trial starts in the open.
  // Validate the layout against the geometry file, not the first poses.
  const run = extractVillageRecording({...raw, seed, mode, seconds, source_sha, geometry_sha},
    600, 'learned');
  assert.deepEqual(run.people.map(p => p.actor), actors);
  let exposures = 0;
  for (const {actions, active, sight, gaze} of run.frames) {
    assert.deepEqual([actions.length,active.length,sight.length,gaze.length], [4,4,6,4]);
    for (const eye of gaze) {
      if (eye === null) continue;
      assert.ok([eye.yaw, eye.down, eye.width].every(Number.isFinite));
      if (eye.foot) assert.ok([eye.foot.yaw, eye.foot.down, eye.foot.width].every(Number.isFinite));
      exposures++;
    }
  }
  assert.equal(exposures, stats.frames);
  const operations = new Set();
  let unloaded = 0, deposits = 0;
  for (const [i,person] of run.people.entries()) {
    const {actor, trips, pickups} = person;
    const resident = residents[i];
    assert.equal(resident.actor, actor);
    assert.deepEqual(pickups.map(({t,kind}) => ({t,kind})), resident.picked);
    assert.equal(trips.filter(trip => trip.arrival !== null).length, resident.returns);
    const steps = raw.acorn.actors[actor].detour_steps ?? [];
    person.detours = steps.map(({sec,ref,appearance,action,status,family,parent}) => {
      assert.deepEqual([family,parent], ['home','home']);
      assert.equal(run.frames[sec]?.actions[i], action);
      if (status === 'picked_up') {
        assert.equal(action, 'pickup');
        assert.ok(pickups.some(p => p.t === sec+1));
      }
      return {sec,ref,appearance,action,status};
    });
    // Operations become public at the end of their recorded action.
    const held = new Map();
    person.pickups = pickups.map(p => {
      assert.equal(run.frames[p.t-1]?.actions[i], 'pickup');
      assert.deepEqual(raw.resolved[p.t-1].paths[i].at(-1), [p.x,p.z]);
      assert.ok(!operations.has(p.op), 'Duplicate pickup');
      operations.add(p.op);
      held.set(p.op, p.t);
      const detour = steps.some(s => s.sec === p.t-1 && s.status === 'picked_up');
      return {...p, detour};
    });
    let stored = 0;
    for (const {t,refs,amount} of person.deposits) {
      assert.equal(run.frames[t-1]?.actions[i], 'deposit');
      const receipt = raw.receipts.find(r => r.actor === actor && r.t === t);
      assert.equal(receipt?.house, conditions.houses[actor].id);
      assert.deepEqual(receipt.position, raw.resolved[t-1].paths[i].at(-1));
      assert.deepEqual(receipt.refs, refs);
      assert.equal(amount, refs.length);
      assert.deepEqual([receipt.amount,receipt.stored_before,receipt.stored_after],
        [amount,stored,stored+amount]);
      for (const ref of refs) {
        assert.ok(held.get(ref) < t, 'Unknown, late or repeated pickup reference');
        held.delete(ref);
      }
      stored += amount;
      deposits++;
    }
    assert.equal(stored, resident.stored);
    assert.equal(stored, person.unloaded);
    unloaded += stored;
  }
  assert.equal(operations.size, stats.picks);
  assert.equal(deposits, raw.receipts.length);
  assert.equal(unloaded, stats.unloaded);
  matchSites(run.people, sites, plants, conditions.reach_lw);
  return {...run, label, layout:villageLayout(layout)};
}

function readDetour(dir) {
  const read = name => fs.readFileSync(path.join(dir,name+'.json'));
  const json = name => JSON.parse(read(name));
  const {conditions,metrics} = json('food-detour');
  const geometry = read('geometry');
  assert.equal(createHash('sha256').update(geometry).digest('hex'), conditions.geometry_sha);
  const plants = json('plants'), sites = plants.map(plantSite);
  const field = extractField({...json('terrain'), home:[0,6], layout:conditions.layout,
    sites, min_food:0, obstacles:[], added:0}, JSON.parse(geometry));
  const timings = [];
  const runs = ['nuts','all'].map(arm => {
    const pair = [1,2].map(n => metrics.find(m => m.label === arm+'-'+n));
    assert.ok(pair.every(m => m?.stats.seconds === conditions.seconds &&
      Number.isFinite(m.stats.time) && m.stats.time > 0));
    timings.push((pair[0].stats.time + pair[1].stats.time)/2);
    return extractRun(json(pair[0].label), conditions, pair[0], sites, plants);
  });
  // No per-resident cognition stream was recorded for these trials.
  return {runs, timings, field, states:[null,null]};
}

module.exports = {readDetour};
