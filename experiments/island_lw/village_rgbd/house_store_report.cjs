// Observer only. Check the resolved body path against the actual door jambs
// after the simulation. Neither their location nor a route reaches the actor.
const fs=require('node:fs'), path=require('node:path'), assert=require('node:assert/strict');
const {createHash}=require('node:crypto');
const {isDeepStrictEqual}=require('node:util');
const [dir,mode]=process.argv.slice(2);
const read=name=>fs.readFileSync(path.join(dir,name+'.json'));
const geometry=read('geometry');
const {obstacles}=JSON.parse(geometry);
const geometryHash=createHash('sha256').update(geometry).digest('hex');
const distance=([x,z],[u,v])=>Math.hypot(x-u,z-v);

// Would a straight walk to the remembered mouth fit? This tests just that
// segment, without assuming the selected stride followed it or ruling out a detour.
function blockers([x,z],[u,v],bodyRadius){
  const dx=u-x,dz=v-z,length2=dx*dx+dz*dz;
  return obstacles.filter(o=>{
    if(!o.solid)return false;
    const t=length2===0?0:Math.min(1,Math.max(0,((o.x-x)*dx+(o.z-z)*dz)/length2));
    return Math.hypot(x+t*dx-o.x,z+t*dz-o.z)<o.radius+bodyRadius;
  }).map(o=>o.id);
}

function crossings(run,i,house) {
  const wall=part=>obstacles.find(o=>o.solid && o.id==='house:'+house.owner.at(-1).toUpperCase()+':'+part);
  // Same 40-facet walls as village_obstacles/report.cjs.
  const left=wall(4), right=wall(38);
  const door=[(left.x+right.x)/2,(left.z+right.z)/2];
  const halfWidth=distance(door,[left.x,left.z]);
  const side=([x,z])=>(x-door[0])*(door[0]-house.x)+(z-door[1])*(door[1]-house.z);
  const entries=[];
  for(const [sec,frame] of run.resolved.entries()){
    const track=frame.paths[i];
    for(let j=1;j<track.length;j++){
      const p=track[j-1], q=track[j];
      if(side(p)<=0 || side(q)>0)continue;
      const point=p.map((x,k)=>x+(q[k]-x)*side(p)/(side(p)-side(q)));
      if(distance(point,door)+run.conditions.body_radius+Math.max(left.radius,right.radius)<halfWidth)
        entries.push(sec+1);
    }
  }
  return entries;
}

function summarize(run) {
  const {conditions:c,stats,people,trial,resolved}=run;
  assert.equal(c.geometry_sha,geometryHash);
  assert.deepEqual(c.actors,c.house_lesson_actors);
  assert.deepEqual(c.actors,c.house_storage_actors);
  assert.equal(c.actors.length,4);
  assert.equal(new Set(c.actors).size,4);
  assert.equal(trial.length,c.seconds);
  assert.equal(resolved.length,c.seconds);
  assert(stats.dispatches>0 && stats.render>0);
  assert.equal(stats.unloaded,run.receipts.reduce((n,r)=>n+r.amount,0));
  const residents=c.actors.map((actor,i)=>{
    const house=c.houses[actor], person=people[i];
    assert.equal(person.actor,actor);
    assert.equal(house.owner,actor);
    assert.equal(house.storage_owner,actor);
    const {lesson,memory}=run.training[actor];
    if(lesson.status==='complete'){
      assert(lesson.guided && lesson.exit && lesson.practice && memory.passages===2);
      assert.equal(memory.owner,actor);
      assert.equal(memory.house,house.id);
      assert.equal(memory.taught.storage_owner,actor);
      assert(!('entrance' in memory || 'route' in memory));
    }else assert.equal(memory,null);
    const own=row=>row.actor===actor;
    const visits=run.visits.filter(own), storage=run.storage.filter(own);
    const loadedCamp=run.gates.filter(g=>own(g)&&g.at_home);
    const entries=crossings(run,i,house);
    const straight=memory && visits.filter(v=>v.focus).map(v=>{
      const mouth=[house.x+memory.mouth.dx,house.z+memory.mouth.dz];
      return {t:v.t,opening:v.opening,H:v.recall?.H,weight:v.recall?.weight,
        blockedBy:blockers(trial[v.t-1].positions[i],mouth,c.body_radius)};
    });
    // Residents starting with food need not have opened a foraging trip.
    // Count common-camp entries independently from food trips and transfers.
    const plazaEntries=[];
    for(const [sec,frame] of resolved.entries()){
      const track=frame.paths[i];
      if(distance(track[0],c.home)>c.camp_radius && distance(track.at(-1),c.home)<=c.camp_radius)
        plazaEntries.push(sec+1);
    }
    const deposits=run.receipts.filter(own).map(r=>{
      const transfer=storage.find(s=>s.sec+1===r.t && s.action==='deposit');
      assert.equal(transfer.status,'performed');
      assert.equal(transfer.held,0);
      assert.equal(transfer.stored,r.stored_after);
      assert.equal(r.stored_after-r.stored_before,r.amount);
      assert.equal(r.house,house.id);
      const picked=r.refs.filter(Boolean);
      assert(picked.every(id=>person.pickups.some(p=>p.op===id && p.t<r.t)));
      return {t:r.t,amount:r.amount,picked:picked.length,door:entries.findLast(t=>t<=r.t)??null,
        position:r.position,stock:[r.stored_before,r.stored_after]};
    });
    assert.equal(person.unloaded,deposits.reduce((n,d)=>n+d.amount,0));
    assert.equal(person.harvested_unloaded,deposits.reduce((n,d)=>n+d.picked,0));
    return {actor,lesson:lesson.status,adjustedStart:lesson.adjusted_start_distance??null,
      pickups:person.pickups.map(p=>[p.t,p.kind]),
      ate:storage.filter(s=>s.status==='ate').map(s=>s.sec+1),
      plazaEntries,foragingReturns:person.trips.flatMap(t=>t.arrival===null?[]:[[t.arrival,t.load]]),
      firstDeliveryGate:loadedCamp.length?loadedCamp[0].sec:null,
      focus:visits.filter(v=>v.focus).length,openings:visits.filter(v=>v.opening).length,
      recall:visits.filter(v=>v.recall?.weight>0).length,
      straightClear:straight?.filter(s=>!s.blockedBy.length).length??null,
      obstructedOpenings:straight?.filter(s=>s.opening&&s.blockedBy.length)??null,
      entries,deposits,finalPosition:resolved.at(-1).paths[i].at(-1)};
  });
  return {start:run.start,stats,residents};
}

const routeOrder=['off-1','on-1','on-2','off-2'];
const routeRepeatKeys=['trial','resolved','receipts','visits','storage','training','routes','blocked',
  'people','gates','events','approaches'];

function routeReport(){
  const order=routeOrder, repeatKeys=routeRepeatKeys;
  const runs=Object.fromEntries(order.map(name=>[name,JSON.parse(read(name))]));
  const reference=runs['off-1'];
  const {entry_routes,...conditions}=reference.conditions;
  const residents={};
  const trials=order.map(name=>{
    const run=runs[name], setting=name.split('-')[0], enabled=setting==='on';
    assert.equal(run.start,'loaded');
    assert.deepEqual(run.conditions,{...conditions,entry_routes:enabled});
    assert.deepEqual(run.training,reference.training);
    assert(Array.isArray(run.routes) && Array.isArray(run.blocked));
    if(!enabled)assert.equal(run.routes.length,0);
    const summary=summarize(run);
    if(residents[setting]){
      const first=runs[setting+'-1'];
      for(const key of repeatKeys)
        assert.deepEqual(run[key],first[key],name+' diverged in '+key);
    }else{
      residents[setting]=summary.residents.map(({actor,ate,plazaEntries,entries,deposits,focus},i)=>{
        const lastActive=run.trial.findLastIndex(frame=>frame.active[i])+1;
        const steps=run.routes.filter(row=>row.actor===actor);
        const routeBuilt=steps.filter(row=>row.built).map(row=>row.t);
        const routeBlocked=steps.filter(row=>row.status==='blocked').length;
        const blocked=run.blocked.filter(row=>row.actor===actor).length;
        return {actor,ate,plazaEntries,entries,deposits,lastActive,focus,routeBuilt,routeSteps:steps.length,routeBlocked,blocked};
      });
      console.table(residents[setting].map(r=>({setting,actor:r.actor,entries:r.entries.join(','),
        deposits:r.deposits.map(d=>d.t+'s x'+d.amount).join(','),steps:r.routeSteps,blocked:r.blocked})));
    }
    return {name,stats:summary.stats};
  });
  const report={conditions,start:reference.start,order,repeatKeys,trials,residents};
  fs.writeFileSync(path.join(dir,'routes.json'),JSON.stringify(report,null,2)+'\n');
}

function forageResidents(run){
  const summary=summarize(run);
  const {food_scores:kinds,food_reach:reach}=run.conditions;
  function checkChoices(steps){
    const selected=Object.fromEntries(kinds.map(k=>[k,0]));
    let alternatives=0, otherThanCorridor=0;
    for(const step of steps){
      const scores=step.scores.filter(Number.isFinite);
      const score=step.scores[kinds.indexOf(step.kind)];
      assert(Number.isFinite(score) && step.positions>=scores.length);
      assert(step.stop>=0 && step.stop<=reach && step.chance>=0 && step.chance<=1);
      assert(Math.abs(score-(reach*step.chance-step.cost))<1e-10);
      assert(score>=Math.max(...scores)-1e-10);
      assert.equal(step.built,step.kind!=='continue_route');
      selected[step.kind]++;
      if(scores.length>1) alternatives++;
      if(step.kind!=='corridor' && Number.isFinite(step.scores[kinds.indexOf('corridor')])) otherThanCorridor++;
    }
    return {selected,alternatives,otherThanCorridor,
      stopRange:steps.length?[Math.min(...steps.map(s=>s.stop)),Math.max(...steps.map(s=>s.stop))]:null};
  }
  const residents=summary.residents.map((row,i)=>{
    const {actor,pickups,ate,foragingReturns,entries,deposits}=row;
    const own=e=>e.actor===actor;
    const steps=run.foodSteps.filter(own), attempts=run.pickAttempts.filter(own);
    const acquired=attempts.filter(e=>e.status==='picked_up');
    assert.deepEqual(acquired.map(e=>e.t),pickups.map(([t])=>t));
    assert.deepEqual(attempts.map(e=>[e.t,e.status]),
      run.storage.filter(e=>own(e)&&e.action==='pickup').map(e=>[e.sec+1,e.status]));
    // An observer's ref is local to its tracks. A later pickup of the same
    // kind, or one in a new episode, is not evidence for the previous path.
    const afterRoute=acquired.filter(p=>p.episode!=null && p.ref!=null && steps.some(s=>
      s.t<p.t && s.status==='performed' && s.episode===p.episode && s.ref===p.ref)).map(p=>p.t);
    const finalHeld=run.finalHeld[actor];
    assert(Number.isInteger(finalHeld) && finalHeld>=0);
    assert.equal(pickups.length+(run.start==='return'?1:0),
      ate.length+finalHeld+deposits.reduce((n,d)=>n+d.amount,0));
    const lastPick=pickups.at(-1)?.[0];
    // Include the position at collection, then each resolved end of second.
    // Never pass these distances back to the simulated agent.
    const distances=lastPick===undefined ? [] : run.resolved.slice(lastPick-1)
      .map(frame=>distance(frame.paths[i].at(-1),run.conditions.home));
    const afterLastPick=distances.length ? {secondsLeft:distances.length-1,
      campAtPickup:distances[0],nearestCamp:Math.min(...distances),finalCamp:distances.at(-1),
      blocked:run.blocked.filter(e=>own(e)&&e.t>lastPick).length} : null;
    const blockedByAction={};
    for(const e of run.blocked.filter(own)){
      const action=run.trial[e.t-1].actions[i];
      blockedByAction[action]=(blockedByAction[action]??0)+1;
    }
    return {actor,approaches:run.approaches.filter(own).length,
      ...(kinds && steps.length ? {choices:checkChoices(steps)} : {}),
      foodPlans:steps.filter(e=>e.built).length,foodSteps:steps.length,
      foodBlocked:steps.filter(e=>e.status==='blocked').length,attempts:attempts.length,
      pickups,afterRoute,afterLastPick,ate,loadedReturns:foragingReturns.filter(([,load])=>load>0),
      emptyReturns:foragingReturns.filter(([,load])=>load===0).map(([t])=>t),
      entrySteps:run.routes.filter(own).length,entries,deposits,
      blocked:run.blocked.filter(own).length,blockedByAction,finalHeld};
  });
  assert.equal(run.stats.picks,residents.reduce((n,r)=>n+r.pickups.length,0));
  return residents;
}

function forageReport(){
  const repeatKeys=[...routeRepeatKeys,'foodSteps','pickAttempts','finalHeld'];
  const {food_routes,...conditions}=JSON.parse(read('doors-off-1')).conditions;
  assert.equal(conditions.entry_routes,true);
  const trials=[], comparisons=[];
  for(const start of ['doors','return']){
    const first={};
    for(const label of routeOrder){
      const name=start+'-'+label, setting=label.split('-')[0];
      const run=JSON.parse(read(name));
      assert.equal(run.start,start);
      assert.deepEqual(run.conditions,{...conditions,food_routes:setting==='on'});
      if(setting==='off')assert.equal(run.foodSteps.length,0);
      const residents=forageResidents(run);
      trials.push({name,stats:run.stats});
      if(!first[setting]){
        first[setting]={run,residents};
        continue;
      }
      const original=first[setting];
      const differences=repeatKeys.filter(k=>!isDeepStrictEqual(run[k],original.run[k]));
      comparisons.push({start,setting,differences,residents:original.residents,
        ...(differences.length?{repeatResidents:residents}:{})});
      console.log(start,setting,differences.length?'Changed on repeat: '+differences.join(', '):'Repeat matched');
      console.table(original.residents.map(r=>({actor:r.actor,approaches:r.approaches,
        plans:r.foodPlans,steps:r.foodSteps,picks:r.pickups.length,afterRoute:r.afterRoute.length,
        loaded:r.loadedReturns.length,empty:r.emptyReturns.length,entries:r.entries.length,
        stored:r.deposits.reduce((n,d)=>n+d.picked,0),blocked:r.blocked,held:r.finalHeld})));
    }
    assert.deepEqual(first.off.run.training,first.on.run.training);
    assert.deepEqual(first.off.run.trial[0].positions,first.on.run.trial[0].positions);
  }
  fs.writeFileSync(path.join(dir,'forage-routes.json'),
    JSON.stringify({conditions,repeatKeys,trials,comparisons},null,2)+'\n');
}

if(mode==='--forage-routes')return forageReport();
if(mode==='--routes')return routeReport();
const runs=['doors','return','loaded'].map(start=>JSON.parse(read(start)));
const conditions=runs[0].conditions;
for(const run of runs)assert.deepEqual(run.conditions,conditions);
const trials=runs.map(summarize);
const follow=JSON.parse(read('return-follow'));
assert.equal(follow.start,'return');
assert.deepEqual({...follow.conditions,seconds:conditions.seconds},conditions);
assert.deepEqual(follow.training,runs[1].training);
for(const key of ['trial','resolved'])
  assert.deepEqual(follow[key].slice(0,conditions.seconds),runs[1][key]);
for(const key of ['visits','storage','receipts','gates'])
  assert.deepEqual(follow[key].filter(row=>(row.t??row.sec+1)<=conditions.seconds),runs[1][key]);
const extension=summarize(follow);
for(const trial of trials)console.table(trial.residents.map(r=>({start:trial.start,actor:r.actor,
  lesson:r.lesson,picks:r.pickups.length,focus:r.focus,recall:r.recall,
  entries:r.entries.join(','),deposits:r.deposits.map(d=>d.t+'s x'+d.amount).join(',')})));
fs.writeFileSync(path.join(dir,'houses.json'),JSON.stringify({conditions,trials,extension},null,2)+'\n');
