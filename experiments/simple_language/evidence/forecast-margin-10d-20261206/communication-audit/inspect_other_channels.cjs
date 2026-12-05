'use strict';
// Observer-only, daily/final snapshots; no simulation or model changes.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const [root,output]=process.argv.slice(2);
const read=f=>JSON.parse(fs.readFileSync(f,'utf8').replace(/^\uFEFF/,''));
const result=read(path.join(root,'run/result.json')),input=read(path.join(root,'input.json'));
const canon=o=>o===null||typeof o!=='object'?JSON.stringify(o):Array.isArray(o)?'['+o.map(canon).join(',')+']':'{'+Object.keys(o).sort().map(k=>JSON.stringify(k)+':'+canon(o[k])).join(',')+'}';
const tally=rows=>{const counts={};for(const r of rows)counts[r.event]=(counts[r.event]||0)+1;return counts;};
const actors={},allFailures=[];
for(const actor of input.scene.experimental_actor_ids){
  const states=[...result.daily.map(d=>d.incidental_items[actor]),result.incidental_items[actor]];
  const unique=field=>[...new Map(states.flatMap(s=>(s[field]?.records||[]).map(r=>[canon(r),r]))).values()].sort((a,b)=>a.us-b.us);
  const alphabet=unique('alphabet_language'),camp=unique('camp_trade');
  const final=result.incidental_items[actor];
  const alphaCount=tally(alphabet),campCount=tally(camp);
  const coverage=(saved,counts)=>Object.fromEntries([...new Set([...Object.keys(saved),...Object.keys(counts)])].map(k=>[k,{saved:saved[k]||0,counter:counts[k]||0,complete:(saved[k]||0)===(counts[k]||0)}]));
  const failures=alphabet.filter(r=>/unavailable|unknown|unresolved|unheard|mismatch|misinterpret/.test(r.event)).map(r=>({...r,day:Math.floor(r.us/input.clock.day_us)+1,local_second:r.us%input.clock.day_us/1e6}));
  allFailures.push(...failures.map(r=>({actor,...r})));
  actors[actor]={alphabet_counters:final.alphabet_language.counters,alphabet_coverage:coverage(alphaCount,final.alphabet_language.counters),alphabet_failures:failures,
    camp_counters:final.camp_trade.event_counts,camp_coverage:coverage(campCount,final.camp_trade.event_counts),saved_communication_unresolved:camp.filter(r=>r.event==='communication_unresolved'),
    symbol_repair:states.map((s,i)=>({snapshot:i<result.daily.length?i+1:'final',enabled:s.symbol_repair?.enabled,issue_count:Object.keys(s.symbol_repair?.issues||{}).length,requests:s.symbol_repair?.request_count,choices:s.symbol_repair?.choice_count})),
    requested_meeting_counters:final.symbol_requested_meeting.counters};
  for(const [key,c]of Object.entries(actors[actor].alphabet_coverage))assert(c.saved<=c.counter,actor+' alphabet count overflow '+key);
}
const days={};for(const r of allFailures)days[r.day]=(days[r.day]||0)+1;
const report={schema:'forecast-margin-communication-other-v1',run:root,actors,failure_days:days,requested_teacher_days:result.daily.map((d,i)=>({day:i+1,...d.symbol_requested_meeting})),notes:['Snapshots are deduplicated by actor and full canonical record contents. Coverage is checked against counters, not assumed.','Alphabet calls/replies, item negotiation and naming repair are separate channels. Construction failures can precede any utterance.','Camp records are bounded and include frequent skipped calls; missing saved examples do not imply missing failures. Teacher/repair event counters are separate from performance/learning outcomes.']};
assert(!fs.existsSync(output),'output exists');fs.writeFileSync(output,JSON.stringify(report,null,2),{flag:'wx'});
console.log(JSON.stringify({failure_days:days,actors:Object.fromEntries(Object.entries(actors).map(([a,r])=>[a,{alphabet_counters:r.alphabet_counters,alphabet_coverage:r.alphabet_coverage,unresolved:r.saved_communication_unresolved,symbol_repair:r.symbol_repair.at(-1)}]))},null,2));
