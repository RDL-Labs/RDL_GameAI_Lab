// node compact_evidence.cjs EXPERIMENT_ROOT FRESH_OUTPUT_DIRECTORY
const fs=require('fs'), path=require('path');
const [root,out]=process.argv.slice(2);
if (!out) throw Error('usage: compact_evidence.cjs ROOT FRESH_OUTPUT_DIRECTORY');
if (fs.existsSync(out)) throw Error('fresh output directory required');
fs.mkdirSync(out,{recursive:true});
const read=name=>JSON.parse(fs.readFileSync(path.join(root,name),'utf8'));
const write=(name,value)=>fs.writeFileSync(path.join(out,name),JSON.stringify(value,null,2));
const baseline=read('exact-baseline-rng.json'),variant=read('exact-variant.json');
function choice(row) {
  if (!row) return null;
  return {method:row.method,ref:row.ref,seconds:row.seconds,acquire_seconds:row.acquire_seconds,
    time_forecast:row.time_forecast,execution:row.execution};
}
function call(row) {
  const isNew=row.after.record?.us!==row.before.record?.us;
  return {second:row.second,before:choice(row.before.choice),after:choice(row.after.choice),
    active_before:row.before.active,active_after:row.after.active,
    new_decision:isNew,review_reason:isNew?row.after.record.review_reason:null,
    rng_state_changed:row.before.rng_sha256!==row.after.rng_sha256,
    rng_hash_before:row.before.rng_sha256,rng_hash_after:row.after.rng_sha256,
    candidates:isNew?row.after.record.candidates.map((candidate,index)=>({method:candidate.method,
      priority:candidate.priority,probability:row.after.record.probabilities[index],gradient:candidate.gradient})):null};
}
function sequence(result) {
  const row=result.twelve_operation_replay;
  return {initial:choice(row.initial.choice),feedback:row.feedback.map(step=>({operation:step.operation,
    elapsed:step.active.elapsed,H:step.active.H,forecast:step.active.forecast,time_forecast:step.active.time_forecast,
    balance:step.site.forecast_balance})),before_review:choice(row.before_review.choice),after_review:choice(row.after_review.choice),
    new_decision_at12:row.new_decision_at12,review_reason:row.new_decision_at12?row.after_review.record.review_reason:null,
    rng_state_changed:row.before_review.rng_sha256!==row.after_review.rng_sha256,
    rng_hash_before:row.before_review.rng_sha256,rng_hash_after:row.after_review.rng_sha256,
    time_models:row.after_review.time_models};
}
write('exact-comparison.json',{scope:variant.scope,
  independent_calls:{baseline:baseline.independent_exact_calls.map(call),variant:variant.independent_exact_calls.map(call)},
  twelve_operation_replay:{baseline:sequence(baseline),variant:sequence(variant)},
  note:'A snapshot taken after old behavior has already charged H retains that debt. The controlled 12-operation replay starts before selecting ref4, so it measures the newly generated residual rather than retroactively deleting prior H. No whole-world transition or eventual pickup is asserted.'});
const comparison=read('day-comparison-full.json');
function day(run) {
  const d=run.d;
  return {day:run.day,actor_counts:run.actorCounts,
    d:{actions:d.actions,purpose_actions:d.purpose_actions,walk_status:d.walk_status,walked_distance:d.walked_distance,
      home_distance:d.home_distance,food_parent_H:d.food_parent_H,food_modes:d.food_modes,gates:d.gates,
      pickups:d.pickups.map(row=>({second:row.second,status:row.status,ref:row.food_ref,position:row.position})),
      approach_segments_total:d.approaches.length,
      approach_segments_with_food_purpose:d.approaches.filter(row=>(row.purposes.food||0)>0).length,
      approaches:d.approaches.filter(row=>(row.purposes.food||0)>0).map(row=>({start:row.start,end:row.end,target:row.target,actions:row.actions,purposes:row.purposes,
        observed_distance:row.observed_distance,actual_distance:row.actual_distance,parent_H:row.parent_H,
        trial_at_start:row.first.active?.id,trial_at_end:row.last.active?.id})),
      decision_count:d.decisions.length,review_reasons:d.review_reasons,
      closed_trials:d.closed_trials.map(trial=>({id:trial.id,key:trial.key,status:trial.status,evidence:trial.evidence,
        elapsed:trial.elapsed,forecast:trial.forecast,H:trial.H,time_forecast:trial.time_forecast,time_model_key:trial.time_model_key,time_learned:trial.time_learned})),
      time_models:d.final_acquisition.time_models||null,
      final_physical:{body:d.final_physical.body,position:d.final_physical.position,
        personal_stock:d.final_physical.personal_stock,inventory:d.final_physical.inventory,
        return_purpose:d.final_physical.return_purpose},home_activity:d.home_activity},
    diagnostic_timing:run.verification,daily_performance:run.daily_performance};
}
write('day-comparison.json',{note:comparison.note,baseline:day(comparison.baseline),variant:day(comparison.variant)});
for (const [source,target] of [
  ['conditions.json','conditions.json'],['variant-manifest.json','variant-manifest.json'],
  ['baseline-day9/verification.json','baseline-verification.json'],
  ['baseline-day9/daily-reconciliation-with-metric-scope.json','baseline-reconciliation.json'],
  ['variant-day9/completed.json','variant-completed.json'],
  ['variant-day9/patch-manifest.json','patch-source-hashes.json']]) fs.copyFileSync(path.join(root,source),path.join(out,target));
for (const name of ['forecast_margin_replay.jl','exact_input_probe.jl','analyze_replay.cjs','compact_evidence.cjs']) fs.copyFileSync(path.join(root,name),path.join(out,name));
console.log(JSON.stringify({output:out,files:fs.readdirSync(out).map(name=>({name,bytes:fs.statSync(path.join(out,name)).size}))},null,2));
