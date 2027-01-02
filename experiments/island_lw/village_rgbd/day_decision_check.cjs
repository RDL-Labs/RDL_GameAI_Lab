// Compare recorded outcomes before interpreting a passive decision trace.
// Range is [from, until) in elapsed seconds, the same clock as day.json.
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const {createInterface} = require('node:readline');
const assert = require('node:assert/strict');
const {isDeepStrictEqual} = require('node:util');

function load(dir) {
  return JSON.parse(fs.readFileSync(join(dir,'day.json'),'utf8'));
}
function compare(before, after) {
  // Runs archived before the full-day switch allowed night activity.
  assert.deepEqual({fixed_night_wait:false,...before.conditions},{fixed_night_wait:false,...after.conditions});
  for (const key of ['trial','resolved','people','storage','receipts',
      'cognition','views','goal_steps','goal_counts','approaches','visits']) {
    assert(isDeepStrictEqual(before[key],after[key]),'Different replay field: '+key);
  }
}

function checkWeights(options, method) {
  let sum=0;
  for (const o of options) {
    assert(Number.isFinite(o.probability) && o.probability>=0 && o.probability<=1);
    assert(Math.abs(o.penalty-(o.forecast_H??o.H)/o.threshold)<1e-10);
    assert(Math.abs(o.score-(o.priority+o.learned-o.penalty+o.prior))<1e-10);
    sum+=o.probability;
  }
  assert(Math.abs(sum-1)<1e-10);
  const chosen=options.find(o=>o.method===method);
  assert(chosen,'Missing selected method: '+method);
  return chosen.probability;
}

async function audit(base,dir,actor,start,end) {
  const run=load(dir);
  compare(load(base),run);
  const {seconds,actors,home}=run.conditions;
  const index=actors.indexOf(actor);
  const from=Number(start??0), until=Number(end??seconds);
  assert(index>=0 && Number.isInteger(from) && Number.isInteger(until) &&
         0<=from && from<until && until<=seconds);
  // A focused task can execute an earlier plan for many ticks without
  // consulting the decision loop again. Only skip confirmed continuations.
  const history=run.cognition[actor];
  let state=0,continued=0;
  const plans=run.goal_steps.filter(step=>{
    if(step.actor!==actor) return false;
    while(history[state+1]?.sec<=step.sec) state++;
    const view=run.views[step.sec*actors.length+index];
    if(history[state].state==='focused'){
      assert(!view.observed && !view.options);
      assert.equal(step.action,run.trial[step.sec].actions[index]);
      continued++;
      return false;
    }
    assert.equal(history[state].state,'seeing');
    return true;
  });
  const groups={}, capacity=[];
  const distance=([x,z])=>Math.hypot(x-home[0],z-home[1]);
  let count=0,draws=0,samples=0,ranked=0,checked=0,stopped=0;
  const stream=fs.createReadStream(join(dir,'decisions-'+actor+'.jsonl'));
  for await (const line of createInterface({input:stream,crlfDelay:Infinity})) {
    const row=JSON.parse(line), t=row.sec, plan=plans[count++];
    const view=run.views[t*actors.length+index], sample=run.trial[t];
    assert.equal(plan.sec,t);
    assert.equal(view.actor,actor);
    assert.deepEqual(row.position,sample.positions[index]);
    assert.equal(row.plan.action,plan.action);
    assert.equal(row.plan.method??null,plan.method);
    assert.equal(row.options?.length,view.options?.total);
    if (view.rule==='night_wait') {
      assert.equal(row.phase,'night');
      assert.equal(row.plan.action,'rest');
      assert.equal(row.capacity_review,undefined);
      assert.equal(row.capacity_choices,undefined);
      assert.equal(row.options,undefined);
    }
    if (row.options?.length) {
      const p=checkWeights(row.options,row.chosen);
      if (row.plan.method===row.chosen && row.plan.selection_probability!=null)
        assert.equal(row.plan.selection_probability,p);
    }
    if (row.capacity_choices)
      checkWeights(row.capacity_choices,row.capacity_review.choice);
    if (t<from || t>=until) continue;
    samples++;
    if(view.recall?.checked) checked++;
    if(view.recall?.ranked>0) ranked++;
    if(row.capacity_review) capacity.push({sec:t,...row.capacity_review,options:row.capacity_choices});
    if (!row.options?.length) continue;
    draws++;
    if(!row.options.some(o=>o.action==='walk')) stopped++;
    for(const o of row.options) {
      const key=o.method.split(/[:_]/)[0];
      const g=groups[key]??={candidates:0,probabilitySum:0,chosen:0,executed:0,travel:0,progress:0};
      g.candidates++;
      g.probabilitySum+=o.probability;
      if(o.method!==row.chosen) continue;
      g.chosen++;
      if(o.method!==row.plan.method) continue;
      g.executed++;
      const step=run.resolved[t];
      g.travel+=step.travel[index];
      g.progress+=distance(row.position)-distance(step.paths[index].at(-1));
    }
  }
  assert.equal(count,plans.length);
  for (const g of Object.values(groups)) g.meanProbability=g.probabilitySum/draws;
  console.log(JSON.stringify({actor,from,until,verifiedPlans:count,continued,samples,checked,ranked,
    draws,withoutWalk:stopped,groups,capacity},null,2));
}
audit(...process.argv.slice(2)).catch(e=>{console.error(e); process.exitCode=1;});
