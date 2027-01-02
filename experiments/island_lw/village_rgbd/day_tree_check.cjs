// Offline cross-check of island tree footprints against the four-house cameras.
// Interval [from, until) uses elapsed (not day-relative) seconds of day.json.
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const {createHash} = require('node:crypto');
const assert = require('node:assert/strict');
const [dir,input,actor,first,last] = process.argv.slice(2);
const from=Number(first), until=Number(last);
assert(dir && input && actor && Number.isSafeInteger(from) && Number.isSafeInteger(until),
  'Usage: node day_tree_check.cjs RUN_DIR INPUT_JSON npc_d FROM UNTIL');
const read=name=>fs.readFileSync(join(dir,name));
const {conditions,trial,resolved}=JSON.parse(read('day.json'));
function verified(bytes,expected) {
  assert.equal(createHash('sha256').update(bytes).digest('hex'),expected);
  return bytes;
}
const index=conditions.actors.indexOf(actor);
assert(index>=0 && from>=0 && from<until && until<trial.length);
const {scene}=JSON.parse(verified(fs.readFileSync(input),conditions.source_sha));
const geometry=JSON.parse(verified(read('geometry.json'),conditions.geometry_sha));
const bytes=verified(read('mesh.bin'),conditions.mesh_sha);
assert.equal(bytes.length%40,0);
const mesh=new Float32Array(bytes.buffer,bytes.byteOffset,bytes.length/4);
const balls=JSON.parse(read('plants.json')).flatMap(p=>[...p.bare,...p.crop]);

// Only original island trees whose radii were not replaced by village parts.
// Exclude even an unloaded fruit stem from the set of missing trunks.
// Check every static triangle's bounding box and all dynamic plant balls,
// including crops absent at that second. A possible overlap is inconclusive.
function absent({x,z,radius}) {
  if (geometry.obstacles.some(o=>o.x===x && o.z===z)) return false;
  if (balls.some(([a,,b,r])=>Math.hypot(a-x,b-z)<=r+radius)) return false;
  for (let i=0;i<mesh.length;i+=10) {
    if (Math.max(mesh[i+1],mesh[i+4],mesh[i+7])<=0) continue;
    const gap=(j,v)=>Math.max(0,Math.min(mesh[j],mesh[j+3],mesh[j+6])-v,
      v-Math.max(mesh[j],mesh[j+3],mesh[j+6]));
    if (Math.hypot(gap(i,x),gap(i+2,z))<=radius) return false;
  }
  return true;
}
const trees=scene.obstacles.filter(o=>o.world_id && o.kind===1 && o.solid);
const hits=new Map();
const margin=.2, span=.5; // moving_world.jl and day.jl, nominal walk only
let walks=0,unobserved=0,stationary=0,matched=0,movingHits=0;
for (let t=from;t<until;t++) {
  if (trial[t].actions[index]!=='walk') continue;
  walks++;
  const yaw=trial[t+1].gaze[index]?.yaw;
  if (!Number.isFinite(yaw)) {unobserved++;continue}
  const [x,z]=trial[t].positions[index];
  const [vx,vz]=resolved[t].velocities[index];
  const length=Math.hypot(vx,vz);
  const dx=Math.sin(yaw*Math.PI/180),dz=Math.cos(yaw*Math.PI/180);
  // Pre-peer velocities validate the frame convention on successful walks.
  assert(Math.hypot(vx-length*dx,vz-length*dz)<1e-7,'Heading mismatch at '+t);
  if (!length) stationary++;
  let hit=false;
  for (const tree of trees) {
    const a=tree.x-x,b=tree.z-z;
    const u=Math.max(0,Math.min(span,a*dx+b*dz));
    if (Math.hypot(a-u*dx,b-u*dz)>tree.radius+margin) continue;
    const key=tree.world_id;
    if (!hits.has(key)) hits.set(key,{id:key,x:tree.x,z:tree.z,radius:tree.radius,
      absent:absent(tree),stopped:0,moved:0,first:t,last:t});
    const record=hits.get(key);
    record.last=t;
    if (length) record.moved++; else record.stopped++;
    hit ||= record.absent;
  }
  if (hit) {if (length) movingHits++; else matched++}
}
console.log(JSON.stringify({actor,from,until,walks,unobserved,stationary,matched,movingHits,
  trees:[...hits.values()].sort((a,b)=>b.stopped-a.stopped)},null,2));
