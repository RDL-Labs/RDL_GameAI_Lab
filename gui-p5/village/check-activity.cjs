// node gui-p5/village/check-activity.cjs [outputs/village-rgbd/raised/acorn-day2/gpu.json]
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const {extractObstacles}=require('./extract-outing.cjs');
const read=name=>fs.readFileSync(path.join(__dirname,name+'.js'),'utf8');
const {villageActivities,villageActivity,villageOuting,villageInterior,villageHighlights,villageCue}=
  vm.runInNewContext(['layout','recording','outing-data','highlights'].map(read).join('\n')+
    '\n({villageActivities,villageActivity,villageOuting,villageInterior,villageHighlights,villageCue})');

const short=villageActivities(villageOuting);
assert.equal(villageActivity(short,1,20.5).state,null);
assert.equal(villageActivity(short,1,20.5).gesture.success,true);
assert.equal(villageActivity(short,1,600).gesture,null);
assert.ok(villageHighlights(villageOuting,short).every(s=>s.view==='reach'));
assert.ok(villageInterior(2.8,-4,{x:2,z:-4}));
assert.ok(!villageInterior(3.2,-4,{x:2,z:-4})); // doorstep
assert.equal(villageCue(villageOuting.people[1],20.5),null); // receipt alone gives no cue
const observer={approaches:[
  {sec:333,appearance:'brown_capped_ovoid'},
  {sec:334,appearance:'red_berry_cluster'},
  {sec:336,appearance:'red_round_fruit'},
  {sec:338,appearance:'ridged_shell'},
  {sec:340,appearance:'unclear'}
]};
const icon=t=>villageCue(observer,t)?.icon;
assert.equal(icon(332.99),undefined);
assert.equal(icon(333),'！');
assert.equal(icon(333.45),'ドングリ');
assert.equal(icon(334),'！'); // new target replaces a still-visible icon
assert.equal(icon(334.8),'木苺');
assert.equal(icon(335.65),undefined);
assert.equal(icon(336.8),'果実');
assert.equal(icon(338.8),'貝');
assert.equal(icon(340),'！');
assert.equal(icon(340.8),undefined);
assert.equal(icon(333.7),'ドングリ'); // rewind with no pickup recorded

const sample={frames:['pickup','pickup','deposit','pickup','deposit'].map(action=>({actions:[action]})),
  people:[{actor:'a',pickups:[{op:'a',kind:'貝',t:1},{op:'b',kind:'果実',t:2}],
    deposits:[{t:3,refs:['a','b']}],failures:[{sec:3,end:4}]}],
  cognition:{a:[{sec:0,state:'seeing'},{sec:4,state:'sleeping'}]}};
const index=villageActivities(sample);
const at=t=>villageActivity(index,0,t);
assert.equal(at(1).gesture.phase,0);
assert.equal(at(1).gesture.item,'果実');
assert.equal(at(2.9).gesture.item,null); // mixed cargo
assert.equal(at(2.9).gesture.success,true);
assert.equal(at(3.5).gesture.success,false);
assert.equal(at(4).gesture.success,null); // no receipt or explicit status
assert.equal(at(5).gesture,null);
assert.equal(at(5).state,'sleeping');
assert.equal(at(.75).state,'seeing');
assert.equal(at(.75).gesture.item,'貝');
assert.equal(at(.75).gesture.phase,.75);
console.log('PASS short recording, reverse seeks, mixed deposits and incomplete evidence');

if(process.argv[2]){
  const raw=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
  const day=extractObstacles(raw);
  const before=JSON.stringify(day);
  const activities=villageActivities(day);
  const shots=villageHighlights(day,activities);
  for(const {start,end,cover,i,view,discovery} of shots){
    assert.ok(0<=start && start<=cover && cover<end && end<=day.frames.length);
    if(view==='reach')assert.equal(villageActivity(activities,i,end-.6).gesture.success,true);
    if(discovery)assert.equal(villageCue(day.people[i],start).icon,'！');
    if(view==='village'||view==='night'){
      for(const j of activities.keys())
        assert.equal(villageActivity(activities,j,cover).state,view==='night'?'sleeping':'house_pause');
    }
  }
  console.log('Tracked shots:',shots.map(s=>s.view+'@'+s.cover).join(', '));
  for(const [i,{actor,pickups,deposits}] of raw.people.entries()){
    const entries=(raw.approaches??[]).filter(e=>e.actor===actor);
    assert.deepEqual(day.people[i].approaches??[],entries.map(({actor,...e})=>e));
    for(const {sec} of entries)assert.equal(villageCue(day.people[i],sec).icon,'！');
    const history=raw.cognition[actor];
    const records=raw.storage.filter(s=>s.actor===actor);
    for(let t=raw.seconds;t>=0;t--){
      const {state,gesture}=villageActivity(activities,i,t===raw.seconds?t:t+.5);
      assert.equal(state,history.findLast(change=>change.sec<=t).state);
      const action=raw.trial[t]?.actions[i];
      if(action!=='pickup' && action!=='deposit'){assert.equal(gesture,null);continue;}
      const event=records.find(s=>s.sec===t);
      const receipt=(action==='pickup'?pickups:deposits).find(s=>s.t===t+1);
      assert.equal(gesture.phase,.5);
      assert.equal(gesture.success,!!receipt);
      assert.equal(gesture.success,event.status==='picked_up'||event.status==='performed');
      if(action==='pickup')assert.equal(gesture.item,receipt?.kind??null);
    }
  }
  assert.equal(JSON.stringify(day),before);
  console.log('PASS replayed all '+raw.seconds+' seconds backwards, four cognition traces and storage events');
}
