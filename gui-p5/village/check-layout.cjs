// Run after exporting the standard and spacious villages. Add --replay
// after the 600 s house-store trial to check the matching evidence.
'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {createHash}=require('node:crypto');
const {villageLayout,villageSites,villageConflict,relocateVillage}=require('./layout.js');
const baseline=require('../../outputs/village-obstacles/geometry.json');
const path=require.resolve('../../outputs/village-spacious/geometry.json');
const edited=require(path);
const plan=villageLayout(require('./spacious.json'));
assert.equal(baseline.schema,1);
assert.equal(edited.schema,2);
assert.deepEqual(edited.layout,plan);
assert.deepEqual(villageSites(plan).A,[-13.6,-8]);
assert.throws(()=>villageLayout({...plan,tower:[NaN,0]}));
assert.throws(()=>villageLayout({...plan,houses:{...plan.houses,E:[5,5]}}));
assert.throws(()=>villageLayout({...plan,seat2:undefined}));
assert.equal(villageConflict(villageLayout(),baseline.obstacles,[]),null);
const check=layout=>villageConflict(layout,relocateVillage(layout,baseline.obstacles),[]);
assert.equal(check(plan),null);
const seat=edited.obstacles.find(o=>o.kind==='log');
assert.match(villageConflict(plan,edited.obstacles,[[seat.x,seat.z-6]]),/採取場所/);
const blocked=villageLayout(plan);
blocked.houses.D=[5.4,-5.4];
assert.match(check(blocked),/D宅の玄関.*tree/);
blocked.houses.D=plan.houses.A;
assert.ok(check(blocked));

const preview=relocateVillage(plan,baseline.obstacles);
const exported=new Map(edited.obstacles.map(o=>[o.id,o]));
assert.equal(exported.size,preview.length);
assert.equal(exported.size,edited.obstacles.length);
for(const {x,z,...properties} of preview){
  const {x:ox,z:oz,...actual}=exported.get(properties.id);
  assert.deepEqual(actual,properties);
  // Both exports round coordinates to 8 decimals, before and after rotation.
  assert.ok(Math.hypot(ox-x,oz-z)<2e-8,properties.id);
}
console.log('PASS layout, blocked door, preview and mesh export',preview.length);

if(process.argv.includes('--replay')){
  const raw=require('../../outputs/village-spacious/store-a.json');
  const {extractObstacles}=require('./extract-outing.cjs');
  assert.equal(raw.geometry_sha,createHash('sha256').update(fs.readFileSync(path)).digest('hex'));
  assert.equal(raw.seconds,600);
  assert.equal(raw.seed,20261009);
  assert.deepEqual(extractObstacles(raw).layout,plan);
  const other=villageLayout(plan);
  other.houses.A[0]+=1;
  assert.throws(()=>extractObstacles({...raw,layout:other}),/house A/);
  const done=raw.storage.find(r=>r.actor==='npc_a' && r.receipt && r.unload);
  assert.ok(done && done.closed && !done.receipt.shared);
  assert.equal(done.unload.amount,1);
  assert.equal(done.stored,1);
  assert.equal(done.held,0);
  const [x,z]=plan.houses.A;
  assert.ok(Math.hypot(done.position[0]-x,done.position[1]-6-z)<=.6);
  console.log('PASS spacious replay and A private store at',done.unload.us/1e6,'s');
}
