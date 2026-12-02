// Saved event durations only; does not replay, modify or disable language.
const fs=require('fs'),path=require('path'),assert=require('assert/strict');
const roots=process.argv.slice(2);
assert(roots.length===4,'usage: OLD_NO_STARTER COMPOSITION COMPOSITION_OTHER_SEED OUTPUT_JSON');
const output=roots.pop();
const reports=roots.map(root=>{
  const read=file=>JSON.parse(fs.readFileSync(path.join(root,file),'utf8').replace(/^\uFEFF/,''));
  const result=read('run/result.json'),input=read('input.json'),completed=read('completed.json');
  const actions={},rules={},modes={},restMethods={};let actorTicks=0;
  for(const actor of input.scene.experimental_actor_ids){
    const events=result.events.filter(e=>e.actor===actor),actorActions={};
    for(let i=0;i<events.length;i++){
      const event=events[i],ticks=((events[i+1]?.us??result.ended_us)-event.us)/1e6;
      assert(ticks>=0);actorTicks+=ticks;
      for(const [target,key] of [[actions,event.action],[actorActions,event.action],[rules,event.configured_rule??'none'],[modes,event.selection_mode??'none']])target[key]=(target[key]??0)+ticks;
      if(event.action==='rest')restMethods[event.method??'none']=(restMethods[event.method??'none']??0)+ticks;
    }
    for(const key of new Set([...Object.keys(actorActions),...Object.keys(result.counts[actor])]))assert.equal(actorActions[key]??0,result.counts[actor][key]??0,actor+':'+key);
  }
  assert.equal(actorTicks,input.config.days*input.scene.experimental_actor_ids.length*input.clock.day_us/1e6);
  return {root,seed:input.config.seed,starter_vocabulary:input.scene.symbol_starter_vocabulary??false,
    native_main_seconds:completed.seconds,actor_ticks:actorTicks,actions,rules,modes,rest_methods:restMethods};
});
fs.writeFileSync(output,JSON.stringify({scope:'Read-only action-event duration aggregation; all action totals checked against saved counters. Configured-rule/method durations describe executed state, not measured CPU time. Rest is not uniformly cognitive inactivity. Independent trajectories cannot establish subsystem causality.',runs:reports},null,2)+'\n');
console.log(JSON.stringify(reports.map(r=>({root:r.root,walk:r.actions.walk,personal_house_idle_rest:r.rest_methods.personal_house_idle,sleep_external_gate:r.rest_methods.sleep_external_gate,probabilistic_selection:r.modes.probabilistic_H,seconds:r.native_main_seconds})),null,2));
