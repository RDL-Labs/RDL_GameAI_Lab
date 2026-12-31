// Validate before interpreting the counterfactual. No logs are fed into LW.
const fs = require('node:fs'), path = require('node:path'), assert = require('node:assert/strict');
const read = (dir, file) => JSON.parse(fs.readFileSync(path.join(dir, file + '.json'), 'utf8'));
const [source, dir] = process.argv.slice(2);
const probe = read(dir, 'probe'), original = read(source, 'gpu'), replay = read(dir, 'replay');
const n = probe.seconds, start = probe.stop;
assert.equal(original.seconds, 17280);
assert.equal(probe.actor, 'npc_c');
assert.equal(original.people[2].actor, probe.actor);
for (const name of ['trial','resolved'])
  assert.deepEqual(replay[name], original[name].slice(0,n), name);
assert.deepEqual(replay.storage, original.storage.filter(t => t.sec < n), 'storage');
assert.deepEqual(replay.views, read(source,'gpu-views').filter(t => t.sec < n), 'views');
const selected = probe.samples.filter(s => s.sec >= start);
assert.equal(selected.length, n-start);
assert.equal(new Set(selected.map(s=>s.p.join(','))).size,1,'C moved during the diagnosis interval');
const states = replay.views.filter(x => x.a===probe.actor);
const cases = probe.samples.map((s,i) => {
  const plan = probe.decisions[i], sec=s.sec;
  assert.equal(sec,plan.sec);
  assert.equal(sec,states[sec].sec);
  assert.equal(plan.action,original.trial[sec].actions[2]);
  assert.deepEqual(s.p,original.trial[sec].positions[2]);
  assert.equal(states[sec].blocked,s.directions.filter(d=>!d.image).length);
  return {...s,plan,food:states[sec].food};
});
const countBy = labels => {
  const counts = {};
  for (const label of labels) counts[label]=(counts[label]??0)+1;
  return counts;
};
const at = selected[0];
assert.equal(at.sec,start);
assert.equal(probe.sweep.length,360);
// Independent witness for this particular mesh. Restrict to the low green
// tufts and branch colours. A sample within the body corridor is sufficient
// to block it even if other surfaces are closer. No material labels feed LW.
const camera = read(source,'timing').conditions.camera;
const rad = deg=>deg*Math.PI/180;
function crownWitness(pair, angle) {
  const w=pair.width, extent=Math.tan(rad(camera.hfov/2)), pitch=rad(camera.down);
  let hit=null;
  for(const [side,frame] of pair.images.entries()) {
    const turn=rad((side?1:-1)*camera.yaw);
    for(let row=0;row<w/2;row++) for(let col=0;col<w;col++) {
      const color=frame.rgb[row][col], depth=frame.depth[row][col];
      if(color!==0x548a33 && color!==0x8f5339) continue;
      const x=((2*col+1)/w-1)*extent, y=(.5-(2*row+1)/w)*extent;
      const z=y*Math.sin(pitch)+Math.cos(pitch);
      const height=.64+depth*(y*Math.cos(pitch)-Math.sin(pitch));
      const r=depth*(x*Math.cos(turn)+z*Math.sin(turn));
      const f=depth*(z*Math.cos(turn)-x*Math.sin(turn));
      if((side?r<0:r>=0)||f<0||height<=.17||height>=.7||Math.hypot(r,f)>=1.75)continue;
      const along=f*Math.cos(rad(angle))+r*Math.sin(rad(angle));
      const across=r*Math.cos(rad(angle))-f*Math.sin(rad(angle));
      if(along<=0||Math.abs(across)>=.2)continue;
      const gap=along-Math.sqrt(.04-across**2);
      if(!hit||gap<hit.gap)hit={angle,side,row,col,color:color.toString(16),height,gap};
    }
  }
  return hit;
}
const stopped=read(dir,'original_'+start);
const witnesses=at.directions.map(d=>{
  const hit=crownWitness(stopped,d.angle);
  assert(hit && Math.abs(hit.gap-d.gap)<1e-6,'Reconstructed surface disagrees with the actual sensor');
  return hit;
});
const lastStep=cases.find(c=>c.sec===start-1);
const turn=lastStep.plan.approach;
assert(Math.abs(lastStep.heading+turn-at.heading)<1e-6);
const approachWitness=crownWitness(read(dir,'original_'+lastStep.sec),turn);
const tree = read(source,'geometry').obstacles.map(o=>({...o,edge:Math.hypot(o.x-at.p[0],o.z-at.p[1])-o.radius}))
  .sort((a,b)=>a.edge-b.edge)[0];
const methods = probe.decisions.filter(d=>d.sec>=start);
const bins = selected.flatMap(s=>s.directions);
const visibility = key => ({
  clear:bins.filter(d=>d[key]).length,
  falseBlocked:bins.filter(d=>!d[key] && d.probe_clear).length,
  falseClear:bins.filter(d=>d[key] && !d.probe_clear).length,
  secondsWithExit:selected.filter(s=>s.directions.some(d=>d[key] && d.status==='performed')).length
});
const totals = directions => ({
  candidates:directions.length,
  half:directions.filter(d=>d.step_clear).length,
  full:directions.filter(d=>d.probe_clear).length,
  status:countBy(directions.map(d=>d.status))
});
const summary = {
  source:read(source,'timing').conditions.mesh_sha, prefixSeconds:n, stop:start,
  gpuCheckedPixels:probe.checked_pixels, removedLeaves:probe.removed, removedBranches:probe.branches, nearest:tree,
  witnesses,approachWitness,
  physicalSweep:totals(probe.sweep), blockedHeadings:probe.sweep.filter(d=>!d.step_clear).map(d=>d.heading),
  interval:{
    seconds:selected.length,headings:countBy(selected.map(s=>s.heading.toFixed(3))),
    widths:countBy(selected.map(s=>s.width)),
    onlyCrown:selected.filter(s=>s.leaf_pixels+s.branch_pixels===s.width**2).length,
    minPhysicalExits:Math.min(...selected.map(s=>s.directions.filter(d=>d.status==='performed').length)),
    actions:countBy(methods.map(d=>d.action)),methods:countBy(methods.map(d=>d.method)),
    scanAngles:countBy(methods.filter(d=>d.action==='scan').map(d=>d.scan??'default')),
    physical:totals(bins),image:visibility('image'),withoutLeaves:visibility('leaf_control'),
    withoutLeavesAndBranches:visibility('crown_control')
  },
  examples:cases.filter(s=>s.sec>=start-2&&s.sec<=start+3)
};
fs.writeFileSync(path.join(dir,'passage.json'), JSON.stringify(summary,null,2)+'\n');
console.log('Matched original positions, actions, resolved motion, storage and view summaries through',n);
console.log(summary.physicalSweep, summary.interval.image, summary.interval.withoutLeaves,
  summary.interval.withoutLeavesAndBranches);
