// Observer-only saved-result analysis. No replay, state mutation or model import.
const fs=require('fs'),path=require('path'),assert=require('assert/strict');
const out=__dirname;
const roots={baseline:'C:/Users/ken_m/Documents/Codex/teaching-course-lw-10d-20261205',current:'C:/Users/ken_m/Documents/Codex/learning-parent-lw-10d-20261205'};
const read=p=>JSON.parse(fs.readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const add=(o,k,n)=>(o[k]=(o[k]??0)+n);
const briefBody=b=>Object.fromEntries(['sugar','fat','tissue','body_demand','alive','incapacitated','activity_capacity'].map(k=>[k,b[k]]));
const methods=m=>m?.startsWith('mb_')?'mb_memory':m?.startsWith('cue:')?m.split(':').slice(0,2).join(':'):m?.startsWith('step_')?'step':m?.startsWith('horizon_')?'horizon':m?.startsWith('opening:')?'opening':m?.startsWith('ground_')?'ground':m??'none';
const runs={};
for(const [name,root] of Object.entries(roots)){
 const r=read(path.join(root,'run/result.json')),input=read(path.join(root,'input.json'));
 const dayus=input.clock.day_us,actors=input.scene.experimental_actor_ids;
 const report={root,day_us:dayus,actors:{},day_performance:{},scope:'Event interval durations checked against exact saved daily action counters. Positions are only day boundaries and home/camp crossings; no full trajectory. Night distance is actual observer-measured displacement, not estimated from walk count.'};
 for(const day of [9,10])report.day_performance[day]=r.daily[day-1].performance;
 for(const actor of actors){
  const events=r.events.filter(e=>e.actor===actor&&e.action!=='assist_feed');
  const days={};
  for(const day of [9,10]){
   const start=(day-1)*dayus,end=day*dayus,s=r.day_starts[day-1][actor],p=r.daily[day-1].physical[actor];
   const counter=r.daily[day-1].counts[actor],prev=r.daily[day-2].counts[actor];
   const d={day,counts:Object.fromEntries(Object.keys(counter).map(k=>[k,counter[k]-(prev[k]??0)])),event_counts:{},action_purpose:{},action_method:{},action_status:{},phase_action:{},hour_blocks:{},special_segments:[],food_events:[],start:{position:s.position,body:briefBody(s.body),personal_stock:s.personal_stock,inventory:s.inventory},end:{position:p.position,body:briefBody(p.body),personal_stock:p.personal_stock,inventory:p.inventory},camp:r.daily[day-1].camp_activity.actors[actor],camp_events:r.daily[day-1].camp_activity.events.filter(e=>e.actor===actor),home:r.daily[day-1].home_activity.actors[actor],home_events:r.daily[day-1].home_activity.events.filter(e=>e.actor===actor),night:r.daily[day-1].night_activity[actor],house_attention:{},food:{},trips:[]};
   for(const k of ['sleep_ticks','travel_ticks','idle_ticks','entries'])d.house_attention[k]={start:s.house_attention[k],end:p.house_attention[k],delta:p.house_attention[k]-s.house_attention[k]};
   d.house_attention.wakeups={start:s.house_attention.wakeups,end:p.house_attention.wakeups,delta:Object.fromEntries(Object.keys(p.house_attention.wakeups).map(k=>[k,p.house_attention.wakeups[k]-(s.house_attention.wakeups[k]??0)]))};
   d.cumulative_max_radius={start:s.max_radius_observer_only,end:p.max_radius_observer_only};
   d.meals=(r.daily[day-1].food_resources.meals??[]).filter(m=>m.actor===actor&&m.us>=start&&m.us<end);
   for(const k of ['personal','inventory','consumed'])d.food[k]={start:r.daily[day-2].food_resources[k]?.[actor],end:r.daily[day-1].food_resources[k]?.[actor]};
   const ownTrips=r.daily[day-1].predictability?.[actor]?.trips??[];
   d.trips=ownTrips.filter(t=>t.ended_us>=start&&t.ended_us<end).map(t=>Object.fromEntries(['started_us','departed_us','ended_us','elapsed_seconds','status','reason','context','energy'].map(k=>[k,t[k]])));
   for(let i=0;i<events.length;i++){
    const e=events[i],a=Math.max(start,e.us),b=Math.min(end,events[i+1]?.us??r.ended_us);if(b<=a)continue;
    const sec=(b-a)/1e6,purpose=e.purpose_family??'none';add(d.event_counts,e.action,sec);add(d.action_purpose,`${e.action}|${purpose}`,sec);add(d.action_method,`${e.action}|${methods(e.method)}`,sec);add(d.action_status,`${e.action}|${e.status}`,sec);add(d.phase_action,`${e.phase}|${e.action}`,sec);
    let at=a;while(at<b){const bin=Math.floor((at-start)/600e6),until=Math.min(b,start+(bin+1)*600e6),key=String(bin);d.hour_blocks[key]??={};add(d.hour_blocks[key],`${e.action}|${purpose}`,(until-at)/1e6);at=until;}
    if(!['walk','scan','rest','run','climb'].includes(e.action)||e.action==='rest'&&sec>=1000)d.special_segments.push({...e,start_second:(a-start)/1e6,end_second:(b-start)/1e6,ticks:sec});
    if(['pickup','recover','fish','deposit','eat','process_food'].includes(e.action))d.food_events.push({...e,start_second:(a-start)/1e6,end_second:(b-start)/1e6,ticks:sec});
   }
   for(const k of new Set([...Object.keys(d.counts),...Object.keys(d.event_counts)]))assert.equal(d.counts[k]??0,d.event_counts[k]??0,`${name}/${actor}/${day}/${k}`);
   assert.equal(Object.values(d.event_counts).reduce((a,b)=>a+b,0),dayus/1e6);
   days[day]=d;
  }
  report.actors[actor]=days;
 }
 runs[name]=report;
}
const diff=[];
for(const day of [9,10])for(const actor of Object.keys(runs.current.actors)){
 const b=runs.baseline.actors[actor][day],c=runs.current.actors[actor][day];
 diff.push({day,actor,baseline:b.counts,current:c.counts,delta:Object.fromEntries(Object.keys(c.counts).map(k=>[k,c.counts[k]-(b.counts[k]??0)])),current_walk_purposes:Object.fromEntries(Object.entries(c.action_purpose).filter(([k])=>k.startsWith('walk|'))),baseline_walk_purposes:Object.fromEntries(Object.entries(b.action_purpose).filter(([k])=>k.startsWith('walk|'))),current_scan_purposes:Object.fromEntries(Object.entries(c.action_purpose).filter(([k])=>k.startsWith('scan|'))),current_night:c.night,baseline_night:b.night});
}
fs.writeFileSync(path.join(out,'activity-evidence.json'),JSON.stringify({source_files:roots,counts_verified:true,diff,runs},null,2));
console.log(JSON.stringify({output:path.join(out,'activity-evidence.json'),verified_actor_days:diff.length*2,delta:diff.map(d=>({day:d.day,actor:d.actor,walk:d.delta.walk,scan:d.delta.scan}))}));
