// node this-file BASE_RUN [REPLAY_RUN]
const fs=require('fs');
const load=p=>JSON.parse(fs.readFileSync(p));
const r=load(process.argv[2]+'/run/result.json');
const rows=new Map();
for(const day of [...r.daily,r])for(const [actor,s]of Object.entries(day.incidental_items||{}))
 for(const e of s.camp_trade?.records||[])if(e.event!=='call_skipped')rows.set(actor+JSON.stringify(e),{actor,...e});
const calls=[...rows.values()].filter(e=>['call','sell_call'].includes(e.event));
const evidence={};
for(const e of [...rows.values()].filter(e=>e.event==='opportunity_result')){
 const key=e.actor+':'+e.key;
 const v=evidence[key]??={trials:0,successes:0};v.trials++;v.successes+=Number(e.success);v.H=e.H;
 v.next_probability=(v.successes+.5)/(v.trials+1);v.required_benefit=(v.H+.25)/v.next_probability;
}
const channels=Object.fromEntries(Object.entries(r.incidental_items).map(([a,s])=>[a,
 Object.fromEntries(Object.entries(s.camp_trade).filter(([k,v])=>typeof v==='number'||k==='event_counts'))]));
const summary={days:r.daily.length,channels,calls,evidence,expired:r.food_resources.expired_by_kind,
 trade:r.portable_items.counts,contracts:r.portable_items.records.filter(e=>e.offer_id)};
if(process.argv[3]){
 const replay=load(process.argv[3]+'/run/result.json');
 const day=replay.daily.length;
 const eq=require('util').isDeepStrictEqual;
 summary.replay={day,daily_equal:eq(r.daily[day-1],replay.daily[day-1]),
 events_equal:eq(r.events.filter(e=>e.us<replay.ended_us),replay.events),
 audit:load(process.argv[3]+'/audit.json')};
}
console.log(JSON.stringify(summary,null,2));
