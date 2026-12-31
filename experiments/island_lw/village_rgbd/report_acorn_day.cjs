// The old day used a different canopy and no acorn lesson. Its results
// provide historical context only. All checks use the new run's own logs.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {load,summarizeRun}=require('./report_day.cjs');
const {home,clearing,deposit}=require('../peer_passage/outing.json');
const acornKind='ドングリ';
const isCount=n=>Number.isSafeInteger(n) && n>=0;

// The recorded load is freshly gathered cargo. A return to the hearth and
// a successful deposit (possibly at A's house) are separate events.
function checkTrips(run,actor,i){
  function distance(t){
    const [x,z]=run.resolved[t-1].paths[i].at(-1);
    return Math.hypot(x-home[0],z-home[1]);
  }
  let previous=0;
  for(const {depart,arrival,load} of actor.tripLog){
    assert(depart>previous && distance(depart)>clearing);
    assert(['walk','run','climb'].includes(run.trial[depart-1].actions[i]));
    assert(isCount(load) && (arrival!==null || load===0));
    previous=arrival??run.seconds;
    for(let t=depart+1;t<=previous;t++)assert.equal(distance(t)<=deposit,t===arrival);
    if(arrival!==null){
      const held=run.storage.findLast(e=>e.actor===actor.actor && e.sec<arrival)?.held??0;
      assert(load<=held);
      if(!actor.retrievedAt.some(t=>t<=arrival))assert.equal(load,held);
    }
  }
}

function checkStock(run,actor,i){
  // Empty hands and private stores at the start. Lesson food stays outside
  // the measured village. Retrieval does not create another harvest.
  let held=0,stored=0;
  const events=run.storage.filter(e=>e.actor===actor.actor);
  const actions=['pickup','eat','deposit','retrieve'];
  assert.deepEqual(events.map(e=>e.sec),run.trial.filter(s=>actions.includes(s.actions[i])).map(s=>s.sec));
  for(const e of events){
    assert.equal(e.action,run.trial[e.sec].actions[i]);
    if(e.action==='pickup' && e.status==='picked_up')held++;
    if(e.action==='eat' && e.status==='ate')held--;
    if(e.action==='deposit' && e.status==='performed'){stored+=held;held=0;}
    if(e.action==='retrieve' && e.status==='performed'){stored--;held++;}
    assert(held>=0 && stored>=0);
    assert.deepEqual([e.held,e.stored],[held,stored],actor.actor+' at '+(e.sec+1));
  }
  return {held,stored};
}

// Diagnostics only. These are attempts at ANY food, not necessarily acorns.
function stalledReaches(run,actor){
  let longest=null,current=null,misses=0;
  for(const e of run.storage){
    if(e.actor!==actor || e.action!=='pickup' || e.status!=='not_found')continue;
    misses++;
    if(current && e.sec===current.end && e.position.every((x,i)=>x===current.position[i])){
      current.end++;
      current.count++;
    }else current={start:e.sec+1,end:e.sec+1,count:1,position:e.position};
    if(!longest || current.count>longest.count)longest=current;
  }
  return {misses,longest};
}

function summarizeAcorns(run,history){
  const report=summarizeRun(run);
  const {timing,conditions,actors,totals}=report;
  assert.equal(conditions.acorn_lesson,true);
  const {lesson_seconds,foot_seconds}=run.acorn;
  assert([timing.time,lesson_seconds,foot_seconds].every(Number.isFinite));
  assert(timing.time>0 && lesson_seconds>=0 && foot_seconds>=0 &&
    lesson_seconds+foot_seconds<=timing.time);
  assert.deepEqual(Object.keys(run.acorn.actors).sort(),conditions.actors);
  for(const [i,actor] of actors.entries()){
    checkTrips(run,actor,i);
    actor.inventory=checkStock(run,actor,i);
    actor.failedReaches=stalledReaches(run,actor.actor);
    const counters=run.acorn.actors[actor.actor];
    assert.equal(counters.demonstrations,1);
    assert.equal(counters.practice_picks,1);
    for(const key of ['tree_frames','approach_steps','looks','foot_hits','attempts','successes'])
      assert(isCount(counters[key]),actor.actor+' '+key);
    assert(counters.tree_frames<=actor.views && counters.attempts<=(actor.actions.pickup??0));
    const picks=actor.pickups.filter(p=>p.kind===acornKind);
    assert.equal(counters.successes,picks.length);
    const receipts=new Map(actor.deposits.flatMap(d=>d.refs.map(op=>[op,d.t])));
    const unloaded=picks.filter(p=>receipts.has(p.op)).length;
    const {inspections,...counts}=counters;
    assert.equal(inspections.length,counts.looks);
    assert.equal(inspections.filter(row=>row.nuts>0).length,counts.foot_hits);
    const byTick=new Map(inspections.map(row=>[row.sec,row]));
    assert.equal(byTick.size,counts.looks);
    for(const {sec,range,H,nuts,known} of inspections){
      assert(run.trial[sec].active[i] && Number.isFinite(range) && range>=0 && H>=0);
      assert(isCount(nuts) && (nuts===0 || known));
    }
    actor.acorn={...counts,unloaded,
      consecutive:inspections.filter(row=>byTick.has(row.sec-1)).length,
      obscured:inspections.filter(row=>!row.known).length,
      events:picks.map(p=>({pickedAt:p.t,unloadedAt:receipts.get(p.op)??null,op:p.op,
        footNutsSameTick:byTick.get(p.t-1)?.nuts??null}))};
  }
  totals.acornPicks=totals.byKind[acornKind]??0;
  totals.acornUnloaded=actors.reduce((n,a)=>n+a.acorn.unloaded,0);
  totals.footPanels=actors.reduce((n,a)=>n+a.acorn.looks,0);
  totals.footPixels=totals.footPanels*conditions.widths.at(-1)**2/2;
  totals.footHits=actors.reduce((n,a)=>n+a.acorn.foot_hits,0);
  totals.acornAttempts=actors.reduce((n,a)=>n+a.acorn.attempts,0);
  for(const key of ['geometry_sha','source_sha','seed','mode','actors','seconds'])
    assert.deepEqual(conditions[key],history.conditions[key],key);
  const historical={mesh_sha:history.conditions.mesh_sha,totals:history.totals,
    seconds:history.timing.seconds,wallSeconds:history.timing.time,
    currentMinusHistoricalSeconds:timing.time-history.timing.time};
  return {...report,acorn:{lesson_seconds,foot_seconds},historical};
}

if(require.main===module){
  const [dir,historicalDir,...extra]=process.argv.slice(2);
  assert(dir && !extra.length,'Usage: node report_acorn_day.cjs RUN [HISTORICAL_DAY]');
  const history=JSON.parse(fs.readFileSync(path.join(historicalDir??__dirname,'day_summary.json'),'utf8'));
  const report=summarizeAcorns(load(dir),history);
  fs.writeFileSync(path.join(dir,'day_summary.json'),JSON.stringify(report,null,2)+'\n');
  console.log({timing:report.timing,acorn:report.acorn,totals:report.totals,historical:report.historical});
  console.table(report.actors.map(a=>({actor:a.actor,harvested:a.harvested,acorns:a.acorn.successes,
    trips:a.trips,arrived:a.arrived,loaded:a.loaded,unloaded:a.unloaded,acornUnloaded:a.acorn.unloaded,
    eaten:a.eaten,...a.inventory,firstAcorn:a.acorn.events[0]?.pickedAt??null,
    firstLoaded:a.tripLog.find(t=>t.load>0)?.arrival??null})));
}
module.exports=summarizeAcorns;
