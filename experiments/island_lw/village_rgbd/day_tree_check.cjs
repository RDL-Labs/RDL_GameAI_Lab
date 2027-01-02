// Offline cross-check of island tree footprints against the four-house cameras.
// Interval [from, until) uses elapsed (not day-relative) seconds of day.json.
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const {createHash} = require('node:crypto');
const assert = require('node:assert/strict');

function verified(bytes,expected) {
  assert.equal(createHash('sha256').update(bytes).digest('hex'),expected);
  return bytes;
}

// Mirror geometry_with_stems (stride_field.jl) and village_obstacle_layers
// (village_obstacles.jl). The first stem ball is the Float32 base, even
// without stock. Existing forage trunks keep their exported radii.
function physicalTrees(scene,geometry,plants,addedStems) {
  const stemColor=0x754632, eyeHeight=.64; // vision.jl, village_obstacles.jl
  const centre=o=>o.x+','+o.z;
  const parts=geometry.obstacles.filter(o=>o.kind==='tree' && o.solid);
  const forage=new Set(parts.filter(o=>o.forage).map(centre));
  const originalParts=parts.length;
  assert.equal(plants.length,scene.food.length);
  plants.forEach(({bare},i)=>{
    const {x,z}=scene.food[i], key=centre(scene.food[i]);
    const stems=bare.filter(b=>b[4]===stemColor), base=stems[0];
    if (!base) return;
    assert.equal(Math.fround(base[0]),Math.fround(x));
    assert.equal(Math.fround(base[2]),Math.fround(z));
    if (forage.has(key)) return;
    parts.push({id:'tree:camera:'+(i+1),x,z,radius:Math.fround(base[3]),
      height:Math.max(...stems.map(b=>b[1]+b[3]))});
    forage.add(key);
  });
  assert.equal(parts.length-originalParts,addedStems);
  const trees=scene.obstacles.filter(o=>o.kind===1 && o.solid)
    .map(({world_id:id,x,z,radius})=>({id,x,z,radius,source:'island'}));
  const originals=new Map(trees.map(tree=>[centre(tree),tree]));
  for (const [i,part] of parts.entries()) {
    const {id,x,z,radius,height}=part;
    const original=originals.get(centre(part));
    const source=i<originalParts?'geometry':'stem';
    // High replacements inherit the original world ID. Low parts coexist.
    if (original && height>=eyeHeight) Object.assign(original,{radius,source});
    else trees.push({id,x,z,radius,source});
  }
  return trees;
}

// Check every static triangle's bounding box and all dynamic plant balls,
// including crops absent at that second. A possible overlap is inconclusive,
// and geometry.json alone says nothing about which mesh was rendered.
function absent({x,z,radius},mesh,balls) {
  if (balls.some(([a,,b,r])=>Math.hypot(a-x,b-z)<=r+radius)) return false;
  for (let i=0;i<mesh.length;i+=10) {
    if (Math.max(mesh[i+1],mesh[i+4],mesh[i+7])<=0) continue;
    const gap=(j,v)=>Math.max(0,Math.min(mesh[j],mesh[j+3],mesh[j+6])-v,
      v-Math.max(mesh[j],mesh[j+3],mesh[j+6]));
    if (Math.hypot(gap(i,x),gap(i+2,z))<=radius) return false;
  }
  return true;
}
function analyze(read,input,actor,from,until) {
  const {conditions,trial,resolved}=JSON.parse(read('day.json'));
  const index=conditions.actors.indexOf(actor);
  assert(index>=0 && from>=0 && from<until && until<=trial.length);
  assert.equal(resolved.length,trial.length);
  const {scene}=JSON.parse(verified(input,conditions.source_sha));
  const geometry=JSON.parse(verified(read('geometry.json'),conditions.geometry_sha));
  const plants=JSON.parse(read('plants.json'));
  const trees=physicalTrees(scene,geometry,plants,conditions.added_stems);
  const balls=plants.flatMap(p=>[...p.bare,...p.crop]);
  function loadMesh(name,sha) {
    const bytes=verified(read(name),sha);
    assert.equal(bytes.length%40,0);
    return new Float32Array(bytes.buffer,bytes.byteOffset,bytes.length/4);
  }
  const meshes={'mesh.bin':loadMesh('mesh.bin',conditions.mesh_sha)};
  const change=conditions.standard_crowns_from??Infinity;
  if (change!==Infinity) {
    assert(Number.isSafeInteger(change) && change>0 && change<trial.length);
    meshes['standard.bin']=loadMesh('standard.bin',conditions.standard_mesh_sha);
  }
  const hits=new Map();
  const margin=.2, span=.5; // moving_world.jl and day.jl, nominal walk only
  let walks=0,unobserved=0,stationary=0,unknownStationary=0;
  let treeStopped=0,treeMoving=0,matched=0,movingHits=0;
  for (let t=from;t<until;t++) {
    if (trial[t].actions[index]!=='walk') continue;
    walks++;
    const [vx,vz]=resolved[t].velocities[index];
    const length=Math.hypot(vx,vz);
    if (!length) stationary++;
    const yaw=trial[t+1]?.gaze[index]?.yaw;
    if (!Number.isFinite(yaw)) {
      unobserved++;
      if (!length) unknownStationary++;
      continue;
    }
    const [x,z]=trial[t].positions[index];
    const dx=Math.sin(yaw*Math.PI/180),dz=Math.cos(yaw*Math.PI/180);
    // Pre-peer velocities validate the frame convention on successful walks.
    assert(Math.hypot(vx-length*dx,vz-length*dz)<1e-7,'Heading mismatch at '+t);
    const mesh=t>=change?'standard.bin':'mesh.bin';
    let hit=false, missing=false;
    for (const tree of trees) {
      const a=tree.x-x,b=tree.z-z;
      const u=Math.max(0,Math.min(span,a*dx+b*dz));
      if (Math.hypot(a-u*dx,b-u*dz)>tree.radius+margin) continue;
      const key=mesh+':'+tree.id;
      if (!hits.has(key)) hits.set(key,{...tree,mesh,absent:absent(tree,meshes[mesh],balls),
        stopped:0,moved:0,first:t,last:t});
      const record=hits.get(key);
      record.last=t;
      if (length) record.moved++; else record.stopped++;
      hit=true;
      missing ||= record.absent;
    }
    // Count each walk once, even if the nominal segment crosses two trunks.
    // Preserve matched/movingHits as the subset with no possible visual cover.
    if (hit) {if (length) treeMoving++; else treeStopped++}
    if (missing) {if (length) movingHits++; else matched++}
  }
  const otherStationary=stationary-treeStopped-unknownStationary;
  return {actor,from,until,walks,unobserved,stationary,unknownStationary,otherStationary,
    physicalTrees:trees.length,treeStopped,treeMoving,matched,movingHits,
    trees:[...hits.values()].sort((a,b)=>b.stopped-a.stopped)};
}
module.exports={analyze};
if (require.main===module) {
  const [dir,input,actor,first,last,secondDir]=process.argv.slice(2);
  const from=Number(first), until=Number(last);
  assert(dir && input && actor && Number.isSafeInteger(from) && Number.isSafeInteger(until),
    'Usage: node day_tree_check.cjs RUN_DIR INPUT_JSON npc_d FROM UNTIL [SECOND_RUN_DIR]');
  const source=fs.readFileSync(input);
  const run=folder=>analyze(name=>fs.readFileSync(join(folder,name)),source,actor,from,until);
  const before=run(dir);
  console.log(JSON.stringify(secondDir?{before,after:run(secondDir)}:before,null,2));
}
