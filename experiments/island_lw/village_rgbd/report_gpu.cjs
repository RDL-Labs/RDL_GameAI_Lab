// Compare recorded observations and outcomes, without requiring CPU/GPU parity.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {isDeepStrictEqual:equal}=require('node:util');
const [dir,option,...extra]=process.argv.slice(2);
assert(dir && (!option || option==='--check') && !extra.length,'Usage: node report_gpu.cjs RUN [--check]');
const read=name=>JSON.parse(fs.readFileSync(path.join(dir,name+'.json'),'utf8'));
const {conditions,rows,verification}=read('timing');
const keys=['trial','people','resolved','storage','training','views','events','readings'];
assert.equal(conditions.repeat,2);
assert.deepEqual(rows.map(r=>r.name),['cpu','gpu','gpu-2','cpu-2']);
assert(verification?.matched_trial && verification.matched_color && verification.matched_depth,
  'The additional GPU/CPU pixel comparison has not finished successfully');
assert.equal(verification.checked_pixels,rows[1].pixels);
assert.equal(verification.panels,rows[1].panels);
assert.equal(verification.dispatches,rows[1].dispatches);

function load(row){
  const raw=read(row.name);
  raw.views=read(row.name+'-views');
  for(const key of keys)assert(raw[key]!=null,row.name+' '+key);
  for(const key of ['seconds','seed','geometry_sha','source_sha','layout'])
    assert.deepEqual(raw[key],conditions[key],row.name+' '+key);
  assert.deepEqual(raw.people.map(p=>p.actor),conditions.actors);
  assert.equal(raw.trial.length,raw.seconds);
  assert.equal(raw.resolved.length,raw.seconds);
  assert.equal(row.enabled,true);
  assert.equal(row.seconds,raw.seconds);
  assert.equal(row.frames,raw.views.length);
  assert.equal(row.frames,raw.trial.reduce((n,s)=>n+s.active.filter(Boolean).length,0));
  assert.equal(row.panels,2*row.frames);
  assert(row.pixels>0);
  if(row.name.startsWith('gpu'))assert.equal(row.dispatches,raw.trial.filter(s=>s.active.some(Boolean)).length);
  else assert.equal(row.dispatches??0,0);
  assert.equal(row.picks,raw.people.reduce((n,p)=>n+p.pickups.length,0));
  assert.equal(row.unloaded,raw.people.reduce((n,p)=>n+p.unloaded,0));
  return raw;
}

function summarize({people,resolved,storage,views}){
  return people.map((p,i)=>{
    const samples=views.filter(s=>s.a===p.actor);
    const events=storage.filter(s=>s.actor===p.actor);
    const receipts=p.deposits.flatMap(d=>d.refs);
    assert.equal(receipts.length,p.unloaded);
    assert.equal(new Set(receipts).size,p.unloaded);
    assert(receipts.every(id=>p.pickups.some(pick=>pick.op===id)));
    const harvested=p.pickups.length,held=events.at(-1)?.held??0;
    const eaten=events.filter(s=>s.action==='eat' && s.status==='ate').length;
    assert.equal(events.filter(s=>s.status==='picked_up').length,harvested);
    assert.equal(eaten+held+p.unloaded,harvested);
    const moved=resolved.filter(step=>{
      const points=step.paths[i], [x0,z0]=points[0];
      return points.some(([x,z])=>Math.hypot(x-x0,z-z0)>1e-8);
    }).length;
    const returned=p.trips.filter(t=>t.arrival!==null);
    return {actor:p.actor,moved,views:samples.length,foodViews:samples.filter(s=>s.food>0).length,
      harvested,eaten,held,unloaded:p.unloaded,trips:p.trips.length,arrived:returned.length,
      loaded:returned.filter(t=>t.load>0).length};
  });
}

// Follow the first mismatched record to its field. Keep long paths and event lists out of the report.
function firstDifference(key,cpu,gpu){
  let left=cpu[key],right=gpu[key];
  if(equal(left,right))return null;
  const fields=[];
  while(left && right && typeof left==='object' && typeof right==='object'){
    const field=[...Object.keys(left),...Object.keys(right)].find(k=>!equal(left[k],right[k]));
    if(field===undefined)break;
    fields.push(field);
    left=left[field];
    right=right[field];
  }
  const [index,column,slot]=fields;
  const record=cpu[key][index]??gpu[key][index];
  let actor=record?.actor??record?.a,sec=record?.sec;
  if(key==='resolved')sec=cpu.trial[index].sec;
  if(key==='training')actor=cpu.training.memory?.owner;
  if(key==='people'){
    const event=record[column]?.[slot]??gpu.people[index][column]?.[slot];
    sec=event?.t??event?.depart;
  }
  if(['positions','actions','active','paths','velocities','travel'].includes(column))
    actor=conditions.actors[slot];
  if(column==='sight')
    actor=conditions.actors.flatMap((a,i)=>conditions.actors.slice(i+1).map(b=>[a,b]))[slot];
  const brief=x=>x===undefined?'(missing)':x && typeof x==='object'?'(record)':x;
  return {field:fields.join('.'),sec,actor,cpu:brief(left),gpu:brief(right)};
}

const runs={},actors={},repeatIdentical={},cpuGpuIdentical={},firstDifferences={};
for(const mode of ['cpu','gpu']){
  const [first,second]=rows.filter(r=>r.name.startsWith(mode));
  const raw=runs[mode]=load(first),repeat=load(second);
  for(const key of keys)assert(equal(raw[key],repeat[key]),mode+' repeat differs in '+key);
  for(const field of ['panels','pixels','dispatches','focus'])
    assert.equal(first[field],second[field],mode+' repeat differs in '+field);
  repeatIdentical[mode]=true;
  actors[mode]=summarize(raw);
}
for(const key of keys){
  const diff=firstDifference(key,runs.cpu,runs.gpu);
  cpuGpuIdentical[key]=diff===null;
  if(diff)firstDifferences[key]=diff;
}

// Raw wall times already include compilation and GC. Output writing is separate.
function ratios(cpu,gpu){
  const divide=(x,y)=>y>0?x/y:null;
  return {time:divide(cpu.time,gpu.time),render:divide(cpu.render,gpu.render),read:divide(cpu.read,gpu.read),
    renderPerPixel:divide(cpu.render/cpu.pixels,gpu.render/gpu.pixels)};
}
const cpuOverGpu={first:ratios(rows[0],rows[1]),second:ratios(rows[3],rows[2]),
  compileFree:rows[2].compile===0 && rows[3].compile===0?'second':null};
const summary={conditions,rows,verification,repeatIdentical,cpuGpuIdentical,firstDifferences,cpuOverGpu,actors};
const json=JSON.stringify(summary,null,2)+'\n';
const filename='gpu_comparison.json';
if(option==='--check')
  assert.equal(fs.readFileSync(path.join(__dirname,filename),'utf8').replaceAll('\r\n','\n'),json);
else fs.writeFileSync(path.join(dir,filename),json);
console.table(rows);
console.log({repeatIdentical,cpuGpuIdentical,firstDifferences,cpuOverGpu});
for(const mode of ['cpu','gpu'])console.table(actors[mode].map(r=>({mode,...r})));
