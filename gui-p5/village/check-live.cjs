// node gui-p5/village/check-live.cjs outputs/.../live-run [reference/gpu.json]
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const assert=require('node:assert/strict');
const {extractObstacles}=require('./extract-outing.cjs');
const read=name=>fs.readFileSync(path.join(__dirname,name+'.js'),'utf8');
const {villageFeed,villageTrack,villagePose,villageCue}=vm.runInNewContext(
  ['layout','recording','live'].map(read).join('\n')+
    '\n({villageFeed,villageTrack,villagePose,villageCue})');
const sample={seconds:1,layout:undefined};
const partial=villageFeed(sample);
assert.throws(()=>partial.append({sec:1}),/Unexpected/);
assert.throws(()=>partial.append({done:true,seconds:1}),/Incomplete/);
assert.equal(partial.done,false);
console.log('PASS missing tick and premature completion');
if(process.argv[2]){
  const load=file=>fs.readFileSync(path.join(process.argv[2],file),'utf8');
  const raw=JSON.parse(load('gpu.json'));
  const day=extractObstacles(raw);
  const [first,...lines]=load('live.ndjson').trimEnd().split('\n');
  const feed=villageFeed(JSON.parse(first));
  assert.equal(lines.length,raw.seconds+1);
  const trace=villageTrack(day.frames,day.finalPositions);
  for(const [t,line] of lines.entries()){
    const row=JSON.parse(line);
    feed.append(row);
    if(row.done)break;
    const {sec,positions,actions,active,sight,times,paths}=row;
    assert.equal(sec,t);
    const frame={sec,positions,actions,active,sight};
    if(row.gaze)frame.gaze=feed.recording.frames[t].gaze;
    assert.deepEqual(frame,raw.trial[t]);
    assert.deepEqual(times,raw.resolved[t].times);
    assert.deepEqual(paths,raw.resolved[t].paths);
    assert.equal(feed.track.length,t+2);
    for(const [i,part] of feed.track[t].entries()){
      const point=villagePose(part,.5),expected=villagePose(trace[t][i],.5);
      for(const key of ['x','z','angle','action','active'])assert.equal(point[key],expected[key]);
      assert.equal(villageCue(feed.recording.people[i],sec)?.icon,villageCue(day.people[i],sec)?.icon);
    }
  }
  assert.ok(feed.done);
  if(raw.trial[0].gaze){
    const exposures=JSON.parse(load('gpu-views.json'));
    const expected=new Set(exposures.map(({a,sec})=>a+'/'+sec));
    let count=0;
    for(const [index,{actor}] of day.people.entries()){
      const foot=[];
      for(const {sec,gaze} of raw.trial){
        assert.equal(gaze.length,day.people.length);
        const look=gaze[index];
        assert.equal(look!==null,expected.has(actor+'/'+sec));
        if(!look)continue;
        count++;
        for(const sample of look.foot?[look,look.foot]:[look]){
          assert.ok(Number.isFinite(sample.yaw)&&Number.isFinite(sample.down)&&sample.width>0);
        }
        if(look.foot)foot.push(sec);
        if(look.pursuit){
          const {east,north,ref,episode,down,neck}=look.pursuit;
          assert.ok([east,north,down].every(Number.isFinite)&&Math.hypot(east,north)>0);
          assert.ok(Number.isInteger(ref)&&Number.isInteger(episode));
          if(neck!=null)assert.ok(Math.abs(neck)<=90);
        }
        if(look.recheck){
          const prior=raw.trial[sec-1]?.gaze?.[index]?.pursuit;
          assert.ok(prior&&prior.ref===look.recheck.ref);
          assert.equal(typeof look.recheck.hit,'boolean');
          if(!look.recheck.hit)assert.notEqual(look.pursuit?.ref,look.recheck.ref);
        }
        if(look.steering){
          assert.ok(Number.isFinite(look.pursuit?.neck));
          assert.ok(['walk','run'].includes(raw.trial[sec].actions[index]));
          assert.equal(look.steering.applied,Number.isFinite(look.steering.angle));
        }
      }
      assert.deepEqual(foot,raw.acorn.actors[actor].inspections.map(look=>look.sec));
    }
    assert.equal(count,exposures.length);
    console.log('PASS camera and foot observations, including missing ticks',count);
  }
  assert.equal(feed.recording.geometry_sha,day.geometry_sha);
  const plain=data=>JSON.parse(JSON.stringify(data));
  assert.deepEqual(plain(feed.recording.layout),day.layout);
  assert.deepEqual(plain(feed.recording.cognition),day.cognition);
  assert.deepEqual(plain(feed.recording.finalPositions),day.finalPositions);
  for(const [i,p] of day.people.entries()){
    for(const key of ['pickups','deposits','approaches'])
      assert.deepEqual(plain(feed.recording.people[i][key]),p[key]??[]);
  }
  console.log('PASS live frames, motion, states, cues, receipts and final positions',raw.seconds);
  if(process.argv[3]){
    const prior=JSON.parse(fs.readFileSync(process.argv[3],'utf8'));
    if(!prior.trial.some(frame=>frame.gaze) && raw.trial[0].gaze){
      for(const frame of raw.trial)delete frame.gaze;
      console.log('Previous recording has no gaze. Comparing shared fields only.');
    }
    for(const sample of [prior,raw]){
      delete sample.acorn.lesson_seconds;
      delete sample.acorn.foot_seconds;
    }
    assert.deepEqual(raw,prior);
    console.log('PASS previous GPU output except training and close-up timings');
  }
}
