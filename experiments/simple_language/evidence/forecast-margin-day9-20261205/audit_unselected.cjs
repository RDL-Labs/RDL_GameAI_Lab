// Read-only: classify candidate comparisons against the final executed purpose.
const fs=require('fs'),path=require('path');
const [root,out]=process.argv.slice(2);
const load=file=>fs.readFileSync(file,'utf8').trim().split(/\r?\n/).filter(Boolean).map(JSON.parse);
const tally=(rows,key)=>{const out={};for(const row of rows){const k=String(key(row));out[k]=(out[k]||0)+1;}return out;};
function audit(folder){
 const start=138240000000;
 const actions=load(path.join(folder,'movement_actions.jsonl')).filter(row=>row.actor==='npc_d');
 const byTime=new Map(actions.map(row=>[row.us,row]));
 const positions=load(path.join(folder,'positions.jsonl')).filter(row=>row.actor==='npc_d');
 const gates=new Map(positions.map(row=>[row.us-1e6,row.gate]));
 const log=load(path.join(folder,'acquisition_decisions.jsonl'));
 const decisions=log.filter(row=>row.kind==='decision'&&row.record.us>=start);
 const trials=log.filter(row=>row.kind==='trial_closed'&&row.record.last_us>=start);
 const unselected=decisions.filter(row=>row.record.review_reason==='unselected').map(entry=>{
   const us=entry.record.us,row=byTime.get(us),previous=byTime.get(us-1e6);
   return {second:(us-start)/1e6,selected:entry.record.choice,purpose:row?.plan.purpose_family??null,
     action:row?.action??null,status:row?.status??null,choice_after_preexecution:row?.acquisition_choice?.method??null,
     gate:gates.get(us),previous_purpose:previous?.plan.purpose_family??null,
     previous_action:previous?.action??null,previous_status:previous?.status??null,
     previous_choice:previous?.acquisition_choice?.method??null,
     trial_closures_seen:trials.filter(trial=>trial.us===us).map(trial=>({key:trial.record.key,status:trial.record.status,evidence:trial.record.evidence}))};
 });
 const foodAfterFood=unselected.filter(row=>row.purpose==='food'&&row.previous_purpose==='food');
 return {folder,total_decisions:decisions.length,review_reasons:tally(decisions,row=>row.record.review_reason),
   unselected:{count:unselected.length,current_purpose:tally(unselected,row=>row.purpose),
     transitions:tally(unselected,row=>`${row.previous_purpose}->${row.purpose}`),gates:tally(unselected,row=>row.gate),
     nonfood_final_plan:unselected.filter(row=>row.action!==null&&row.purpose!=='food').length,
     nonfood_final_plan_choice_cleared:unselected.filter(row=>row.action!==null&&row.purpose!=='food'&&row.choice_after_preexecution===null).length,
     missing_purpose_actions:unselected.filter(row=>row.purpose===null),
     food_after_food:foodAfterFood,
     examples:unselected.filter(row=>row.purpose!=='food').slice(0,10)}};
}
const report={scope:'D decisions from observer, joined to the final normal executor plan at the same microsecond and preceding tick. Source day.jl clears acquisition via parent_purpose_changed before the action observer for every non-food plan. This identifies current routing/clearing, not a direct CPU profile. A decision can be evaluated and discarded before execution.',
  baseline:audit(path.join(root,'baseline-day9')),variant:audit(path.join(root,'variant-day9'))};
fs.writeFileSync(out,JSON.stringify(report,null,2));
console.log(JSON.stringify({baseline:report.baseline,variant:report.variant},null,2));
