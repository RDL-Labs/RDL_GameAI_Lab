// Evaluate only realized paths, not open trips from a previous departure.
// node night_return_report.cjs DIR (four matched, timed runs).
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const dir = process.argv[2];
const read = label => JSON.parse(fs.readFileSync(path.join(dir, label + '.json'), 'utf8'));
const distance = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
const round = x => Number(x.toFixed(3));
const recallEnabled = c => c.recall != null && c.recall !== 'off';
function counts(values) {
  const totals = {};
  for (const value of values) totals[value] = (totals[value] ?? 0) + 1;
  return totals;
}

function recallSummary(views, entered) {
  const ticks = {nearTicks:0, priorTicks:0, matched2Ticks:0, checkedTicks:0,
    rankedTicks:0, offeredTicks:0, selectedTicks:0, reorderedTicks:0,
    firstRanked:null, rankedBeforeEntering:0};
  for (const {actor,sec,recall} of views) {
    if (recall === null) continue;
    const where = `Invalid recall for ${actor} at ${sec}s`;
    assert(recall && Number.isFinite(recall.near) && recall.near >= 0 && recall.near <= 1, where);
    const {near,matched,checked,ranked,offered,selected,prior,reordered} = recall;
    assert([matched,ranked,offered].every(n=>Number.isInteger(n) && n >= 0), where);
    assert([checked,selected,prior,reordered].every(flag=>typeof flag === 'boolean'), where);
    assert(!selected || offered > 0, where);
    assert(offered <= ranked && (ranked === 0 || checked), where);
    assert(!reordered || prior, where);
    if (near > 0) ticks.nearTicks++;
    if (prior) ticks.priorTicks++;
    if (matched >= 2) ticks.matched2Ticks++;
    if (checked) ticks.checkedTicks++;
    if (ranked > 0) {
      ticks.rankedTicks++;
      ticks.firstRanked ??= sec;
      if (entered == null || sec < entered) ticks.rankedBeforeEntering++;
    }
    if (offered > 0) ticks.offeredTicks++;
    if (selected) ticks.selectedTicks++;
    if (reordered) ticks.reorderedTicks++;
  }
  return ticks;
}

function resident(run, actor, i) {
  const c = run.conditions;
  assert.equal(run.people[i].actor, actor);
  const person = run.people[i];
  const views = run.night.filter(v => v.actor === actor);
  const actions = run.trial.map(f => f.actions[i]);
  const pos = [c.positions[i], ...run.resolved.map(r => r.paths[i].at(-1))];
  const house = c.houses[actor];
  const homeDist = p => distance(p, c.home);
  assert.equal(pos.length, c.seconds + 1);
  assert.equal(views.length, c.seconds);
  assert(homeDist(pos[0]) > c.clearing);
  assert(views.every((v,t) => v.local_us === c.start_us + 1000000*t && v.day === c.day &&
    v.moon === (c.day === 1 ? 0 : 1) && v.sec === t));
  const first = condition => {
    const index = pos.findIndex(condition);
    return index === -1 ? null : index;
  };
  const entered = first(p => homeDist(p) <= c.clearing);
  const plaza = first(p => homeDist(p) <= c.centre);
  const door = first(p => distance(p,[house.x,house.z]) <= .8 * house.radius + 1e-12);
  const deposits = run.receipts.filter(d => d.actor === actor);
  for (const d of deposits) {
    assert(d.house === house.id && door != null && door <= d.t && distance(d.position,pos[d.t]) < 1e-9);
  }
  const states = run.cognition[actor], times = {};
  assert(states[0].sec === 0);
  states.forEach(({sec,state},j) => {
    times[state] = (times[state] ?? 0) + (states[j+1]?.sec ?? c.seconds) - sec;
  });
  const pathLength = run.resolved.map(r => r.travel[i]);
  return { actor, startLW:round(homeDist(pos[0])), entered, plaza, door,
    unload:deposits.map(d => [d.t,d.amount]), picks:person.pickups.length,
    closestLW:round(Math.min(...pos.map(homeDist))), endLW:round(homeDist(pos.at(-1))),
    pathLW:round(pathLength.reduce((s,x)=>s+x,0)), still:pathLength.filter(x=>x<1e-10).length,
    actions:counts(actions), states:times, legs:counts(views.map(v=>v.leg ?? 'inactive')),
    rules:counts(views.flatMap(v=>v.rule ? [v.rule] : [])),
    firstLight:views.find(v=>v.hearth || v.torches>0)?.sec ?? null,
    hearthTicks:views.filter(v=>v.hearth).length, torchTicks:views.filter(v=>v.torches>0).length,
    beforeEntering:counts(actions.slice(0,entered ?? c.seconds)),
    ...(recallEnabled(c) ? {recall:recallSummary(views,entered)} : {}) };
}

function report() {
  const runs = ['new-1','full-1','full-2','new-2'].map(read);
  const {day, ...common} = runs[0].conditions;
  const {actors,seconds,start_us,quiet_us,seed,positions,initial_fruit,clearing,centre,home} = common;
  if (recallEnabled(common)) {
    assert(['scene','position','continuity','position_h','binding_h'].includes(common.recall));
    assert(common.rehearsal && typeof common.rehearsal === 'object' && !Array.isArray(common.rehearsal));
  }
  assert.deepEqual(runs.map(r=>r.conditions.day), [1,15,15,1]);
  const pairs = [];
  for (const run of runs) {
    const {day, ...config} = run.conditions;
    assert.deepEqual(config,common);
    assert.deepEqual(run.training,runs[0].training);
    assert.deepEqual(run.trial[0].positions,positions);
    assert.deepEqual(run.trial[0].gaze.map(g=>g.yaw),runs[0].trial[0].gaze.map(g=>g.yaw));
    assert.equal(run.night.filter(v=>v.observed).length, run.stats.frames);
    assert.equal(run.stats.seconds,seconds);
  }
  for (const [a,b] of [[runs[0],runs[3]],[runs[1],runs[2]]]) {
    // Do not treat two timings of one deterministic trajectory as two seeds.
    for (const key of ['trial','resolved','night','goal_steps','cognition','receipts','people','storage'])
      assert.deepEqual(a[key],b[key], 'Mismatch between repeated runs: '+key);
    const people = actors.map((actor,i)=>resident(a,actor,i));
    const times = [a,b].map(r=>r.stats);
    pairs.push({day:a.conditions.day,people,times,meanSeconds:round((times[0].time+times[1].time)/2),
      actions:counts(a.trial.flatMap(f=>f.actions)), contacts:a.resolved.reduce((n,r)=>n+r.impacts.length,0)});
  }
  const data={seed,seconds,start_us,quiet_us,positions,initial_fruit,clearing,centre,home,
    ...(recallEnabled(common) ? {recall:common.recall,rehearsal:common.rehearsal} : {}),
    houseArrivalFraction:0.8, yaw:runs[0].trial[0].gaze.map(g=>g.yaw),
    source_sha:common.source_sha,mesh_sha:common.mesh_sha,threads:common.threads,julia:common.julia,
    godot:common.godot,order:['new-1','full-1','full-2','new-2'],pairs};
  fs.writeFileSync(path.join(dir,'night-summary.json'),JSON.stringify(data,null,2)+'\n');
  for (const pair of pairs) console.log({day:pair.day,actions:pair.actions,meanSeconds:pair.meanSeconds,
    deposits:pair.people.map(p=>p.unload),contacts:pair.contacts});
}
if (require.main === module) report();
module.exports={resident};
