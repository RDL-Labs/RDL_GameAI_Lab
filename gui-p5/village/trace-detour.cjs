// Compare an opt-in Godot diagnostic with the original two-arm recording.
// node trace-detour.cjs <original benchmark> <diagnostic directory>
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const {readDetour} = require('./extract-detour.cjs');
const [original, traceDir] = process.argv.slice(2);
const read = (dir, name) => JSON.parse(fs.readFileSync(path.join(dir, name + '.json')));
const {field,runs} = readDetour(original);
const diagnostic = read(traceDir,'food-detour').conditions;
const actor = diagnostic.trace_resident;
const who = diagnostic.actors.indexOf(actor);
assert.ok(who >= 0);
const plants = read(original,'plants');
assert.deepEqual(read(traceDir,'plants'), plants);
const dist = (a,b) => Math.hypot(a[0]-b[0],a[1]-b[1]);
const sites = field.sites.map(([u,v,kind,stock],id) => {
  const point = [u/2,6-v/2];
  // Like the pickup code, measure to loose nuts rather than to their trunk.
  const targets = kind === 'acorn' ? plants[id].crop.filter(p=>p[4]===0xd38230).map(p=>[p[0],p[2]]) : [point];
  return {point,kind,stock,targets};
});
const arms = runs.map((run,index) => {
  const label = index ? 'all-1' : 'nuts-1';
  const fresh = read(traceDir,label), old = read(original,label);
  for (const key of ['source_sha','geometry_sha','mesh_sha','seed','seconds','actors','food_detour'])
    assert.deepEqual(fresh.conditions[key],old.conditions[key],key);
  for (const key of ['trial','people','readings','events','resolved','storage','approaches','visits','receipts','gates'])
    assert.deepEqual(fresh[key],old[key],key);
  assert.deepEqual(fresh.acorn.actors,old.acorn.actors);
  const rows = read(traceDir,label+'-trace');
  const actions = old.trial.map(f=>f.actions[who]);
  const positions = old.trial.map(f=>f.positions[who]).concat([old.resolved.at(-1).paths[who].at(-1)]);
  const inspections = old.acorn.actors[actor].inspections;
  const {trips,pickups} = run.people[who];
  const stock = sites.map(s=>s.stock);
  const collected = run.people.flatMap(p=>p.pickups);
  const nearest = old.trial.map(({sec}) => {
    for (const p of collected) if (p.t===sec) stock[p.siteIndex]--;
    let distance=Infinity;
    sites.forEach((s,i)=>{
      if (stock[i]>0) for (const xy of s.targets) {
        const d=dist(xy,positions[sec]);
        distance=Math.min(distance,d);
      }
    });
    return Number.isFinite(distance) ? distance : null;
  });
  const decisions = [];
  for (const row of rows) {
    const {sec,final,food_H,home_H,review,attempt,options,chosen,ballot,visible,returning} = row;
    assert.equal(actions[sec],final.action);
    if (options?.[0]?.probability!=null) {
      assert.ok(Math.abs(options.reduce((sum,c)=>sum+c.probability,0)-1)<1e-9);
      assert.ok(options.some(c=>c.method===chosen));
      for (const c of options) assert.ok(Math.abs(c.score-(c.priority+c.learned-c.penalty+c.prior))<1e-9);
    }
    // In mb_search_frontier_evidence, scan uses the current odometry cell.
    // Do not substitute hidden world coordinates if there was no query.
    const cell=options?.find(c=>c.method==='survey' && c.action==='scan')?.frontier?.cell;
    decisions[sec]={food_H,home_H,cell,review,attemptH:attempt?.H,chosen,ballot,returning,
      method:final.method,steer:final.steering_angle,angle:final.approach_angle,seen:visible.length,
      options:options?.map(c=>({method:c.method,p:c.probability,score:c.score,cell:c.frontier?.cell,
        priority:c.priority,prior:c.prior,penalty:c.penalty,learned:c.learned,place:c.frontier?.effort,
        debit:c.frontier?.penalty,bonus:c.frontier?.bonus}))};
  }
  const reviews=rows.filter((r,i)=>r.review && r.review.us!==rows[i-1]?.review?.us).map(r=>r.sec);
  console.log(label,actor,rows.length,'active /',actions.length,'s',reviews,'reviews');
  return {actions,positions,inspections,trips,pickups,nearest,decisions,reviews,used:collected.map(p=>[p.t,p.siteIndex])};
});
const data = {actor,arms,sites:sites.map(({point,kind,stock})=>({point,kind,stock})),
  houses:diagnostic.houses,solids:field.solids};
const html = fs.readFileSync(path.join(__dirname,'trace-detour.html'),'utf8')
  .replace('/*RECORD*/null',()=>JSON.stringify(data).replaceAll('<','\\u003c'));
fs.writeFileSync(path.join(traceDir,'trace.html'),html);
