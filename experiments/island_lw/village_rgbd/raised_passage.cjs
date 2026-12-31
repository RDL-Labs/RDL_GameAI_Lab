// Run after raised_passage.jl with the same DAY and OUT directories.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const [day,out]=process.argv.slice(2);
const read=(dir,file)=>JSON.parse(fs.readFileSync(path.join(dir,file+'.json'),'utf8'));
const original=read(day,'gpu'),current=read(out,'replay'),start=current.change;
const actor='npc_c',i=original.people.findIndex(p=>p.actor===actor),end=current.trial.length;
assert(i>=0 && end-start===120);
const prefix=events=>events.filter(e=>e.sec<start);
for(const key of ['trial','resolved'])assert.deepEqual(original[key].slice(0,start),current[key].slice(0,start),key);
assert.deepEqual(original.training,current.training);
assert.deepEqual(prefix(original.storage),prefix(current.storage));
const views=read(day,'gpu-views');
assert.deepEqual(prefix(views),prefix(current.views));
assert.deepEqual(original.trial[start].positions,current.trial[start].positions);
assert.equal(current.observed[0].sec,start);
const pose=current.observed[0];
const prior=require('./passage.json').examples.find(e=>e.sec===start);
for(const key of ['p','heading','width'])assert.deepEqual(pose[key],prior[key]);
assert.deepEqual(pose.directions.map(d=>d.old),prior.directions.map(d=>d.image));
const gap=p=>Math.hypot(p[0]-pose.p[0],p[1]-pose.p[1]);
function summarize(run,observations){
  const steps=run.resolved.slice(start,end);
  const first=steps.findIndex(f=>f.travel[i]>0);
  const positions=steps.map(f=>f.paths[i].at(-1));
  const actions={};
  for(const frame of run.trial.slice(start,end)){
    const action=frame.actions[i];
    actions[action]=(actions[action]??0)+1;
  }
  const samples=observations.filter(v=>v.a===actor && v.sec>=start && v.sec<end);
  return {actions,firstStepSec:first<0?null:start+first,
    moved:steps.filter(t=>t.travel[i]>0).length,travel:steps.reduce((s,t)=>s+t.travel[i],0),
    maxDistance:Math.max(...positions.map(gap)),finalDistance:gap(positions.at(-1)),final:positions.at(-1),
    observed:samples.length,allBlocked:samples.filter(x=>x.blocked===5).length,
    foodVisible:samples.filter(x=>x.food>0).length,
    receipts:run.storage.filter(e=>e.actor===actor && e.sec>=start && e.sec<end && e.status==='picked_up').length};
}
const result={start,end,mesh:current.new_sha,previous:current.previous_sha,checked:current.checked,
  pose,before:summarize(original,views),after:summarize(current,current.views)};
fs.writeFileSync(path.join(out,'result.json'),JSON.stringify(result,null,2)+'\n');
console.log('PASS identical prefix, training, storage, views and starting pose',start);
console.table(pose.directions.map(({angle,old,image,step_clear})=>({angle,old,image,step_clear})));
console.log(result.before,result.after);
