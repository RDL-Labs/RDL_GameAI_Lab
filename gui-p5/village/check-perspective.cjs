// No graphics device needed. Test playback direction, occlusion and restoration.
const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const T=require('./vendor/three.min.js');
const source=['perspective','huts'].map(name=>fs.readFileSync(path.join(__dirname,name+'.js'),'utf8')).join('\n');
const {villageViewpoint}=vm.runInNewContext(
  source+'\n({villageViewpoint})');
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
