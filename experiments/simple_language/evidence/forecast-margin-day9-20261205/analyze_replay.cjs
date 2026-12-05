// node analyze_replay.cjs BASELINE_REPLAY VARIANT_REPLAY OUTPUT_JSON
// Read-only analysis; all timings below are simulated seconds unless labelled CPU.
const fs = require('fs');
const path = require('path');
const [baselineFolder, variantFolder, outputPath] = process.argv.slice(2);
if (!outputPath) throw Error('usage: analyze_replay.cjs BASELINE_REPLAY VARIANT_REPLAY OUTPUT_JSON');
const readJSON = name => JSON.parse(fs.readFileSync(name, 'utf8'));
const readRows = name => fs.existsSync(name) ? fs.readFileSync(name, 'utf8').trim().split(/\r?\n/).filter(Boolean).map(JSON.parse) : [];
const tally = (rows, key) => { const out = {}; for (const row of rows) { const item=String(key(row)); out[item]=(out[item]||0)+1; } return out; };
const stats = samples => samples.length ? {first:samples[0],last:samples.at(-1),min:Math.min(...samples),max:Math.max(...samples),mean:samples.reduce((a,b)=>a+b,0)/samples.length} : null;
const distance = (a,b) => Math.hypot(a[0]-b[0],a[1]-b[1]);
function summarize(folder) {
  const verification = readJSON(path.join(folder,'verification.json'));
  const input = readJSON(path.join(folder,'input.json'));
  const result = readJSON(path.join(folder,'run/result.json'));
  const day = verification.day;
  const start = (day-1)*input.clock.day_us;
  const second = row => (row.us-start)/1e6;
  const allRows = readRows(path.join(folder,'movement_actions.jsonl'));
  const rows = allRows.filter(row=>row.actor==='npc_d');
  const positions = readRows(path.join(folder,'positions.jsonl')).filter(row=>row.actor==='npc_d');
  const decisionRows = readRows(path.join(folder,'acquisition_decisions.jsonl'));
  const decisions = decisionRows.filter(row=>row.kind==='decision' && row.record.us>=start).map(row=>({second:second(row.record),...row.record}));
  // The observer's first flush includes retained history. Only trials actually
  // stepped on this replay day belong to the day's closed-trial comparison.
  const closedTrials = decisionRows.filter(row=>row.kind==='trial_closed' && row.record.last_us>=start).map(row=>({second:second(row),...row.record}));
  const actualFoodDistance = (position,ref) => {
    const food = input.scene.food[ref]; return food ? distance(position,[food.x,food.z]) : null;
  };
  const compact = row => ({second:second(row),action:row.action,status:row.status,position:row.after,purpose:row.plan.purpose_family,
    method:row.plan.method,food_ref:row.plan.food_ref,goal_food:row.goal_food,parent_H:row.parent_H,
    active:row.acquisition_active,choice:row.acquisition_choice,parent_active:row.parent_active_food});
  const targetSegments=[];
  for (const row of rows) {
    const key=JSON.stringify([row.goal_food?.mode,row.goal_food?.target]);
    let segment=targetSegments.at(-1);
    if (!segment || segment.key!==key) {segment={key,rows:[],mode:row.goal_food?.mode,target:row.goal_food?.target};targetSegments.push(segment);}
    segment.rows.push(row);
  }
  const approaches=targetSegments.filter(segment=>segment.mode==='approach').map(segment=>({
    start:second(segment.rows[0]),end:second(segment.rows.at(-1)),mode:segment.mode,target:segment.target,
    actions:tally(segment.rows,row=>row.action),purposes:tally(segment.rows,row=>row.plan.purpose_family),
    observed_distance:stats(segment.rows.map(row=>row.goal_food?.estimate?.distance).filter(Number.isFinite)),
    actual_distance:stats(segment.rows.map(row=>actualFoodDistance(row.after,segment.target)).filter(Number.isFinite)),
    parent_H:stats(segment.rows.filter(row=>row.plan.purpose_family==='food').map(row=>row.parent_H).filter(Number.isFinite)),
    first:compact(segment.rows[0]),last:compact(segment.rows.at(-1))
  }));
  const mb = result.mb_map.npc_d;
  const previousDaily=result.daily[day-2], finalDaily=result.daily[day-1];
  const actorCounts={};
  for (const actor of Object.keys(finalDaily.counts)) {
    actorCounts[actor]={};
    for (const [action,total] of Object.entries(finalDaily.counts[actor])) actorCounts[actor][action]=total-(previousDaily.counts[actor]?.[action]||0);
  }
  const foodRows=rows.filter(row=>row.plan.purpose_family==='food');
  return {
    folder,day,verification,actorCounts,
    d:{normal_action_rows:rows.length,position_rows:positions.length,actions:tally(rows,row=>row.action),
      purpose_actions:tally(rows,row=>`${row.plan.purpose_family}/${row.action}`),
      walk_status:tally(rows.filter(row=>row.action==='walk'),row=>row.status),
      walked_distance:rows.reduce((sum,row)=>sum+row.distance,0),
      home_distance:stats(positions.map(row=>distance(row.position,input.scene.home))),
      food_parent_H:stats(foodRows.map(row=>row.parent_H).filter(Number.isFinite)),
      food_modes:tally(foodRows,row=>row.goal_food?.mode),
      gates:tally(positions,row=>row.gate),
      pickups:rows.filter(row=>row.action==='pickup').map(compact),
      key_actions:rows.filter(row=>!['walk','scan','rest'].includes(row.action)).map(compact),
      approaches,
      old_transition_window:rows.filter(row=>second(row)>=2865&&second(row)<=2905).map(compact),
      decisions,review_reasons:tally(decisions,row=>row.review_reason),closed_trials:closedTrials,
      final_acquisition:mb.acquisition,final_parent_models:mb.parent_mb?.models,
      final_physical:finalDaily.physical.npc_d,home_activity:finalDaily.home_activity.actors.npc_d,
      first_competition:allRows.filter(row=>second(row)>=24&&second(row)<=25&&row.action==='pickup').map(row=>({actor:row.actor,...compact(row)}))
    },
    daily_performance:finalDaily.performance
  };
}
const baseline=summarize(baselineFolder), variant=summarize(variantFolder);
const comparison={
  note:'Same day8 checkpoint and inputs; all actors evolve after the implementation change. Exact same 2867-second encounter is not guaranteed. Read-only diagnostics do not alter RNG. CPU values include observer IO/compilation and are not a clean speed comparison. Source-coordinate distances are observer diagnostics, not actor knowledge. Parent H is sampled at actual food-purpose actions, not day-end.',
  baseline,variant,
  summary:{baseline:{actions:baseline.d.actions,distance:baseline.d.walked_distance,pickups:baseline.d.pickups.map(x=>({second:x.second,status:x.status,ref:x.food_ref}))},
    variant:{actions:variant.d.actions,distance:variant.d.walked_distance,pickups:variant.d.pickups.map(x=>({second:x.second,status:x.status,ref:x.food_ref})),review_reasons:variant.d.review_reasons}},
};
fs.writeFileSync(outputPath,JSON.stringify(comparison,null,2));
console.log(JSON.stringify(comparison.summary,null,2));
