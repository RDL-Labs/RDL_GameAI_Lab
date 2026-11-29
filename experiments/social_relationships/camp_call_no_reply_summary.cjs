// Compact observer evidence, separate from decision input and runtime logging.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const {isDeepStrictEqual} = require('node:util');
const [base, replay, output] = process.argv.slice(2);
if (!output || fs.existsSync(output)) throw Error('usage: BASE REPLAY FRESH_OUTPUT_JSON');
const read = (dir, file) => JSON.parse(fs.readFileSync(path.join(dir, file), 'utf8'));
const sha = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');
const calls = Object.values(read(replay, 'audit.json')).sort((a,b) => a.created_us-b.created_us || a.caller.localeCompare(b.caller));
const verification = read(replay, 'verification.json');
const semanticVerification = read(replay, 'food_state_verification.json');
assert.equal(semanticVerification.length,10);
assert.ok(semanticVerification.every(v=>v.food_equal && v.nonfood_serialized_equal));
const completed = read(replay, 'completed.json');
const original = read(base, 'run/result.json');
const rerun = read(replay, 'run/result.json');
const reasons = {}, byDirection = {}, byActor = {}, byDay = {}, busy = [];
let sameItemOwnedButNotRecalled=0, heard=0;
const count = (obj,key) => {obj[key]=(obj[key]||0)+1;};
for (const call of calls) {
  count(byActor,call.caller);count(byDay,Math.floor(call.created_us/17280000000)+1);
  call.day=Math.floor(call.created_us/17280000000)+1;
  call.day_second=(call.created_us%17280000000)/1000000;
  for (const [actor, peer] of Object.entries(call.peers)) {
    const attempt=peer.attempt;
    const reason=attempt?.reason || 'not_heard';
    assert.notEqual(reason,'evaluating','unclassified first gate');
    count(reasons,reason);count(byDirection,`${call.direction}:${reason}`);
    if (attempt) heard++;
    if (reason==='sale_kind_not_recalled' && (attempt.stock[call.kind-1]>0 || attempt.held.includes(call.kind))) sameItemOwnedButNotRecalled++;
    if (reason==='busy') {
      const working=(attempt.pending_action || attempt.focus_working) && attempt.processing_progress[0]===0;
      const obligation=attempt.social_pending || attempt.item_social_pending || attempt.work_wait || attempt.aid_delivery || attempt.item_offer;
      assert.equal(attempt.busy,working||obligation);
      busy.push({call:call.id,actor,working,obligation,later_awake_free_ticks:peer.after_heard_awake_free_ticks});
    }
  }
}
const originalCamp=Object.fromEntries(Object.entries(original.incidental_items).map(([actor,state])=>[actor,state.camp_trade]));
for (const [actor,camp] of Object.entries(originalCamp)) {
  assert.equal(byActor[actor],camp.calls);
  assert.equal(camp.replied,0);
  assert.equal(calls.reduce((n,c)=>n+(c.peers[actor]?.attempt?1:0),0),camp.heard);
}
assert.equal(calls.length,15);assert.equal(heard,44);
const topLevelJsonMatches=Object.fromEntries(Object.keys(original).map(k=>[k,isDeepStrictEqual(original[k],rerun[k])]));
const evidence={
  date:'2026-11-29',base_run:base,replay_run:replay,
  input_sha256:sha(path.join(base,'input.json')),
  original_result_sha256:sha(path.join(base,'run/result.json')),
  replay_result_sha256:sha(path.join(replay,'run/result.json')),
  observer_audit_sha256:sha(path.join(replay,'audit.json')),
  call_count:calls.length,possible_caller_peer_pairs:45,heard_pairs:heard,
  first_blocker_counts:reasons,by_direction:byDirection,calls_by_actor:byActor,calls_by_day:byDay,
  sale_same_item_owned_but_not_recalled:sameItemOwnedButNotRecalled,busy,
  verification,semantic_verification:semanticVerification,top_level_json_matches:topLevelJsonMatches,completed,
  limits:[
    'First blocking gate is exclusive; other overlapping constraints may also exist.',
    'Private stock is observer evidence only; no new actor access was introduced.',
    'Later awake/free ticks do not establish that a renewed evaluation would reply.',
    'Whole checkpoint byte equality failed only in food; food values were checked with Julia isequal, the remaining state graph (including stored RNG) with serialization hashes. Cross-field alias identity involving food was not separately checked.',
    'JSON comparison is supplemental; JavaScript numbers do not preserve all UInt64 precision.',
    'Diagnostics are not a speed benchmark. No runtime behavior change or counterfactual agreement test.'
  ],calls
};
fs.writeFileSync(output,JSON.stringify(evidence,null,2)+'\n');
console.log(JSON.stringify({calls:calls.length,heard,reasons,byDirection,sameItemOwnedButNotRecalled,
  checkpointMatches:verification.filter(x=>x.serialized_state_equal).length,
  jsonDifferences:Object.keys(topLevelJsonMatches).filter(k=>!topLevelJsonMatches[k])},null,2));
