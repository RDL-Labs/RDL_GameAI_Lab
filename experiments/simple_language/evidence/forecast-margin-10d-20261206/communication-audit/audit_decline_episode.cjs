// Read-only saved-record audit of the day-8 A-to-B offer and repeated decline attempts.
'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root='C:/Users/ken_m/Documents/Codex/forecast-margin-lw-10d-20261206';
const out=path.join(__dirname,'day8-decline-episode.json');
if(fs.existsSync(out))throw Error('output exists: '+out);
const read=p=>JSON.parse(fs.readFileSync(p,'utf8'));
const r=read(path.join(root,'run/result.json')),audit=read(path.join(__dirname,'negotiation-audit.json'));
const dayUs=audit.day_us,start=7*dayUs,id='npc_a:121612000000:op:121612000000:npc_a';
const records=new Map();
for(const snapshot of [...r.daily,r])for(const receipt of snapshot.portable_items?.records??[])records.set(JSON.stringify(receipt),receipt);
const portable=[...records.values()];
const offer=portable.find(x=>x.id===id&&x.status==='offered');
const closed=portable.filter(x=>x.id===id&&x.status!=='offered');
assert(offer);assert.equal(offer.created_us,start+652e6);assert.equal(offer.expires_us,start+682e6);
assert.equal(closed.length,1);assert.equal(closed[0].status,'expired');assert.equal(closed[0].us,offer.expires_us);
const responses=audit.normal_unexpressed.filter(x=>x.actor==='npc_b'&&x.peer==='npc_a'&&x.day===8&&x.intent==='decline');
assert.equal(responses.length,29);assert.deepEqual(responses.map(x=>x.second),Array.from({length:29},(_,i)=>653+i));
assert(responses.every(x=>x.question_or_repair_records.length===0));
const overlappingOffers=portable.filter(x=>x.status==='offered'&&x.target==='npc_b'&&x.created_us<=start+681e6&&x.expires_us>start+653e6);
assert.equal(overlappingOffers.length,1);assert.equal(overlappingOffers[0].id,id);
const events=r.events.filter(x=>x.actor==='npc_b'&&x.action!=='assist_feed');
const index=events.findIndex(x=>x.us===start+653e6);
assert(index>=0);assert.equal(events[index].action,'item_decline');assert.equal(events[index].status,'item_unavailable');
assert.equal(events[index+1].us,start+682e6);assert.equal(events[index+1].method,'personal_house_return');
const report={schema:'day8-decline-episode-v1',root,offer,terminal:closed[0],overlapping_offers_for_B:overlappingOffers.length,
 offered_speech:audit.normal_channel.filter(x=>x.us===offer.created_us),
 decline_attempts:responses,
 held_action:events[index],next_action:events[index+1],held_action_seconds:(events[index+1].us-events[index].us)/1e6,
 day7_end_B_known_words:r.daily[6].social_vocabulary_training.npc_b.known_words,
 day8_end_B_known_words:r.daily[7].social_vocabulary_training.npc_b.known_words,
 notes:['The 29 operation IDs are response attempts during one offer, not 29 independent conversations.',
 'The channel response IDs do not themselves contain the offer ID. Association is established by the unique overlapping offer to B, A/B peers, the exact live interval and the held decline action; offered and expired receipts share the same offer ID.',
 'The original exchange speech was interpreted. The subsequent inability was expressing decline; no question or teaching receipt followed these attempts.',
 'A null decline in day-end known_words is an owner readout, not proof of every hidden lexical relation.']};
fs.writeFileSync(out,JSON.stringify(report,null,2),{flag:'wx'});
console.log(JSON.stringify({output:out,offer_second:(offer.created_us-start)/1e6,expired_second:(closed[0].us-start)/1e6,decline_attempts:responses.length,held_action_seconds:report.held_action_seconds,unique_overlapping_offer:true,offered_speech:report.offered_speech},null,2));
