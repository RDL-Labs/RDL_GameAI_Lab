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
    assert.deepEqual({sec,positions,actions,active,sight},raw.trial[t]);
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
    for(const sample of [prior,raw]){
      delete sample.acorn.lesson_seconds;
      delete sample.acorn.foot_seconds;
    }
    assert.deepEqual(raw,prior);
    console.log('PASS previous GPU output except training and close-up timings');
  }
}
