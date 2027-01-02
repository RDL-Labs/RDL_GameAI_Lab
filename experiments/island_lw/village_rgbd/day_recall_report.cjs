// node day_recall_report.cjs DIR. World positions are for post-run scoring only.
// Observations use the start of a tick. Physical events are dated at its end
// and counted in the interval that produced them, including the final tick.
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const assert = require('node:assert/strict');
const directory = process.argv[2];
const run = JSON.parse(fs.readFileSync(join(directory,'day.json'),'utf8'));
const {conditions,stats,trial,resolved,receipts,views} = run;
const {actors,seed,seconds,home,clearing,recall} = conditions;
const {days=1,day_seconds:daySeconds=seconds} = conditions;
const dusk = conditions.dusk_us / 1_000_000;
assert(Number.isInteger(days) && days>0 && Number.isInteger(daySeconds));
assert.equal(days*daySeconds,seconds);
assert(Number.isInteger(dusk) && dusk>0 && dusk<daySeconds);
assert.equal(stats.seconds,seconds);
assert.equal(trial.length,seconds);
assert.equal(resolved.length,seconds);
assert.equal(views.length,actors.length*seconds);
assert.deepEqual(run.people.map(p=>p.actor),actors);
const distance = (a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1]);
const round = n=>Number(n.toFixed(3));
const count = (table,key)=>{table[key]=(table[key]??0)+1;};
const totals = periods();
// Only multi-day runs carry an extra breakdown. Keep single-day reports
// byte-compatible and compute all medians from samples, not daily averages.
const daily = days>1 ? Array.from({length:days},(_,i)=>({
  date:(conditions.day??1)+i,totals:periods(),people:[]
})) : [];

function bucket(){
  return {ticks:0,observed:0,hearth:0,checked:0,ranked:0,reordered:0,selected:0,
    known:0,unknown:0,inactive:0,over5:0,inactiveOver5:0,sceneSwitches:0,directSwitches:0,
    errors:[],rules:{},states:{},actions:{},pathLW:0,foodTrips:0,foodReturns:0,loadedReturns:0,
    exits:0,reentries:0,picks:0,kinds:{},meals:0,deposits:0,unloaded:0,harvestedUnloaded:0,
    noPositionEvidence:0};
}
function periods(){return {all:bucket(),day:bucket(),night:bucket()};}
function finish(period){
  for(const summary of Object.values(period)){
    const {errors,known,observed,unknown,inactive}=summary;
    assert.equal(known+unknown+inactive,observed);
    summary.pathLW=round(summary.pathLW);
    errors.sort((a,b)=>a-b);
    summary.meanLW=known?round(errors.reduce((sum,d)=>sum+d,0)/known):null;
    summary.medianLW=known?round((errors[Math.floor((known-1)/2)]+errors[Math.floor(known/2)])/2):null;
    summary.maxLW=known?round(errors.at(-1)):null;
    delete summary.errors;
  }
  return period;
}
function finishDay(period,residents){
  assert.equal(period.all.ticks,residents*daySeconds);
  assert.equal(period.day.ticks,residents*dusk);
  assert.equal(period.night.ticks,residents*(daySeconds-dusk));
  for(const row of Object.values(period)){
    row.sleepSeconds=row.states.sleeping??0;
    row.walkSeconds=row.actions.walk??0;
    row.collapsedSeconds=row.states.collapsed??0;
  }
  return finish(period);
}
function observe(summary,frame,error,changed){
  if(frame.rule) count(summary.rules,frame.rule);
  if(!frame.observed) return;
  summary.observed++;
  if(frame.hearth) summary.hearth++;
  const {location,recall:audit}=frame;
  if(audit?.checked) summary.checked++;
  if(audit?.ranked>0) summary.ranked++;
  if(audit?.reordered) summary.reordered++;
  if(audit?.selected) summary.selected++;
  if(!location){summary.unknown++; return;}
  if(location.event==='unknown') summary.noPositionEvidence++;
  if(location.event==='switch') summary.sceneSwitches++;
  if(location.event==='hearth' && changed) summary.directSwitches++;
  // Same reporting bin as night_position_report.cjs. No dormant pose
  // contributes to the mean, median or count of successful observations.
  if(location.effective===0){
    summary.inactive++;
    if(error>5) summary.inactiveOver5++;
  }else{
    summary.known++;
    summary.errors.push(error);
    if(error>5) summary.over5++;
  }
}

function resident(person,i){
  const {actor,pickups}=person;
  const house=conditions.houses[actor];
  assert.equal(house.storage_owner,actor);
  const samples=views.filter(v=>v.actor===actor);
  assert.equal(samples.length,seconds);
  const history=run.cognition[actor];
  assert.equal(history[0].sec,0);
  const summary=periods();
  const residentDays=daily.map(()=>periods());
  const endStates=[];
  // All inputs use elapsed seconds. Only the phase wraps at midnight.
  // Reuse the eight destinations across ticks and physical event receipts.
  const byDate=Array.from({length:days},(_,i)=>{
    const periodsForTick=[summary,totals];
    if(days>1) periodsForTick.push(residentDays[i],daily[i].totals);
    const rows=part=>periodsForTick.flatMap(period=>[period.all,period[part]]);
    return {day:rows('day'),night:rows('night')};
  });
  const counters=sec=>{
    assert(Number.isInteger(sec) && sec>=0 && sec<seconds);
    const date=byDate[Math.floor(sec/daySeconds)];
    return sec%daySeconds<dusk?date.day:date.night;
  };
  const startLW=distance(trial[0].positions[i],home);
  let endLW=startLW,farLW=startLW,priorId=null,stateIndex=0,lastMove=0;
  const exits=[],entries=[],reentries=[];
  for(const [sec,frame] of samples.entries()){
    assert.equal(frame.sec,sec);
    assert.equal(trial[sec].sec,sec);
    const point=trial[sec].positions[i];
    if(resolved[sec].travel[i]>0) lastMove=sec+1;
    const next=distance(resolved[sec].paths[i].at(-1),home);
    const exit=endLW<=clearing && next>clearing;
    const entry=endLW>clearing && next<=clearing;
    // A resident already outside at the start can enter without re-entering.
    const reentry=entry && exits.length>reentries.length;
    if(exit) exits.push(sec+1);
    if(entry) entries.push(sec+1);
    if(reentry) reentries.push(sec+1);
    endLW=next;
    farLW=Math.max(farLW,endLW);
    const loc=frame.location;
    let error=null;
    if(loc){
      assert(frame.observed);
      assert.equal(loc.effective,Math.max(0,loc.R-loc.H));
      const yaw=loc.heading*Math.PI/180,cos=Math.cos(yaw),sin=Math.sin(yaw);
      error=distance([point[0]+loc.right*cos+loc.forward*sin,
        point[1]+loc.forward*cos-loc.right*sin],home);
      assert(Number.isFinite(error));
    }
    while(history[stateIndex+1]?.sec<=sec) stateIndex++;
    // Carry the current state into tomorrow until a recorded transition.
    if((sec+1)%daySeconds===0) endStates.push(history[stateIndex].state);
    for(const row of counters(sec)){
      row.ticks++;
      row.pathLW+=resolved[sec].travel[i];
      if(exit) row.exits++;
      if(reentry) row.reentries++;
      count(row.states,history[stateIndex].state);
      count(row.actions,trial[sec].actions[i]);
      observe(row,frame,error,priorId!=null && priorId!==loc?.id);
    }
    if(loc) priorId=loc.id;
  }
  // Crossing the clearing boundary (including on the way to a house)
  // is independent of completing a foraging trip or unloading the cargo.
  // Each event belongs to its own tick, even for overnight trips.
  for(const {depart,arrival,load} of person.trips){
    for(const row of counters(depart-1)) row.foodTrips++;
    if(arrival!=null) for(const row of counters(arrival-1)){
      row.foodReturns++;
      if(load>0) row.loadedReturns++;
    }
  }
  for(const {t,kind} of pickups){
    assert(t>0 && t<=seconds);
    for(const row of counters(t-1)){row.picks++; count(row.kinds,kind);}
  }
  // All meals, including the initial fruit. Never count an intake as a harvest.
  const meals=run.storage.filter(e=>e.actor===actor && e.action==='eat' && e.status==='ate');
  for(const meal of meals) for(const row of counters(meal.sec)) row.meals++;
  const deliveries=receipts.filter(d=>d.actor===actor);
  const collected=new Set(pickups.map(p=>p.op));
  assert.equal(collected.size,pickups.length);
  for(const receipt of deliveries){
    const {t,amount,refs}=receipt;
    assert.equal(receipt.house,house.id);
    assert.equal(receipt.stored_after-receipt.stored_before,amount);
    assert.deepEqual(receipt.position,resolved[t-1].paths[i].at(-1));
    const operations=refs.filter(ref=>ref!=null);
    for(const ref of operations) assert(collected.delete(ref),'Unknown or duplicated harvest');
    const harvested=operations.length;
    for(const row of counters(t-1)){
      row.deposits++;
      row.unloaded+=amount;
      row.harvestedUnloaded+=harvested;
    }
  }
  assert.equal(summary.all.unloaded,person.unloaded);
  assert.equal(summary.all.harvestedUnloaded,person.harvested_unloaded);
  residentDays.forEach((period,d)=>{
    const finalPosition=resolved[(d+1)*daySeconds-1].paths[i].at(-1);
    daily[d].people.push({actor,finalPosition,endLW:round(distance(finalPosition,home)),
      endHouseLW:round(distance(finalPosition,[house.x,house.z])),endState:endStates[d],
      collapsed:(period.all.states.collapsed??0)>0,...finishDay(period,1)});
  });
  return {actor,startLW:round(startLW),farLW:round(farLW),endLW:round(endLW),lastMove,
    meals:meals.map(e=>[e.sec+1,round(distance(e.position,home))]),
    exits,entries,reentries,firstPick:pickups[0]?.t??null,pickups:pickups.map(p=>[p.t,p.kind]),
    trips:person.trips,deliveries:deliveries.map(r=>[r.t,r.amount]),...finish(summary)};
}

const people=run.people.map(resident);
assert.equal(totals.all.observed,stats.frames);
assert.equal(totals.all.picks,stats.picks);
assert.equal(totals.all.unloaded,stats.unloaded);
const report={seed,seconds,dusk,recall,clearing,stats,totals:finish(totals),people};
if(days>1){
  for(const date of daily){
    finishDay(date.totals,actors.length);
    date.collapsed=date.people.filter(p=>p.collapsed).map(p=>p.actor);
  }
  Object.assign(report,{days,daySeconds,daily});
}
fs.writeFileSync(join(directory,'day-summary.json'),JSON.stringify(report,null,2)+'\n');
console.table(people.map(({actor,firstPick,all,night})=>({actor,firstPick,picks:all.picks,
  exits:all.exits,reentries:all.reentries,unloaded:all.unloaded,known:all.known,
  over5:all.over5,inactive:all.inactive,switches:all.sceneSwitches,nightViews:night.observed})));
console.log({seconds,dusk,picks:stats.picks,unloaded:stats.unloaded,elapsed:stats.time,
  gc:stats.gc,render:stats.render,rules:totals.all.rules});
