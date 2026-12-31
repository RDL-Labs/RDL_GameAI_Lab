// Recheck swept paths and actual sight records outside Julia. No choices
// are simulated here. A blocked probe is a direction sample, not a collision.
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const sha = data => require('node:crypto').createHash('sha256').update(data).digest('hex');
const dir = path.resolve(__dirname,'../../../outputs/village-obstacles');
const read = name => fs.readFileSync(path.join(dir,name),'utf8');
const gui = path.resolve(__dirname,'../../../gui-p5/village');
const {extract,extractObstacles} = require(path.join(gui,'extract-outing.cjs'));
const {villageEncounters,villageOuting,inView} = vm.runInNewContext(
  ['district','outskirts','recording','outing-data'].map(name=>fs.readFileSync(path.join(gui,name+'.js'),'utf8')).join('\n')+
  `\n({villageEncounters,villageOuting,inView(p){
    const [x,z]=villagePoint(p),b=villageBounds;
    return x>=b.west&&x<=b.east&&z>=b.north&&z<=b.south&&z>shoreAt(x);
  }})`);
const baseline = JSON.parse(read('baseline.json')), walls = JSON.parse(read('walls.json')),
  connected = JSON.parse(read('connected.json'));
assert.deepEqual(extract(baseline),JSON.parse(JSON.stringify(villageOuting)));
for(const trial of [walls,connected]){
  extractObstacles(trial);
  assert.deepEqual(trial.trial[0].positions,baseline.trial[0].positions);
  assert.equal(trial.geometry_sha,sha(read('geometry.json')));
}
const {obstacles} = JSON.parse(read('geometry.json'));
const residents = baseline.people.map(p=>p.actor);
const count = (xs,key) => {
  const totals = {};
  for (const x of xs) totals[x[key]]=(totals[x[key]]||0)+1;
  return totals;
};
function hit([x,z],[u,v],circle,margin) {
  const dx=u-x,dz=v-z, length=dx*dx+dz*dz;
  const t=length ? Math.max(0,Math.min(1,((circle.x-x)*dx+(circle.z-z)*dz)/length)) : 0;
  return Math.hypot(x+t*dx-circle.x,z+t*dz-circle.z)<=circle.radius+margin;
}
function summarize(name,raw) {
  const views=JSON.parse(read(name+'-views.json'));
  const passed=[],crossed=[],hidden=[],probes=[],food=[],home=[],added=[],overrides=[];
  const current=raw!==baseline;
  const tall=obstacles.filter(o=>o.solid && o.height>=eye && o.kind!=='fire');
  const decisions=new Set();
  for(const row of views){
    const {actor,sec,p}=row,frame=raw.trial[sec],k=residents.indexOf(actor);
    assert.deepEqual(frame.positions[k],p);
    assert(frame.active[k]);
    decisions.add(sec+'-'+actor);
    for (const probe of row.probes) if(probe.old&&!probe.clear) probes.push({actor,sec,angle:probe.angle});
    for (const id of row.before) if(!row.seen.includes(id)){
      const q=frame.positions[residents.indexOf(id)];
      const occluder=tall.find(o=>hit(p,q,o,0));
      assert(occluder);
      hidden.push({actor,sec,other:id,part:occluder.id});
    }
    for(const id of row.seen){
      const q=frame.positions[residents.indexOf(id)];
      if(current) assert(!tall.some(o=>hit(p,q,o,0)));
      if(!row.before.includes(id)) added.push({actor,sec,other:id});
    }
    if(row.prior_home&&!row.home) home.push({actor,sec});
    for(const ref of row.prior_food) if(!row.food.includes(ref)) food.push({actor,sec,ref});
    if(current && row.q && !row.clear && row.prior) {
      const wall=obstacles.find(o=>o.kind==='house' && hit(p,row.q,o,margin));
      if(wall) overrides.push({actor,sec,method:row.method,part:wall.id,prior_clear:row.prior_clear});
    }
  }
  assert.equal(decisions.size,views.length);
  assert.equal(views.length,raw.trial.reduce((n,f)=>n+f.active.filter(Boolean).length,0));
  if(!current) assert.equal(hidden.length+probes.length+home.length+food.length+added.length,0);
  const people=raw.people.map(({actor,trips,pickups,unloaded,deposits},index)=>{
    let distance=0,walk=0,stalled=0,climbs=0,finalStall=0;
    for(const [sec,step] of raw.resolved.entries()){
      const points=step.paths[index],action=raw.trial[sec].actions[index];
      assert(points.every(inView),'outside display '+actor+' '+sec);
      distance+=step.travel[index];
      finalStall=action==='walk'&&!step.travel[index] ? finalStall+1 : 0;
      if(action==='walk'||action==='run'){
        walk++;
        if(!step.travel[index]) stalled++;
      }
      if(action==='climb' && step.travel[index])climbs++;
      const parts=new Set();
      for(let i=1;i<points.length;i++){
        const a=points[i-1],b=points[i];
        if(current) assert(!obstacles.some(o=>o.solid && hit(b,b,o,margin)),actor+' landing '+sec);
        if(a[0]===b[0]&&a[1]===b[1])continue;
        for(const o of obstacles){
          if(!o.solid||!hit(a,b,o,margin))continue;
          if(current){
            assert(action==='climb'&&o.kind!=='fire'&&o.height<eye,actor+' '+action+' '+sec+' '+o.id);
          }
          parts.add(o.kind);
        }
      }
      if(parts.size) (action==='climb'?passed:crossed).push({actor,sec,parts:[...parts]});
    }
    const nearWall=overrides.filter(o=>o.actor===actor && o.sec>=raw.seconds-finalStall);
    const homeWalks=views.filter(r=>r.actor===actor && r.method==='personal_house_return');
    const unloadedAt=deposits.at(-1)?.t;
    const after=unloadedAt==null?[]:raw.resolved.slice(unloadedAt);
    const firstInactive=raw.trial.find(f=>f.sec>=unloadedAt && f.actions[index]==='inactive');
    return {actor,walk,stalled,climbs,distanceLW:+distance.toFixed(2),trips,pickups:count(pickups,'kind'),unloaded,
      unloadedAt,afterUnloadLW:unloadedAt==null?null:+after.reduce((d,f)=>d+f.travel[index],0).toFixed(2),
      firstInactiveAfterUnload:firstInactive?.sec,finalPosition:raw.resolved.at(-1).paths[index].at(-1),
      homeWalks:homeWalks.length,blockedHomeWalks:homeWalks.filter(r=>!r.clear).length,
      finalStall,overridesIntoWall:nearWall.length,previouslyClear:nearWall.filter(x=>x.prior_clear).length,
      firstOverride:nearWall[0]};
  });
  return {people,meetings:villageEncounters(raw.trial),impacts:raw.resolved.reduce((n,f)=>n+f.impacts.length,0),
    travel:{crossed:crossed.length,byPart:count(crossed.flatMap(t=>t.parts.map(kind=>({kind}))),'kind'),
      firstLog:crossed.filter(t=>t.parts.includes('log')).sort((a,b)=>a.sec-b.sec)[0],passed},
    sight:{active:views.length,probes:views.reduce((n,r)=>n+r.probes.length,0),blocked:probes.length,
      hiddenPeers:hidden.length,firstHidden:hidden[0],additionalPeers:added.length,
      hiddenHome:home.length,foodOutOfView:food.length}};
}
const {margin,eye,geometry_sha,source_sha}=JSON.parse(read('parameters.json'));
assert.equal(geometry_sha,connected.geometry_sha);
assert.equal(source_sha,connected.source_sha);
const report={source_sha:connected.source_sha,geometry_sha:connected.geometry_sha,
  seed:connected.seed,seconds:connected.seconds,mode:connected.mode,margin,eye,
  parts:count(obstacles,'kind'),baseline:summarize('baseline',baseline),walls:summarize('walls',walls),
  connected:summarize('connected',connected)};
const json=JSON.stringify(report,null,2)+'\n';
const reportFile=path.join(__dirname,'comparison.json');
if(process.argv.includes('--check'))assert.equal(fs.readFileSync(reportFile,'utf8').replaceAll('\r\n','\n'),json);
else fs.writeFileSync(reportFile,json);
console.log('PASS same initial poses, baseline replay, movement, visibility, results');

if(['--entry','--lesson','--house-store'].some(flag=>process.argv.includes(flag))){
  const compare=name=>{
    const raw=JSON.parse(read(name+'.json'));
    const views=JSON.parse(read(name+'-views.json'));
    for(const key of ['seed','mode','source_sha','geometry_sha','seconds'])
      assert.equal(raw[key],connected[key]);
    assert.deepEqual(raw.trial[0].positions,connected.trial[0].positions);
    extractObstacles(raw);
    const audit=summarize(name,raw);
    assert.equal(audit.travel.crossed,0);
    const focus=views.filter(o=>o.entry);
    for(const {method,entry:e,actor} of focus){
      assert.equal(method,'personal_house_return');
      assert(e.distance<=2.6 && e.rays===73);
      if(name==='entry-a')assert.equal(actor,'npc_a');
      if(e.opening){
        assert.equal(e.rho,'fine');
        assert.equal(e.heading,e.opening.angle);
        assert.equal(e.final,e.heading+e.turn);
      }
    }
    const firstChange=raw.resolved.findIndex((s,i)=>
      JSON.stringify(s.paths[0])!==JSON.stringify(connected.resolved[i].paths[0]));
    if(name==='entry-a'){
      assert(focus.length>0);
      const t=focus[0].sec;
      assert.deepEqual(raw.trial.slice(0,t+1),connected.trial.slice(0,t+1));
      assert.deepEqual(raw.resolved.slice(0,t),connected.resolved.slice(0,t));
      assert.deepEqual(raw.people[0].deposits,connected.people[0].deposits);
    }
    const people=audit.people.map(({actor,unloadedAt,unloaded,homeWalks,afterUnloadLW},i)=>{
      const part=n=>obstacles.find(o=>o.id==='house:'+actor.at(-1).toUpperCase()+':'+n);
      const x=(part(4).x+part(24).x)/2,z=(part(4).z+part(24).z)/2;
      const entry=focus.filter(o=>o.actor===actor);
      const start=name==='store-a' && actor==='npc_a'
        ? raw.people[i].trips.find(t=>t.load>0).arrival : unloadedAt??raw.seconds;
      const at=raw.resolved.findIndex((step,t)=>{
        const [u,v]=step.paths[i].at(-1);
        return t>=start && Math.hypot(u-x,v-z)<=.48+1e-8;
      });
      return {actor,unloadedAt,unloaded,homeWalks,afterUnloadLW,arrival:at<0?null:at+1,
        focus:entry.length,approaches:entry.filter(o=>o.entry.opening).length};
    });
    return {firstChangeA:firstChange<0?null:firstChange,people,impacts:audit.impacts,
      crossed:audit.travel.crossed,steps:focus.map(({actor,sec,entry,clear})=>({actor,sec,...entry,clear}))};
  };
  function auditDoor(trial,start,arrival,training) {
    // Geometry is available only to this offline audit. Check the actual
    // path crossed between the two ends of A's wall on its way inside.
    const {house,door,wall}=require('./house_a_geometry.cjs');
    const {dx,dz}=training.memory.mouth;
    const midpointErrorLW=Math.hypot(house[0]+dx-door[0],house[1]+dz-door[1]);
    const jamb=wall(4);
    const halfWidth=Math.hypot(jamb.x-door[0],jamb.z-door[1]);
    const side=([x,z])=>(x-door[0])*(door[0]-house[0])+(z-door[1])*(door[1]-house[1]);
    const crossings=[];
    for(let sec=start;sec<arrival;sec++){
      const path=trial.resolved[sec].paths[0];
      for(let k=1;k<path.length;k++){
        const p=path[k-1],q=path[k];
        if(side(p)<=0 || side(q)>0)continue;
        const fraction=side(p)/(side(p)-side(q));
        const [x,z]=p.map((v,i)=>v+fraction*(q[i]-v));
        const offsetLW=Math.hypot(x-door[0],z-door[1]);
        if(offsetLW+margin+jamb.radius<halfWidth)crossings.push({sec,offsetLW});
      }
    }
    assert.equal(crossings.length,1);
    return {midpointErrorLW,entrance:crossings[0]};
  }
  if(process.argv.includes('--lesson')){
    const {training,...trial}=JSON.parse(read('lesson-a.json'));
    const reference=JSON.parse(read('entry-a.json'));
    // No divergence in the recorded four-person movement of this fixture.
    // Score/recall changes live in the separate observation log.
    assert.deepEqual(trial,reference);
    assert.equal(training.lesson.status,'complete');
    assert.equal(training.memory.owner,'npc_a');
    assert.equal(training.memory.passages,2);
    const after=compare('lesson-a'), before=compare('entry-a');
    assert.deepEqual(after.people,before.people);
    const resident=after.people[0];
    assert.equal(trial.trial[resident.arrival].actions[0],'rest');
    assert(trial.trial.slice(resident.arrival+1).every(f=>f.actions[0]==='inactive'));
    const withoutScores=rows=>rows.map(({entry,...r})=>{
      if(!entry)return r;
      const {score,recall,...other}=entry;
      return {...r,entry:other};
    });
    assert.deepEqual(withoutScores(JSON.parse(read('lesson-a-views.json'))),
      withoutScores(JSON.parse(read('entry-a-views.json'))));
    const observations=after.steps.map((step,i)=>{
      const {actor,sec,recall,score,opening,final}=step;
      assert.equal(actor,'npc_a');
      const observationOnly=before.steps[i].score;
      if(opening){
        assert(recall.weight>0 && recall.H===0);
        assert.notEqual(score,observationOnly);
      }
      return {sec,openingAim:opening?.aim??null,recall,observationOnly,score,final};
    });
    assert.equal(observations.filter(step=>step.recall).length,3);
    const door=auditDoor(trial,resident.unloadedAt,resident.arrival,training);
    const summary={source_sha,geometry_sha,seed:trial.seed,seconds:trial.seconds,
      training,resident,obstacleCrossings:after.crossed,...door,observations};
    const file=path.join(__dirname,'lesson_comparison.json');
    const encoded=JSON.stringify(summary,null,2)+'\n';
    if(process.argv.includes('--check'))assert.equal(fs.readFileSync(file,'utf8').replaceAll('\r\n','\n'),encoded);
    else fs.writeFileSync(file,encoded);
    console.log('PASS guided and independent entries, live recall, matched control trajectory and arrival');
  }
  if(process.argv.includes('--house-store')){
    const raw=JSON.parse(read('store-a.json')), control=JSON.parse(read('lesson-a.json'));
    const before=compare('lesson-a').people[0], after=compare('store-a');
    const resident=after.people[0], a=raw.people[0], original=control.people[0];
    assert.equal(a.actor,'npc_a');
    assert.deepEqual(raw.training,control.training);
    assert.deepEqual(a.pickups,original.pickups);
    const trip=original.trips.find(t=>t.load>0);
    const camp=trip.arrival;
    assert.deepEqual(a.trips.find(t=>t.load>0),trip);
    assert.deepEqual(raw.trial.slice(0,camp),control.trial.slice(0,camp));
    assert.deepEqual(raw.resolved.slice(0,camp),control.resolved.slice(0,camp));
    assert.deepEqual(raw.trial[camp].positions,control.trial[camp].positions);
    assert.equal(a.deposits.length,1);
    const [{t,refs}]=a.deposits;
    assert.equal(t,resident.unloadedAt);
    assert.equal(t,resident.arrival+1);
    assert.equal(resident.unloaded,trip.load);
    assert.deepEqual(refs,original.deposits[0].refs);
    const cargo=refs.map(ref=>a.pickups.find(p=>p.op===ref));
    assert.equal(cargo.length,trip.load);
    assert(cargo.every(p=>p.kind==='木苺'));
    const {midpointErrorLW,entrance}=auditDoor(raw,camp,resident.arrival,raw.training);
    const recalled=after.steps.filter(s=>s.actor===a.actor && s.sec>=camp && s.sec<=entrance.sec && s.recall?.weight>0);
    assert(recalled.length>0);
    const rows=raw.storage.filter(o=>o.actor===a.actor && o.sec>=camp && o.sec<t);
    const load=rows[0], end=rows.at(-1), start=rows.at(-2);
    const dispatch=raw.delivery_gates[0], arrival=raw.delivery_gates.at(-1);
    assert(dispatch.sec===camp && dispatch.at_home && !dispatch.at_store);
    assert(dispatch.wake && !dispatch.pending && !dispatch.interrupted && !dispatch.busy);
    assert(arrival.sec===resident.arrival && arrival.at_store && !arrival.at_home);
    assert.equal(rows.length,2*(t-camp));
    assert.equal(load.sec,camp);
    assert.deepEqual(load.position,raw.trial[camp].positions[0]);
    for(const r of rows.slice(0,-1)){
      assert.deepEqual(r.sources,refs);
      assert.equal(r.held,trip.load);
      assert.equal(r.stored,load.stored);
      assert(!r.closed && r.delivered===0);
    }
    assert.equal(start.stage,'before');
    assert.equal(start.sec,resident.arrival);
    assert.equal(end.stage,'after');
    assert.equal(end.status,'performed');
    assert.equal(end.method,'personal_house_deposit');
    assert.equal(end.held,0);
    assert.deepEqual(end.sources,[]);
    assert.equal(end.stored-start.stored,trip.load);
    assert.deepEqual(end.unload,{actor:a.actor,us:t*1e6,kind:'unload',position:end.position,amount:trip.load});
    assert.deepEqual(end.position,raw.resolved[entrance.sec].paths[0].at(-1));
    assert(!end.receipt.shared && end.receipt.us===start.sec*1e6);
    assert.deepEqual(end.by_kind.map((v,i)=>v-start.by_kind[i]),end.receipt.by_kind);
    assert(end.closed && end.delivered===trip.load);
    assert.equal(raw.trial[t].actions[0],'rest');
    assert(raw.trial.slice(t+1).every(f=>f.actions[0]==='inactive'));
    const {house}=require('./house_a_geometry.cjs');
    const distanceLW=Math.hypot(...house.map((v,i)=>v-end.position[i]));
    assert(distanceLW<=.48+1e-8);
    const summary={source_sha,geometry_sha,seed:raw.seed,seconds:raw.seconds,
      actor:a.actor,trip,campPosition:load.position,cargo,before,resident,
      obstacleCrossings:after.crossed,midpointErrorLW,entrance,distanceLW,
      recall:recalled.map(({sec,recall})=>({sec,...recall})),dispatch,arrival,start,end};
    const file=path.join(__dirname,'storage_comparison.json');
    const encoded=JSON.stringify(summary,null,2)+'\n';
    if(process.argv.includes('--check'))assert.equal(fs.readFileSync(file,'utf8').replaceAll('\r\n','\n'),encoded);
    else fs.writeFileSync(file,encoded);
    console.log('PASS matched return, doorway, cargo continuity, indoor deposit, inventory and daily goal');
  }
  if(process.argv.includes('--entry')){
    const result={source_sha,geometry_sha,seed:connected.seed,seconds:connected.seconds,
      before:compare('connected'),onlyA:compare('entry-a'),all:compare('entry')};
    const output=path.join(__dirname,'entry_comparison.json');
    const data=JSON.stringify(result,null,2)+'\n';
    if(process.argv.includes('--check'))assert.equal(fs.readFileSync(output,'utf8').replaceAll('\r\n','\n'),data);
    else fs.writeFileSync(output,data);
    console.log('PASS focus, pre-approach replay, executed paths and arrivals');
  }
}
