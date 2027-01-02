// node day_crown_report.cjs BEFORE_DIR AFTER_DIR [first changed tick] [actor]
// The baseline obstruction case starts at B's 11,844 s observation.
// Read-only audit. Observations and choices are dated at tick start;
// motion, returns and deliveries are dated at completion (sec + 1).
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const assert = require('node:assert/strict');
const {isDeepStrictEqual:equal} = require('node:util');
const [beforeDir,afterDir,onset,actor='npc_b']=process.argv.slice(2);
const read=dir=>JSON.parse(fs.readFileSync(join(dir,'day.json'),'utf8'));
const before=read(beforeDir),after=read(afterDir);
const {standard_crowns_from:start,standard_mesh_sha:standardSHA,...original}=after.conditions;
const {actors,seconds,seed,home,clearing}=before.conditions;
const index=actors.indexOf(actor);
assert(index>=0,'Unknown resident '+actor);
assert.deepEqual(actors,['npc_a','npc_b','npc_c','npc_d']);
assert(Number.isInteger(start) && start>0 && start<seconds);
if(onset!==undefined) assert.equal(start,Number(onset));
assert(standardSHA && standardSHA!==original.mesh_sha);
assert.deepEqual({fixed_night_wait:false,...before.conditions},{fixed_night_wait:false,...original});
assert.deepEqual(before.training,after.training);
for(const run of [before,after]){
  assert.equal(run.trial.length,seconds);
  assert.equal(run.resolved.length,seconds);
  assert.equal(run.views.length,seconds*actors.length);
  assert.deepEqual(run.people.map(p=>p.actor),actors);
  for(const [i,frame] of run.views.entries()){
    assert.equal(frame.actor,actors[i%actors.length]);
    assert.equal(frame.sec,Math.floor(i/actors.length));
  }
}
const prefixRows={};
for(const key of ['trial','resolved','views','goal_steps']){
  const prefix=run=>key==='resolved'?run.resolved.slice(0,start):run[key].filter(r=>r.sec<start);
  const earlier=prefix(before),later=prefix(after);
  assert.equal(earlier.length,later.length,key);
  for(const [i,row] of earlier.entries())
    assert(equal(row,later[i]),key+' differs at row '+i+', sec '+(row.sec??i));
  prefixRows[key]=earlier.length;
}
assert.deepEqual(before.trial[start].positions,after.trial[start].positions);
const fromHome=([x,z])=>Math.hypot(x-home[0],z-home[1]);
const round=n=>Number(n.toFixed(4));
const count=(counts,key)=>{counts[key]=(counts[key]??0)+1;};
const emptySpan=()=>({start:null,seconds:0});
function extend(longest,sec,streak){
  if(streak>longest.seconds){
    longest.start=sec+1-streak;
    longest.seconds=streak;
  }
}
function summarize(run){
  const person=run.people[index];
  const returns=person.trips.filter(t=>t.arrival>start);
  const arrival=returns[0]?.arrival??seconds;
  const house=run.conditions.houses[actor];
  const endPoint=run.resolved.at(-1).paths[index].at(-1);
  const homeRest={endDistanceLW:round(Math.hypot(endPoint[0]-house.x,endPoint[1]-house.z)),
    sleepStart:run.cognition[actor].find(t=>t.sec>=start && t.state==='sleeping')?.sec??null};
  const approach={pathLW:0,purposes:{},firstHearth:null};
  const movement={first:null,choices:0,withStep:0,withWalk:0,firstStep:null,
    firstWalk:null,firstMove:null,lastMove:null,movingSeconds:0,
    longestStill:emptySpan(),longestObservedStill:emptySpan()};
  const position={first:null,last:null,peakH:null,switches:0,dormant:0,missingAdded:0};
  const actions={},purposes={},rules={},entries=[];
  let end=fromHome(run.trial[start].positions[index]),nearest=end,nearestAt=start;
  let still=0,observedStill=0,pathLW=0;
  for(let sec=start;sec<seconds;sec++){
    const frame=run.views[sec*actors.length+index];
    const {options,location,omission,rule,observed}=frame;
    assert.equal(run.trial[sec].sec,sec);
    const action=run.trial[sec].actions[index];
    count(actions,action);
    if(rule) count(rules,rule);
    if(options){
      assert.equal(options.now,sec*1e6);
      const {family,steps,walking,total}=options;
      movement.first??={sec,family,action,steps,walking,total};
      movement.choices++;
      if(steps>0){movement.withStep++;movement.firstStep??=sec;}
      if(walking>0){movement.withWalk++;movement.firstWalk??=sec;}
    }
    const travel=run.resolved[sec].travel[index];
    if(sec<arrival) approach.pathLW+=travel;
    pathLW+=travel;
    if(travel>0){
      movement.firstMove??={sec,action,completed:sec+1};
      movement.lastMove=sec+1;
      movement.movingSeconds++;
    }
    still=travel===0?still+1:0;
    observedStill=observed && travel===0?observedStill+1:0;
    extend(movement.longestStill,sec,still);
    extend(movement.longestObservedStill,sec,observedStill);
    const next=fromHome(run.resolved[sec].paths[index].at(-1));
    if(end>clearing && next<=clearing) entries.push(sec+1);
    if(next<nearest){nearest=next;nearestAt=sec+1;}
    end=next;
    if(location){
      const {id,R,H,effective,event}=location;
      if(frame.hearth && !approach.firstHearth && sec<arrival){
        const [x,z]=run.trial[sec].positions[index];
        const yaw=location.heading*Math.PI/180,c=Math.cos(yaw),s=Math.sin(yaw);
        const error=fromHome([x+location.right*c+location.forward*s,z+location.forward*c-location.right*s]);
        approach.firstHearth={sec,errorLW:round(error)};
      }
      position.last={sec,id,R:round(R),H:round(H),effective:round(effective)};
      position.first??=position.last;
      if(event==='switch') position.switches++;
      if(effective===0) position.dormant++;
      if(position.peakH===null || H>position.peakH) position.peakH=H;
    }
    position.missingAdded+=omission?.added??0;
  }
  approach.pathLW=round(approach.pathLW);
  for(const step of run.goal_steps){
    if(step.actor!==actor || step.sec<start) continue;
    count(purposes,step.purpose_family);
    if(step.sec<arrival) count(approach.purposes,step.purpose_family);
  }
  const deliveries=run.receipts.filter(r=>r.actor===actor && r.t>start).map(r=>{
    assert.equal(r.house,run.conditions.houses[actor].id);
    return {t:r.t,amount:r.amount,harvested:r.refs.filter(ref=>ref!=null).length};
  });
  return {movement,pathLW:round(pathLW),nearestLW:round(nearest),nearestAt,endLW:round(end),
    entries,returns,deliveries,picks:person.pickups.filter(p=>p.t>start).length,
    approach,homeRest,actions,purposes,rules,position,dayWallSeconds:round(run.stats.time)};
}
const initial=before.trial[start].positions[index];
console.log(JSON.stringify({actor,seed,start,seconds,clearing,initial,initialLW:round(fromHome(initial)),
  matchedPrefix:true,prefixRows,before:summarize(before),after:summarize(after)},null,2));
