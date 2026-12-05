// Observer-only saved communication audit. No simulation/runtime import.
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root='C:/Users/ken_m/Documents/Codex/forecast-margin-lw-10d-20261206';
const output=path.join(__dirname,'negotiation-audit.json');
if(fs.existsSync(output))throw Error('output exists: '+output);
const read=p=>JSON.parse(fs.readFileSync(p,'utf8').replace(/^\uFEFF/,''));
const r=read(path.join(root,'run/result.json')),input=read(path.join(root,'input.json'));
const actors=input.scene.experimental_actor_ids,dayUs=input.clock.day_us;
const normal=s=>['negotiation:','negotiation-wait:','future-proposal:','future-consent:'].some(p=>String(s??'').startsWith(p));
const day=us=>Math.floor(us/dayUs)+1;
const clock=us=>({day:day(us),second:us%dayUs/1e6});
const stable=x=>JSON.stringify(x,(k,v)=>v&&typeof v==='object'&&!Array.isArray(v)?Object.fromEntries(Object.entries(v).sort(([a],[b])=>a.localeCompare(b))):v);
const add=(o,k,n=1)=>o[k]=(o[k]??0)+n;
const count=(rows,key)=>{const out={};for(const row of rows)add(out,key(row));return out;};
const channel=(snapshot,a)=>snapshot.incidental_items?.[a]?.negotiation_language;
const stores={channel:new Map(),repair:new Map(),observation:new Map()};
const snapshotSizes=[];
for(const [index,snapshot]of [...r.daily,r].entries())for(const actor of actors){
 const n=channel(snapshot,actor);if(!n)continue;
 snapshotSizes.push({snapshot:index+1,actor,channel:n.records?.length??0,repair:n.repair_learning?.records?.length??0,repair_enabled:n.repair_learning?.enabled??null,observation:n.observational_learning?.records?.length??0});
 for(const [name,rows]of [['channel',n.records??[]],['repair',n.repair_learning?.records??[]],['observation',n.observational_learning?.records??[]]])for(const record of rows){
  const key=name==='channel'?stable([actor,record.event,record.source,record.peer]):stable([actor,record]);
  const row={actor,...record};
  if(stores[name].has(key))assert.deepEqual(stores[name].get(key),row,'conflicting '+name+' receipt');
  else stores[name].set(key,row);
 }
}
const rows=Object.fromEntries(Object.entries(stores).map(([key,value])=>[key,[...value.values()].sort((a,b)=>a.us-b.us||a.actor.localeCompare(b.actor))]));
const coverage=[];
for(const actor of actors){
 for(let index=0;index<r.daily.length;index++){
  const now=channel(r.daily[index],actor)?.counts??{},before=index?channel(r.daily[index-1],actor)?.counts??{}:{};
  for(const event of ['spoken','received','unexpressed']){
   const expected=(now[event]??0)-(before[event]??0),saved=rows.channel.filter(x=>x.actor===actor&&x.event===event&&day(x.us)===index+1).length;
   assert.equal(saved,expected,`${actor}/day${index+1}/${event}`);coverage.push({actor,day:index+1,event,counter_delta:expected,saved_unique:saved});
  }
 }
 for(const [name,counters]of [['channel',channel(r,actor).counts],['observation',channel(r,actor).observational_learning?.counts??{}]])for(const [event,total]of Object.entries(counters)){
  const saved=rows[name].filter(x=>x.actor===actor&&x.event===event).length;
  assert.equal(saved,total,`${actor}/${name}/${event}`);coverage.push({actor,scope:name,event,cumulative:total,saved_unique:saved});
 }
}
const byScope=rows.channel.map(x=>({...x,scope:normal(x.source)?'normal':'classroom'}));
const normalRows=byScope.filter(x=>x.scope==='normal');
const repairId=x=>x.reaction?.id??(typeof x.reaction==='string'?x.reaction:x.source);
const repairFor=id=>rows.repair.filter(x=>repairId(x)===id||x.source==='teaching-choice:'+id||x.source==='negotiation-lesson:'+id);
const compact=x=>({...clock(x.us),actor:x.actor,event:x.event,source:x.source??null,peer:x.peer??null,text:x.text??null,status:x.status??null,form:x.reaction?.form??null,choice:x.record?.selection?.method??null,selection_probability:x.record?.selection?.selection_probability??null});
const unknownChains=rows.channel.filter(x=>x.event==='received'&&['unknown','unresolved'].includes(x.status)).map(receipt=>{
 const speaker=rows.channel.find(x=>x.event==='spoken'&&x.source===receipt.source&&x.actor===receipt.peer&&x.peer===receipt.actor);
 const id='negotiation-question:'+receipt.source+':'+receipt.actor;
 const ownUseSource=receipt.source.replace(/:prompt$/,':use');
 const ownUse=rows.channel.filter(x=>x.source===ownUseSource&&x.actor===receipt.actor&&x.event==='spoken');
 const ordinaryLater=normalRows.filter(x=>x.actor===receipt.actor&&x.event==='spoken'&&x.intent===speaker?.intent&&x.us>receipt.us);
 return {scope:normal(receipt.source)?'normal':'classroom',source:receipt.source,teacher:receipt.peer,learner:receipt.actor,concept:speaker?.intent??null,original:compact(receipt),reaction_id:id,repair:repairFor(id).map(compact),observation:rows.observation.filter(x=>x.actor===receipt.actor&&x.source==='negotiation-lesson:'+id).map(compact),fresh_self_use:ownUse.map(compact),later_normal_spoken:ordinaryLater.map(compact)};
});
const unexpressed=normalRows.filter(x=>x.event==='unexpressed').map(x=>({...compact(x),intent:x.intent,question_or_repair_records:repairFor('negotiation-question:'+x.source+':'+x.actor).map(compact)}));
const finalRepair=Object.fromEntries(actors.map(actor=>{const p=channel(r,actor).repair_learning;return[actor,{enabled:p?.enabled??null,pending:p?.pending?{status:p.pending.status,phase:p.pending.phase,reaction:p.pending.reaction,last_us:p.pending.last_us}:null,record_count:p?.records?.length??0}];}));
const observations=rows.observation.map(x=>({...compact(x),scope:normal(x.source)?'normal':String(x.source??'').includes('initial-teaching-runtime:')?'classroom':'other',motion:x.motion??null,ref:x.ref??null}));
const report={schema:'negotiation-communication-audit-v1',root,day_us:dayUs,
 summary:{channel:count(byScope,x=>`${x.scope}/${x.event}/${x.status}`),normal_unexpressed_by_concept:count(unexpressed,x=>x.intent),normal_unexpressed_by_day:count(unexpressed,x=>x.day),normal_unexpressed_after_training_by_concept:count(unexpressed.filter(x=>x.day>5),x=>x.intent),normal_unexpressed_with_repair:unexpressed.filter(x=>x.question_or_repair_records.length).length,repair_events:count(rows.repair,x=>x.event),repair_question_forms:count(rows.repair.filter(x=>x.event==='question'),x=>x.reaction.form),observation:count(observations,x=>`${x.scope}/${x.event}`),unknown_chains:unknownChains.length,coverage_checks:coverage.length},
 coverage,snapshot_sizes:snapshotSizes,final_repair:finalRepair,unknown_chains:unknownChains,normal_unexpressed:unexpressed,normal_channel:normalRows,observations,repair_records:rows.repair,
 notes:['The observer deduplicates daily snapshots and final records; it does not sum snapshot copies. Every daily communication counter and final channel/observation counter represented here was checked against unique receipts.',
 'Repair records have no cumulative counters in the saved snapshot; absence there is not independently counter-covered. Snapshot sizes, enabled flags and final pending state are retained.',
 'unexpressed means no word packet emitted; it is not a listener unknown-language receipt. No received record is expected for that attempt.',
 'Source IDs join original speech, question, teaching choice, demonstration, learning and fresh self-use. Later ordinary uses have the same actor/concept but are separate episodes; these are not automatically continuations of the original negotiation.',
 'Classroom prompt/practice and teaching demonstrations are separated from normal negotiation. A question cue is a configured nonlexical vocalization/gesture, not evidence of a learned verbal question phrase.',
 'Observational learning requires its own receipt. An unobserved/unattended demo does not imply that the spoken message was unheard or semantically unknown.']};
fs.mkdirSync(__dirname,{recursive:true});fs.writeFileSync(output,JSON.stringify(report,null,2),{flag:'wx'});
console.log(JSON.stringify({output,summary:report.summary,final_repair:report.final_repair,chains:unknownChains.map(x=>({source:x.source,concept:x.concept,learner:x.learner,repair:x.repair.map(y=>[y.event,y.second,y.choice]),self_use:x.fresh_self_use,later_normal:x.later_normal_spoken.length}))},null,2));
