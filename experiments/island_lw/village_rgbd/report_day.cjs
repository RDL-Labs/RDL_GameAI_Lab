// A single measured GPU day. Event times are elapsed LW seconds at the end
// of each step. State changes use the start of the interval, as in cognition.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {isDeepStrictEqual:equal}=require('node:util');
const {home,source_sha}=require('../peer_passage/outing.json');
const daySeconds=17280,referenceSeconds=600;
const read=(dir,name)=>JSON.parse(fs.readFileSync(path.join(dir,name+'.json'),'utf8'));
const round=x=>+x.toFixed(3);
const minutes=t=>t==null?null:Math.floor(t/60)+':'+String(t%60).padStart(2,'0');
function histogram(labels){
  const counts={};
  for(const key of labels)counts[key]=(counts[key]??0)+1;
  return counts;
}

function load(dir,seconds=daySeconds){
  const {conditions,rows}=read(dir,'timing');
  assert.deepEqual(rows.map(r=>r.name),['gpu']);
  const [timing]=rows;
  assert.equal(timing.enabled,true);
  assert.equal(conditions.repeat,1);
  assert.equal(conditions.seconds,seconds);
  assert.equal(timing.seconds,seconds);
  assert.equal(conditions.source_sha,source_sha);
  assert.deepEqual(conditions.actors,['npc_a','npc_b','npc_c','npc_d']);
  const run=read(dir,'gpu'),views=read(dir,'gpu-views');
  for(const key of ['seconds','seed','mode','geometry_sha','source_sha','layout'])
    assert.deepEqual(run[key],conditions[key],key);
  assert.deepEqual(run.people.map(p=>p.actor),conditions.actors);
  assert.equal(run.trial.length,seconds);
  assert.equal(run.resolved.length,seconds);
  if(seconds===daySeconds){
    assert.equal(conditions.day_us,seconds*1_000_000);
    assert(run.cognition,'Full-day recording lacks cognition transitions');
  }
  assert.equal(run.training.lesson.status,'complete');
  assert.equal(views.length,timing.frames);
  assert.equal(timing.panels,2*views.length);
  let frames=0,pixels=0,dispatches=0;
  const widths=conditions.actors.map(()=>conditions.widths[0]);
  for(const [sec,step] of run.trial.entries()){
    assert.equal(step.sec,sec);
    assert.equal(step.actions.length,conditions.actors.length);
    assert.equal(step.active.length,conditions.actors.length);
    if(step.active.some(Boolean))dispatches++;
    for(const [i,active] of step.active.entries()){
      if(!active)continue;
      const sample=views[frames++];
      assert.equal(sample.sec,sec);
      assert.equal(sample.a,conditions.actors[i]);
      // Two half-height panels. The current observation controls the NEXT exposure.
      pixels+=widths[i]**2;
      widths[i]=sample.rho==='fine'?conditions.widths.at(-1):conditions.widths[0];
    }
  }
  assert.equal(frames,timing.frames);
  assert.equal(pixels,timing.pixels);
  assert.equal(dispatches,timing.dispatches);
  return {...run,conditions,timing,views};
}

function checkPrefix(run,ref){
  const n=ref.seconds;
  for(const key of ['source_sha','geometry_sha','mesh_sha','seed','mode','camera','widths'])
    assert.deepEqual(run.conditions[key],ref.conditions[key],key);
  for(const key of ['trial','resolved'])assert(equal(run[key].slice(0,n),ref[key]),key+' prefix');
  for(const key of ['views','storage'])assert(equal(run[key].filter(r=>r.sec<n),ref[key]),key+' prefix');
  assert(equal(run.training,ref.training),'training');
  for(const [i,p] of run.people.entries()){
    for(const key of ['pickups','deposits'])
      assert(equal(p[key].filter(r=>r.t<=n),ref.people[i][key]),p.actor+' '+key+' prefix');
  }
  return {seconds:n,matched:['trial','resolved','views','storage','training','pickups','deposits']};
}

function cognitionSummary(run,i,views){
  if(!run.cognition)return null;
  const history=run.cognition[run.people[i].actor];
  assert.equal(history[0].sec,0);
  const seconds={seeing:0,collapsed:0,sleeping:0,house_pause:0,pause:0,focused:0,unknown:0};
  for(const [j,{sec,state}] of history.entries()){
    const end=history[j+1]?.sec??run.seconds;
    assert(Number.isInteger(sec) && end>sec && end<=run.seconds);
    assert(Object.hasOwn(seconds,state));
    seconds[state]+=end-sec;
    for(let t=sec;t<end;t++)assert.equal(run.trial[t].active[i],state==='seeing');
  }
  assert.equal(seconds.seeing,views);
  return {seconds,finalState:history.at(-1).state,sinceSec:history.at(-1).sec};
}

function actorSummary(run,p,i){
  const samples=run.views.filter(s=>s.a===p.actor);
  const events=run.storage.filter(s=>s.actor===p.actor);
  const success=(action,status)=>events.filter(s=>s.action===action && s.status===status).map(s=>s.sec+1);
  assert.deepEqual(success('pickup','picked_up'),p.pickups.map(s=>s.t));
  const byId=new Map(p.pickups.map(s=>[s.op,s]));
  assert.equal(byId.size,p.pickups.length);
  const refs=p.deposits.flatMap(d=>d.refs);
  assert.equal(new Set(refs).size,refs.length);
  assert.equal(refs.length,p.unloaded);
  const deposits=success('deposit','performed');
  for(const d of p.deposits){
    assert(deposits.includes(d.t));
    assert(d.refs.every(id=>byId.get(id)?.t<d.t));
  }
  const eatenAt=success('eat','ate'),retrievedAt=success('retrieve','performed');
  const returned=p.trips.filter(t=>t.arrival!==null);
  assert(p.trips.every(t=>t.depart>0 && t.depart<=run.seconds &&
    (t.arrival===null || (t.depart<t.arrival && t.arrival<=run.seconds))));
  let moved=0,lastMoveSec=null,travel=0;
  for(const [sec,step] of run.resolved.entries()){
    travel+=step.travel[i];
    if(step.travel[i]>1e-8){moved++;lastMoveSec=sec+1;}
  }
  const position=run.resolved.at(-1).paths[i].at(-1);
  const stationaryFrom=lastMoveSec??0;
  const tail=samples.filter(s=>s.sec>=stationaryFrom);
  // Resolution changes take effect on the next active exposure. A sleep
  // boundary need not coincide with a change in resolution.
  let width=run.conditions.widths[0],tailPixels=0;
  for(const s of samples){
    if(s.sec>=stationaryFrom)tailPixels+=width**2;
    width=s.rho==='fine'?run.conditions.widths.at(-1):run.conditions.widths[0];
  }
  const endOfDay={stationaryFrom,seconds:run.seconds-stationaryFrom,
    actions:histogram(run.trial.slice(stationaryFrom).map(s=>s.actions[i])),
    views:tail.length,pixels:tailPixels,foodViews:tail.filter(s=>s.food>0).length,
    blockedDirections:histogram(tail.map(s=>s.blocked)),rho:histogram(tail.map(s=>s.rho))};
  const lastActiveSec=samples.length?samples.at(-1).sec+1:null;
  const inventory=events.at(-1);
  return {actor:p.actor,views:samples.length,foodViews:samples.filter(s=>s.food>0).length,
    cognition:cognitionSummary(run,i,samples.length),endOfDay,
    depositStatus:histogram(events.filter(s=>s.action==='deposit').map(s=>s.status)),
    moved,travelLW:round(travel),lastMoveSec,lastMoveMMSS:minutes(lastMoveSec),
    lastActiveSec,lastActiveMMSS:minutes(lastActiveSec),finalPositionLW:position.map(round),
    finalHearthDistanceLW:round(Math.hypot(position[0]-home[0],position[1]-home[1])),
    maxHearthDistanceLW:round(p.maximum_lw),actions:histogram(run.trial.map(s=>s.actions[i])),
    trips:p.trips.length,arrived:returned.length,loaded:returned.filter(t=>t.load>0).length,
    tripLog:p.trips,harvested:p.pickups.length,byKind:histogram(p.pickups.map(s=>s.kind)),
    pickups:p.pickups.map(({t,kind,op})=>({t,kind,op})),unloaded:p.unloaded,deposits:p.deposits,
    eaten:eatenAt.length,eatenAt,retrieved:retrievedAt.length,retrievedAt,
    lastInventoryRecord:inventory?{t:inventory.sec+1,held:inventory.held,stored:inventory.stored}:null};
}

function summarize(dir,reference,seconds=daySeconds){
  const run=load(dir,seconds);
  const prefix=reference?checkPrefix(run,load(reference,referenceSeconds)):null;
  return summarizeRun(run,prefix);
}

function summarizeRun(run,prefix=null){
  const actors=run.people.map((p,i)=>actorSummary(run,p,i));
  const totals={};
  for(const key of ['views','foodViews','moved','trips','arrived','loaded','harvested','unloaded','eaten','retrieved'])
    totals[key]=actors.reduce((n,a)=>n+a[key],0);
  totals.byKind=histogram(run.people.flatMap(p=>p.pickups.map(s=>s.kind)));
  assert.equal(totals.harvested,run.timing.picks);
  assert.equal(totals.unloaded,run.timing.unloaded);
  assert.equal(totals.views,run.timing.frames);
  return {conditions:run.conditions,timing:run.timing,hearthLW:home,prefix,totals,actors};
}

if(require.main===module){
  const [dir,reference,...extra]=process.argv.slice(2);
  assert(dir && !extra.length,'Usage: node report_day.cjs RUN [REFERENCE]');
  const report=summarize(dir,reference);
  fs.writeFileSync(path.join(dir,'day_summary.json'),JSON.stringify(report,null,2)+'\n');
  console.log({timing:report.timing,prefix:report.prefix,totals:report.totals});
  console.table(report.actors.map(a=>({actor:a.actor,views:a.views,moved:a.moved,
    lastActive:a.lastActiveMMSS,lastMove:a.lastMoveMMSS,hearthLW:a.finalHearthDistanceLW,
    harvested:a.harvested,eaten:a.eaten,trips:a.trips,arrived:a.arrived,loaded:a.loaded,unloaded:a.unloaded})));
  console.table(report.actors.map(a=>({actor:a.actor,...a.actions})));
  if(report.actors[0].cognition)console.table(report.actors.map(({actor,cognition:c})=>
    ({actor,...c.seconds,finalState:c.finalState,sinceSec:c.sinceSec})));
}
module.exports=summarize;
module.exports.load=load;
module.exports.summarizeRun=summarizeRun;
