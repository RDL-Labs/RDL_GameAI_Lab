// No graphics device needed. Test playback direction, occlusion and restoration.
const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const T=require('./vendor/three.min.js');
const source=['perspective','huts','recording','live','layout'].map(name=>fs.readFileSync(path.join(__dirname,name+'.js'),'utf8')).join('\n');
const {villageViewpoint,villageFollowHead,villageFeed,villagePose}=vm.runInNewContext(
  source+'\n({villageViewpoint,villageFollowHead,villageFeed,villagePose})');
const frames=[{gaze:[{yaw:170,down:17,width:64,foot:{yaw:90,down:52,width:128}},null]},
              {gaze:[{yaw:-170,down:17,width:64},null]}];
const angle=t=>villageViewpoint(frames,0,t,0,false).yaw;
assert.equal(angle(0),170);
assert.ok(Math.abs(angle(.825)-180)<1e-8);
assert.equal(angle(1),-170);
assert.equal(angle(1.95),-170);
assert.equal(villageViewpoint(frames,1,0,0,false),null);
assert.equal(villageViewpoint(frames,0,2,0,true),null);
assert.equal(villageViewpoint(frames,0,0,0,true).down,52);
assert.equal(villageViewpoint(frames,0,1,0,true).down,17);
assert.equal(villageViewpoint([{}],0,0,Math.PI,true).estimated,true);
assert.equal(villageViewpoint([{}],0,0,Math.PI/2,true).yaw,90);

// Approach a visible aim off the walking axis. A contact stops travel
// halfway through the tick. A turn on the next tick cannot move this aim.
const feed=villageFeed({seconds:2});
const origin=[3,5],end=[4,5];
const people=sample=>Array(4).fill(sample);
const pursuit={ref:0,episode:1,east:1,north:1,down:45};
const trigger={...frames[0].gaze[0],pursuit};
const entry={sec:0,positions:people(origin),times:[0,.5,1],paths:people([origin,end,end]),
  gaze:[trigger,null,null,null],actions:people('walk'),active:people(true),states:people('seeing'),
  sight:[],approaches:[],pickups:[],deposits:[]};
feed.append(entry);
const follow=(t,foot=false)=>villageViewpoint(feed.recording.frames,0,t,0,foot,
  villagePose(feed.track[Math.floor(t)][0],t%1));
assert.equal(follow(0).yaw,45);
assert.equal(follow(0).down,45);
assert.equal(follow(.5).yaw,0);
assert.ok(Math.abs(follow(.5).down-Math.atan(Math.sqrt(2))*180/Math.PI)<1e-8);
assert.equal(follow(.2,true).foot,true);
assert.equal(villageViewpoint(feed.recording.frames,0,.2,0,false,null).yaw,170);
const before=follow(.95);
feed.append({...entry,sec:1,positions:people(end),paths:people([end,end,end]),gaze:frames[1].gaze});
assert.deepEqual(before,follow(.95));
assert.equal(follow(1).yaw,-170);
assert.equal(follow(0).yaw,45);
const below=villageViewpoint(feed.recording.frames,0,.9,0,false,{x:8,z:0});
assert.equal(below.yaw,45);
assert.equal(below.down,90);
console.log('PASS observed aim, motion up to contact, pitch, foot override, toggle, release and rewind');

// Neck is measured relative to the exposure, not the turned mesh. Use a
// real transform hierarchy to check what direction the eyes end up facing.
const root=new T.Group(),body=new T.Group(),head=new T.Group();
root.add(body);body.add(head);
const avatar={root,rig:{body,head}};
root.position.set(6,0,2);
root.rotation.y=Math.PI; // north
const measured={yaw:15,pursuit:{...pursuit,neck:30}};
villageFollowHead(measured,origin,avatar);
const facing=()=>head.getWorldDirection(new T.Vector3());
assert.ok(facing().distanceTo(new T.Vector3(.5,-Math.SQRT1_2,-.5))<1e-8);
assert.equal(root.rotation.y,Math.PI);
assert.equal(body.rotation.y,0);
root.rotation.y=Math.PI/2; // travelling east, same aim now on the left
villageFollowHead(measured,origin,avatar);
assert.ok(head.rotation.y>0 && facing().distanceTo(new T.Vector3(.5,-Math.SQRT1_2,-.5))<1e-8);
root.position.x=8;
villageFollowHead(measured,origin,avatar);
assert.ok(Math.abs(facing().x)<1e-8 && facing().z<0);
root.rotation.y=-Math.PI/4;
villageFollowHead(measured,origin,avatar);
assert.ok(Math.abs(head.rotation.y)===Math.PI/2 && Math.abs(head.rotation.x)<=Math.PI/4);
head.rotation.set(.1,.2,.3,'XYZ');
villageFollowHead(frames[0].gaze[0],origin,avatar);
assert.deepEqual(head.rotation.toArray(),[.1,.2,.3,'XYZ']);
console.log('PASS neck turn relative to the rendered body, motion, limits and legacy pose');
const house=new T.Group(),cabin=new T.Mesh();
house.userData.halfDoor=.455;
house.rotation.y=Math.PI/4;
house.position.x=12;
house.add(cabin);
const draw=vm.runInNewContext(source+'\nvillageFirstPerson(T,[cabin])',
  {T,cabin,innerWidth:960,innerHeight:540});
const inside=(x,y,z)=>cabin.material.clippingPlanes.every(plane=>
  plane.distanceToPoint(house.localToWorld(new T.Vector3(x,y,z)))<0);
assert.ok(inside(0,1.28,1.6));
assert.ok(!inside(.5,1.28,1.6)&&!inside(0,1.28,-1.6)&&!inside(0,1.5,1.6));
const person={root:new T.Group(),shadow:new T.Group()},scene=new T.Scene();
for(const [yaw,x,z] of [[0,0,-1],[90,1,0],[180,0,1],[-90,-1,0]]){
  draw({render(world,camera){
    assert.equal(person.root.visible,false);
    assert.equal(person.shadow.visible,false);
    assert.ok(camera.layers.isEnabled(0)&&camera.layers.isEnabled(1));
    const direction=camera.getWorldDirection(new T.Vector3());
    assert.ok(Math.hypot(direction.x-x,direction.z-z)<1e-6);
    assert.equal(camera.position.y,1.28);
  }},scene,person,{yaw,down:0},false);
  assert.ok(person.root.visible&&person.shadow.visible);
  assert.ok(!scene.fog&&!scene.background);
}
console.log('PASS recorded and inferred yaw, foot, missing frames, doorway, eye height, shared depth and body restoration');
