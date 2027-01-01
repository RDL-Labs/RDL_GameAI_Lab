// Compare closed-loop 600 s trials. After paths diverge, observed counts mix
// rendering effects with different poses. Pixel checks use separate fixed views.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {isDeepStrictEqual:equal}=require('node:util');
const {summarizeRun}=require('./report_day.cjs');
const [dir,...extra]=process.argv.slice(2);
assert(dir && !extra.length,'Usage: node godot_report.cjs RUN');
const read=name=>JSON.parse(fs.readFileSync(path.join(dir,name+'.json'),'utf8'));
const {conditions,rows}=read('timing');
const {seconds,actors,widths}=conditions;
assert.equal(seconds,600);
assert.deepEqual(actors,['npc_a','npc_b','npc_c','npc_d']);
assert([1,2].includes(conditions.repeat));
assert.deepEqual(rows.map(r=>r.name),['gpu','godot','godot-2','gpu-2'].slice(0,2*conditions.repeat));

function load(timing){
  const run=read(timing.name),views=read(timing.name+'-views');
  for(const key of ['seconds','seed','mode','geometry_sha','source_sha','layout']){
    assert.notEqual(conditions[key],undefined,key);
    assert.deepEqual(run[key],conditions[key],key);
  }
  assert.deepEqual(run.people.map(p=>p.actor),actors);
  assert.equal(run.trial.length,seconds);
  assert.equal(run.resolved.length,seconds);
  assert.equal(timing.seconds,seconds);
  assert.equal(timing.panels,2*views.length);
  assert(timing.enabled && timing.time>0 && timing.render>0 && timing.read>0);
  const visual=actors.map(()=>Array(seconds).fill(null));
  const width=actors.map(()=>widths[0]);
  let frames=0,pixels=0;
  for(const [sec,step] of run.trial.entries()){
    assert.equal(step.sec,sec);
    assert.equal(step.actions.length,actors.length);
    assert.equal(step.active.length,actors.length);
    for(const [i,actor] of actors.entries()){
      assert.deepEqual(run.resolved[sec].paths[i][0],step.positions[i]);
      if(!step.active[i])continue;
      const sample=views[frames++];
      assert.equal(sample.a,actor);
      assert.equal(sample.sec,sec);
      visual[i][sec]=sample;
      pixels+=width[i]**2; // This reading selects the next pair of panels.
      width[i]=sample.rho==='fine'?widths.at(-1):widths[0];
    }
  }
  assert.equal(frames,views.length);
  assert.equal(pixels,timing.pixels);
  const summary=summarizeRun({...run,conditions,timing,views});
  const people=summary.actors.map((p,i)=>{
    const extra={peerViews:visual[i].filter(v=>v?.peers>0).length,
      hearthViews:visual[i].filter(v=>v?.flame).length};
    for(const key of Object.keys(extra))summary.totals[key]=(summary.totals[key]??0)+extra[key];
    return {actor:p.actor,views:p.views,foodViews:p.foodViews,...extra,
      actions:p.actions,moved:p.moved,travelLW:p.travelLW,finalPositionLW:p.finalPositionLW,
      harvested:p.harvested,pickups:p.pickups.map(v=>[v.t,v.kind]),trips:p.trips,
      arrived:p.arrived,loaded:p.loaded,unloaded:p.unloaded,eaten:p.eaten,
      held:p.lastInventoryRecord?.held??0,retrieved:p.retrieved};
  });
  return {run,views,visual,summary:{totals:summary.totals,people}};
}

// Trial actions and observations use the start of each [sec,sec+1) interval.
// Include the resolved paths, since a walk can fail to move the actor.
function compare(left,right){
  const matched={};
  for(const key of ['training','trial','resolved','people','storage','events','readings','approaches']){
    if(key in left.run || key in right.run)matched[key]=equal(left.run[key],right.run[key]);
  }
  matched.views=equal(left.views,right.views);
  const changes={};
  for(const [key,get] of Object.entries({
    views:(r,t,i)=>r.visual[i][t],actions:(r,t,i)=>r.run.trial[t].actions[i],
    paths:(r,t,i)=>r.run.resolved[t].paths[i]
  })){
    let first=null;
    const different=Object.fromEntries(actors.map(a=>[a,0]));
    for(let sec=0;sec<seconds;sec++)for(const [i,actor] of actors.entries()){
      const before=get(left,sec,i),after=get(right,sec,i);
      if(equal(before,after))continue;
      different[actor]++;
      first??={sec,actor,before,after};
    }
    changes[key]={differentActorSeconds:different,first};
  }
  return {matched,changes};
}

const runs=Object.fromEntries(rows.map(r=>[r.name,load(r)]));
const comparisons={};
for(const [label,run] of Object.entries(runs)){
  assert.deepEqual(run.run.trial[0].positions,runs.gpu.run.trial[0].positions);
  if(label==='gpu')continue;
  const baseline=label==='godot'?'gpu':label.split('-')[0];
  comparisons[label]={baseline,...compare(runs[baseline],run)};
}
const outcomes=Object.fromEntries(Object.entries(runs).map(([label,r])=>[label,r.summary]));
const pairs=['','-2'].slice(0,conditions.repeat).map(suffix=>{
  const timing=mode=>rows.find(r=>r.name===mode+suffix);
  const a=timing('gpu'),b=timing('godot');
  return {baseline:a.name,test:b.name,timeRatio:b.time/a.time,renderRatio:b.render/a.render,
    renderPerPixelRatio:(b.render/b.pixels)/(a.render/a.pixels)};
});
const matchedPath=path.join(dir,'matched.json');
const samePoses=fs.existsSync(matchedPath)?read('matched'):null;
if(samePoses){
  assert.equal(samePoses.pixels,rows[0].pixels);
  assert.equal(samePoses.pairs,rows[0].frames);
}
const summary={conditions,rows,pairs,outcomes,comparisons,samePoses};
fs.writeFileSync(path.join(dir,'summary.json'),JSON.stringify(summary,null,2)+'\n');
console.table(rows.map(r=>({name:r.name,time:r.time,render:r.render,read:r.read,compile:r.compile,
  ...outcomes[r.name].totals})));
console.log(JSON.stringify({pairs,comparisons}));
