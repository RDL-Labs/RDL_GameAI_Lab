const fs=require('fs');
const base='C:/Users/ken_m/Documents/Codex/learning-parent-activity-20261205/';
const folder=base+'replay-day9/';
const all=fs.readFileSync(folder+'movement_actions.jsonl','utf8').trim().split(/\r?\n/).map(JSON.parse);
const positions=fs.readFileSync(folder+'positions.jsonl','utf8').trim().split(/\r?\n/).map(JSON.parse);
const input=JSON.parse(fs.readFileSync(folder+'input.json','utf8'));
const final=JSON.parse(fs.readFileSync(folder+'run/result.json','utf8'));
const d=all.filter(x=>x.actor==='npc_d'),p=positions.filter(x=>x.actor==='npc_d');
const start=138240e6, time=x=>(x.us-start)/1e6;
const count=(xs,key)=>{const out={};for(const x of xs){const k=key(x);out[k]=(out[k]||0)+1;}return out;};
const stat=xs=>xs.length?{min:Math.min(...xs),max:Math.max(...xs),mean:xs.reduce((a,b)=>a+b,0)/xs.length,first:xs[0],last:xs.at(-1)}:null;
const dist=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1]);
const foodDistance=(x,ref)=>{const f=input.scene.food[ref];return f?dist(x,[f.x,f.z]):null;};
const compact=x=>({second:time(x),action:x.action,status:x.status,position:x.after,purpose:x.plan.purpose_family,method:x.plan.method,food_ref:x.plan.food_ref,arrival_target:x.plan.goal_arrival_target,goal_food:x.goal_food,daily_active:x.daily_active,parent_H:x.parent_H,method_H:x.method_H});
const targetSegments=[];
for(const x of d){const key=JSON.stringify([x.goal_food?.mode,x.goal_food?.target]);let seg=targetSegments.at(-1);if(!seg||seg.key!==key){seg={key,start:time(x),end:time(x),rows:[],mode:x.goal_food?.mode,target:x.goal_food?.target};targetSegments.push(seg);}seg.rows.push(x);seg.end=time(x);}
const segments=targetSegments.map(s=>({start:s.start,end:s.end,mode:s.mode,target:s.target,observed_action_rows:s.rows.length,actions:count(s.rows,x=>x.action),purpose:count(s.rows,x=>x.plan.purpose_family),walk_distance:s.rows.reduce((n,x)=>n+x.distance,0),goal_H:stat(s.rows.map(x=>x.goal_food.H)),parent_H_food:stat(s.rows.filter(x=>x.plan.purpose_family==='food').map(x=>x.parent_H)),actual_target_distance:Number.isInteger(s.target)&&s.target>=0?stat(s.rows.map(x=>foodDistance(x.after,s.target))):null,start_position:s.rows[0].before,end_position:s.rows.at(-1).after}));
const bins=[];
for(let lo=0;lo<17280;lo+=600){const rows=d.filter(x=>time(x)>=lo&&time(x)<lo+600),ps=p.filter(x=>time(x)>=lo&&time(x)<lo+600);if(!rows.length&&!ps.length)continue;bins.push({start:lo,end:lo+600,normal_rows:rows.length,actions:count(rows,x=>x.action),purposes:count(rows,x=>x.plan.purpose_family),stages:count(rows,x=>x.daily_active?.stage),strategies:count(rows,x=>x.daily_active?.strategy),food_modes:count(rows,x=>x.goal_food?.mode),food_targets:count(rows,x=>String(x.goal_food?.target)),walk_distance:rows.reduce((n,x)=>n+x.distance,0),net_displacement:ps.length?dist(ps[0].position,ps.at(-1).position):0,range_from_home:stat(ps.map(x=>dist(x.position,input.scene.home))),start_position:ps[0]?.position,end_position:ps.at(-1)?.position,parent_H_food:stat(rows.filter(x=>x.plan.purpose_family==='food').map(x=>x.parent_H)),goal_H:stat(rows.map(x=>x.goal_food.H))});}
const visits={};let prevCell=null;
for(const x of p){if(time(x)>8640)continue;const cell=x.position.map(v=>Math.floor(v/5)).join(',');let v=visits[cell];if(!v)v=visits[cell]={cell,seconds:0,entries:0,first:time(x),last:time(x)};v.seconds++;v.last=time(x);if(cell!==prevCell)v.entries++;prevCell=cell;}
const around17=[];let prevNear=false;
for(const x of p){const near=foodDistance(x.position,17)<=3;if(near&&!prevNear)around17.push({start:time(x),end:time(x),min_distance:foodDistance(x.position,17)});if(near){const s=around17.at(-1);s.end=time(x);s.min_distance=Math.min(s.min_distance,foodDistance(x.position,17));}prevNear=near;}
const modeSwitches=[];let old=null;
for(const x of d){const next=JSON.stringify([x.daily_active?.stage,x.daily_active?.strategy]);if(next!==old){modeSwitches.push({second:time(x),stage:x.daily_active?.stage,strategy:x.daily_active?.strategy,acquired:x.daily_active?.acquired,delivered:x.daily_active?.delivered,position:x.after});old=next;}}
const result={scope:'Read-only instrumented day9 replay. Action rows cover normal execute path; positions cover each actor-second. Times are seconds from day9 start. Target fields in search mode may retain stale evidence and are not proof of a current pursuit. Actual target distance uses static world source coordinates and zero-based refs. No extra RNG usage. See parent verification.json for equality scope.',verification:JSON.parse(fs.readFileSync(folder+'verification.json','utf8')),competition:all.filter(x=>time(x)===25&&(x.actor==='npc_b'||x.actor==='npc_d')).map(x=>({actor:x.actor,...compact(x)})),d:{normal_action_rows:d.length,position_rows:p.length,actions:count(d,x=>x.action),walk_status:count(d.filter(x=>x.action==='walk'),x=>x.status),purpose:count(d,x=>x.plan.purpose_family),distance:d.reduce((n,x)=>n+x.distance,0),bounding_box:{x:stat(p.map(x=>x.position[0])),z:stat(p.map(x=>x.position[1]))},range_from_home:stat(p.map(x=>dist(x.position,input.scene.home))),goal_modes:count(d,x=>x.goal_food.mode),arrival_target_actions:count(d.filter(x=>x.plan.goal_arrival),x=>String(x.plan.goal_arrival_target)),goal_food_H:stat(d.map(x=>x.goal_food.H)),bins,target_segments:segments,mode_switches:modeSwitches,source17_near_visits:around17,top_revisited_5m_cells:Object.values(visits).sort((a,b)=>b.entries-a.entries).slice(0,12),key_actions:d.filter(x=>!['walk','scan','rest'].includes(x.action)).map(compact)}};
const m=final.mb_map.npc_d;
result.competition=all.filter(x=>time(x)>=24&&time(x)<=25&&x.action==='pickup').map(x=>({actor:x.actor,...compact(x)}));
result.review_near_food={
 foods:[17,4,0].map(ref=>({ref,...input.scene.food[ref]})),
 trials:m.acquisition.trials.filter(x=>x.id===39||x.id===40),
 daily_decisions:m.daily_plan.decisions.filter(x=>x.us>=141100e6&&x.us<=141200e6),
 final_observation_of_source0:m.food_sites['0'],
 arrival_records:m.goal_arrival.food.records.filter(x=>x.us>=141100e6&&x.us<=141140e6),
 candidate_record_retention:{count:m.acquisition.records.length,first_us:m.acquisition.records[0]?.us,last_us:m.acquisition.records.at(-1)?.us,contains_transition:false},
 events:d.filter(x=>[2866,2867,2878,2879,2890,2891,2892,2893].includes(time(x))).map(compact),
 interpretation:'Both pickup trials end after their frozen 12-second forecast with different_candidate. At second2891 daily food_source is explore; source0 is still observed remaining/visible at second2892. acquisition_targets! resets arrival only when the newly selected ref changes. Visibility loss alone does not reset goal_arrival_update!. The exact candidate list and probability at this transition are no longer retained.'
};
const foodRows=d.filter(x=>x.plan.purpose_family==='food');
result.d.food_parent_H={first:foodRows[0].parent_H,first_second:time(foodRows[0]),last:foodRows.at(-1).parent_H,last_second:time(foodRows.at(-1)),...stat(foodRows.map(x=>x.parent_H))};
result.d.approach_row_purposes=count(d.filter(x=>x.goal_food.mode==='approach'),x=>x.plan.purpose_family);
result.reconciliation=JSON.parse(fs.readFileSync(folder+'daily-reconciliation-with-metric-scope.json','utf8'));
fs.writeFileSync(base+'day9-10/replay-evidence.json',JSON.stringify(result,null,2));
console.log(JSON.stringify({rows:d.length,distance:result.d.distance,approach_by_purpose:result.d.approach_row_purposes,food_parent_H:result.d.food_parent_H,retained_trials:result.review_near_food.trials.map(t=>({id:t.id,key:t.key,forecast:t.forecast,elapsed:t.elapsed,status:t.status,evidence:t.evidence})),output:base+'day9-10/replay-evidence.json'},null,2));
