// Read-only saved-event inspection; no simulation or model imports.
'use strict';
const fs=require('node:fs'), path=require('node:path'), assert=require('node:assert/strict');
const roots={baseline:'C:/Users/ken_m/Documents/Codex/learning-parent-lw-10d-20261205',current:'C:/Users/ken_m/Documents/Codex/forecast-margin-lw-10d-20261206'};
const output=path.join(__dirname,'d-fishing-time-of-day.json');
if(fs.existsSync(output))throw Error('output exists: '+output);
const read=p=>JSON.parse(fs.readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const add=(o,k,n=1)=>o[k]=(o[k]??0)+n;
const reports={};
for(const [label,root]of Object.entries(roots)){
 const input=read(path.join(root,'input.json')),r=read(path.join(root,'run/result.json'));
 const dayUs=input.clock.day_us,nightUs=input.clock.phase_boundaries_us[2];
 const clock=us=>({day:Math.floor(us/dayUs)+1,local_second:us%dayUs/1e6,is_night:us%dayUs>=nightUs});
 const brief=e=>({...clock(e.us),...e});
 const events=r.events.filter(e=>e.actor==='npc_d'&&e.action!=='assist_feed');
 const dayRows=r.daily.map((d,i)=>({day:i+1,fish_ticks:0,night_fish_ticks:0,status_ticks:{},event_phases:{},night:d.night_activity.npc_d}));
 const bouts=[];
 for(let i=0;i<events.length;i++){
  const e=events[i],end=events[i+1]?.us??r.ended_us;
  if(e.action!=='fish'||end<=e.us)continue;
  let bout=bouts.at(-1);
  if(!bout||bout.end_us!==e.us){bout={start_us:e.us,end_us:end,start:clock(e.us),end_exclusive:clock(end),seconds:0,status_ticks:{},event_phases:{},methods:{},before:events.slice(Math.max(0,i-2),i).map(brief),after:[],receipts:[]};bouts.push(bout);}
  bout.end_us=end;bout.end_exclusive=clock(end);bout.seconds+=(end-e.us)/1e6;
  add(bout.status_ticks,e.status,(end-e.us)/1e6);add(bout.event_phases,e.phase,(end-e.us)/1e6);add(bout.methods,e.method??'none',(end-e.us)/1e6);
  bout.receipts.push(brief(e));bout.after=events.slice(i+1,i+4).map(brief);
  let at=e.us;
  while(at<end){const index=Math.floor(at/dayUs),stop=Math.min(end,(index+1)*dayUs),nightStart=index*dayUs+nightUs,row=dayRows[index];
   row.fish_ticks+=(stop-at)/1e6;row.night_fish_ticks+=Math.max(0,stop-Math.max(at,nightStart))/1e6;
   add(row.status_ticks,e.status,(stop-at)/1e6);add(row.event_phases,e.phase,(stop-at)/1e6);at=stop;
  }
 }
 for(const row of dayRows){const previous=row.day>1?r.daily[row.day-2].counts.npc_d.fish??0:0;assert.equal(row.fish_ticks,(r.daily[row.day-1].counts.npc_d.fish??0)-previous);}
 const trials=(r.mb_map.npc_d.acquisition.trials??[]).filter(t=>t.method==='fishing').map(t=>({...t,last_clock:clock(t.last_us)}));
 const capacityRecords=new Map();
 for(const d of r.daily)for(const record of d.physical.npc_d.activity_capacity_plan?.records??[])capacityRecords.set(record.us,record);
 const capacityNearFishing=[];
 for(const bout of bouts.filter(b=>b.seconds>=1000))capacityNearFishing.push({start:bout.start,end_exclusive:bout.end_exclusive,records:[...capacityRecords.values()].filter(x=>x.us>=bout.end_us-300e6&&x.us<=bout.end_us+120e6).map(brief)});
 reports[label]={root,clock:input.clock,dayRows,bouts,retained_fishing_trials:trials,capacity_near_long_fishing:capacityNearFishing};
}
const report={schema:'d-fishing-time-of-day-v1',reports,notes:['Intervals are half open [start,end), split at day boundaries. Fish durations reconcile to saved daily cumulative counts.','Clock night uses input.clock.phase_boundaries_us[2] (11,520 seconds each 17,280-second day). Event phase sleep is a cognition/action label and does not establish clock nighttime.','Trial elapsed is active task work including approach, not necessarily fish-action duration. last_us is the last work tick and does not establish the original start time.','Final acquisition trial histories and capacity records are bounded. Exact time overlap does not establish why fishing was selected.']};
fs.writeFileSync(output,JSON.stringify(report,null,2),{flag:'wx'});
console.log(JSON.stringify({output,reports:Object.fromEntries(Object.entries(reports).map(([label,x])=>[label,{days:x.dayRows,bouts:x.bouts.map(({receipts,...b})=>b),retained_fishing_trials:x.retained_fishing_trials,capacity_near_long_fishing:x.capacity_near_long_fishing}]))},null,2));
