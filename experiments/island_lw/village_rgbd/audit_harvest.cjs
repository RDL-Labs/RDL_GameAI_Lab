// Usage: node audit_harvest.cjs RAISED_RUN AUDITED_RUN
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const [original,out]=process.argv.slice(2);
const read=(dir,file)=>JSON.parse(fs.readFileSync(path.join(dir,file+'.json'),'utf8'));
const run=read(out,'replay'),rows=read(out,'harvest');
assert.deepEqual(run,read(original,'replay'),'The audit changed the raised replay');
assert.equal(rows.length,run.observed.length);
const usable=f=>f.nearby.filter(n=>n.stock>0 && n.clear);
const range=(p,q)=>Math.hypot(p[0]-q[0],p[1]-q[1]);
const seen=rows.flatMap(f=>f.visible),targets=rows.filter(f=>f.target);
const close=rows.filter(f=>usable(f).length);
const views=run.views.filter(v=>v.a==='npc_c' && v.sec>=run.change);
for(const [i,f] of rows.entries()){
  const pose=run.observed[i];
  assert.equal(f.sec,pose.sec);
  assert.equal(f.width,pose.width);
  assert.deepEqual(f.p,pose.p);
  assert.equal(f.sec,views[i].sec);
  assert.equal(f.visible.length,views[i].food);
  assert.equal(f.action,run.trial[f.sec].actions[2]);
  if(f.target){
    assert(f.gate && !f.returning);
    assert.equal(f.visible.find(v=>v.ref===f.target.ref).distance,f.target.distance);
  }
}
const result={
  actor:'npc_c',start:run.change,frames:rows.length,mesh:run.new_sha,
  foodVisible:rows.filter(f=>f.visible.length).length,observations:seen.length,
  appearance:[...new Set(seen.map(v=>v.appearance))],
  nearestEstimate:Math.min(...seen.map(v=>v.distance)),
  nearestTarget:Math.min(...targets.map(f=>f.target.distance)),
  inStockInReach:rows.filter(f=>f.nearby.some(n=>n.stock>0)).length,
  unobstructed:close.length,approaching:rows.filter(f=>f.approaching).length,
  returning:rows.filter(f=>f.returning).length,returningInReach:close.filter(f=>f.returning).length,
  pickupAttempts:rows.filter(f=>f.action==='pickup').length,
  changes:rows.filter((f,i)=>!i || f.returning!==rows[i-1].returning)
    .map(({sec,returning,choice,capacity_mode,review})=>({sec,returning,choice,capacity_mode,review})),
  selected:targets.map(f=>{
    const v=f.visible.find(v=>v.ref===f.target.ref);
    return {sec:f.sec,ref:v.ref,estimate:v.distance,wouldBindSite:v.site,action:f.action,
      reachable:usable(f).map(n=>({site:n.site,stock:n.stock,distance:n.distance,
        projectionError:range(n.q,v.xy),nearestAfterRemovingCrop:f.removed.find(r=>r.site===n.site).gap}))};
  })
};
fs.writeFileSync(path.join(out,'harvest_result.json'),JSON.stringify(result,null,2)+'\n');
console.log('PASS raised replay and food observations',result);
