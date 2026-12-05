const fs=require('fs'),path=require('path');
const r=JSON.parse(fs.readFileSync('C:/Users/ken_m/Documents/Codex/learning-parent-lw-10d-20261205/run/result.json','utf8'));
const start=155520e6,end=172800e6,out={};
const sec=us=>(us-start)/1e6;
const filtered=rows=>(rows??[]).filter(x=>x.us>=start&&x.us<end);
for(const a of ['npc_d','npc_c']){
 const m=r.mb_map[a],p=m.daily_plan;
 const acq=filtered(m.acquisition.records).map(x=>{
  const c=(x.candidates??[]).find(c=>c.method===x.choice);
  return {sec:sec(x.us),choice:x.choice,review:x.review_reason,anxiety:x.anxiety,selected:c?{method:c.method,source:c.source,technique:c.technique,ref:c.ref,seconds:c.seconds,availability:c.food_availability,priority:c.priority}:null};
 });
 out[a]={plan_records:p.plan_records.filter(x=>x.ended_us>=start&&x.ended_us<end),local_returns:filtered(p.local_returns),decisions:filtered(p.decisions),daily_active:p.active,acquisition:acq,goal_cues:filtered(m.goal_cues.records),last_food_contact:m.last_food_contact,food_sites:m.food_sites,predictability:filtered(r.daily[9].predictability[a].decisions)};
 console.log(JSON.stringify({actor:a,acquisition:acq,plan_records:out[a].plan_records.map(x=>({...x,start_second:sec(x.started_us),end_second:sec(x.ended_us)})),decisions:out[a].decisions.map(x=>({sec:sec(x.us),stage:x.stage,strategy:x.strategy,epoch:x.plan_epoch,review:x.review_reason,source:x.estimate?.food_source,return_probability:x.return_probability,scope:x.scope})),goal_keys:Object.keys(out[a].goal_cues[0]??{}),goals_count:out[a].goal_cues.length}));
}
fs.writeFileSync(path.join(__dirname,'planning-evidence.json'),JSON.stringify({scope:'Bounded final owner MB records. Missing early records do not mean no decision. Only day10 records are filtered here.',actors:out},null,2));
