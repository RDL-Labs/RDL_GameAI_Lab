// node day_visibility_report.cjs BEFORE_DIR AFTER_DIR [actor]
// Compare the previous day with a replay. Positions are for scoring only.
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const assert = require('node:assert/strict');
const {isDeepStrictEqual} = require('node:util');
const [beforeDir, afterDir, actor='npc_b'] = process.argv.slice(2);
const read = dir => JSON.parse(fs.readFileSync(join(dir,'day.json'),'utf8'));
const before=read(beforeDir), after=read(afterDir);
const {check_landmarks_from:start,...common}=after.conditions;
const {actors,seconds,home,clearing}=common;
const index=actors.indexOf(actor);
assert(index>=0 && Number.isInteger(start) && start>=0 && start<seconds);
assert.deepEqual({fixed_night_wait:false,...common},{fixed_night_wait:false,...before.conditions});
assert.deepEqual(before.training,after.training);
for(const key of ['trial','resolved','views','goal_steps']){
  const prefix=run=>key==='resolved'?run[key].slice(0,start):run[key].filter(f=>f.sec<start);
  const earlier=prefix(before), later=prefix(after);
  assert.equal(earlier.length,later.length,key);
  for(const [i,row] of earlier.entries()) assert.deepEqual(row,later[i],key+' at index '+i);
}
assert.deepEqual(before.trial[start].positions,after.trial[start].positions);
function summarize(run){
  const rows=run.views.filter(f=>f.actor===actor && f.sec>=start);
  assert.equal(rows.length,seconds-start);
  const actions={}, purposes={}, entries=[], charges=[];
  let walked=0, distance=0, checked=0, blocked=0, added=0, evaluated=0;
  let choices=0, openings=0, withStep=0, withWalk=0, matched=0, fixed=0;
  const fromHome=p=>Math.hypot(p[0]-home[0],p[1]-home[1]);
  let end=fromHome(run.trial[start].positions[index]);
  for(const [i,frame] of rows.entries()){
    const {sec,omission,options,location}=frame;
    assert.equal(sec,start+i);
    const action=run.trial[sec].actions[index];
    actions[action]=(actions[action]??0)+1;
    const physical=run.resolved[sec];
    distance+=physical.travel[index];
    if(physical.travel[index]>0) walked++;
    const next=fromHome(physical.paths[index].at(-1));
    if(end>clearing && next<=clearing) entries.push(sec+1);
    end=next;
    if(frame.rule) fixed++;
    if(frame.recall?.matched>0) matched++;
    if(omission){
      evaluated++;
      checked+=omission.checked;
      blocked+=omission.blocked;
      added+=omission.added;
      if(omission.added>0) charges.push({sec,id:location.id,H:location.H,...omission});
    }
    if(options){
      assert.equal(options.now,sec*1e6);
      choices++;
      if(options.clearance.some(d=>d===null||d>1)) openings++;
      if(options.steps) withStep++;
      if(options.walking) withWalk++;
    }
  }
  for(const step of run.goal_steps.filter(step=>step.actor===actor && step.sec>=start)){
    const key=step.purpose_family;
    purposes[key]=(purposes[key]??0)+1;
  }
  return {actions,purposes,walked,distance,entries,end,matched,fixed,
    initial:rows[0].location,final:rows.at(-1).location,
    evidence:evaluated?{evaluated,checked,blocked,added,changes:charges.length,first:charges[0]}:null,
    movement:choices?{choices,openings,withStep,withWalk,first:rows[0].options}:null};
}
console.log(JSON.stringify({actor,start,seconds,matchedPrefix:true,
  identicalTrial:isDeepStrictEqual(before.trial,after.trial),
  identicalPaths:isDeepStrictEqual(before.resolved,after.resolved),
  identicalGoals:isDeepStrictEqual(before.goal_steps,after.goal_steps),
  before:summarize(before),after:summarize(after)},null,2));
