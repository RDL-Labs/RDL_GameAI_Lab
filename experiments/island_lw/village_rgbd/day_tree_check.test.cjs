// node --test day_tree_check.test.cjs
'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {createHash}=require('node:crypto');
const {analyze}=require('./day_tree_check.cjs');

test('restore physical trunks independently of a mid-run camera change',()=>{
  const json=value=>Buffer.from(JSON.stringify(value));
  const sha=bytes=>createHash('sha256').update(bytes).digest('hex');
  const input=json({scene:{obstacles:[
    {world_id:1,kind:1,x:0,z:1,radius:.4,solid:true},
    {world_id:2,kind:1,x:5,z:.9,radius:.45,solid:true}
  ],food:[{x:10,z:.8},{x:15,z:.9}]}});
  const part=(id,x,z,radius,forage=false)=>({id,kind:'tree',x,z,radius,height:2,solid:true,forage});
  const geometry=json({obstacles:[
    part('tree:1',0,1,.4),part('tree:2',5,.9,.1),part('tree:3',15,.9,.12,true),
    part('tree:4',19.85,.65,.1),part('tree:5',20.15,.65,.1)
  ]});
  const stem=(x,y,z,r)=>[x,y,z,r,0x754632];
  const plants=json([
    {bare:[stem(10,.1,.8,.15),stem(10,1,.8,.5)],crop:[],stock:0},
    {bare:[stem(15,.1,.9,.25)],crop:[],stock:0}
  ]);
  const mesh=Buffer.from(new Float32Array([-2,0,0,2,0,0,0,0,2,0]).buffer);
  const next=Buffer.from(new Float32Array([-.1,0,1,.1,0,1,0,1,1,0]).buffer);
  const conditions={actors:['npc_d'],added_stems:1,source_sha:sha(input),
    geometry_sha:sha(geometry),mesh_sha:sha(mesh),standard_crowns_from:1,standard_mesh_sha:sha(next)};
  // Independent probes facing +z. One moving walk stops short of its nominal
  // span, two trunks overlap one attempt, and the last heading is missing.
  const probes=[[0,0,0],[0,0,0],[5,0,.5],[10,0,0],[10,-.2,.5],
    [15,0,.5],[0,0,.2],[20,0,0],[30,0,0],[30,0,0]];
  const trial=probes.map(([x,z])=>({positions:[[x,z]],actions:['walk'],gaze:[{yaw:0}]}));
  const resolved=probes.map(([,,speed])=>({velocities:[[0,speed]]}));
  const files={'day.json':json({conditions,trial,resolved}),'geometry.json':geometry,
    'plants.json':plants,'mesh.bin':mesh,'standard.bin':next};
  const check=(start,end)=>analyze(name=>files[name],input,'npc_d',start,end);
  const {trees,...totals}=check(0,10);
  assert.deepEqual(totals,{actor:'npc_d',from:0,until:10,walks:10,unobserved:1,stationary:6,
    unknownStationary:1,otherStationary:1,physicalTrees:6,treeStopped:4,treeMoving:1,
    matched:2,movingHits:0});
  assert.deepEqual(trees.filter(t=>t.id===1).map(t=>[t.mesh,t.absent,t.stopped,t.moved]),
    [['mesh.bin',true,1,0],['standard.bin',false,1,1]]);
  assert.equal(trees.find(t=>t.source==='stem').radius,Math.fround(.15));
  assert.equal(check(1,2).matched,0);
  assert.equal(check(0,1).matched,1);
  files['standard.bin']=mesh;
  assert.throws(()=>check(1,2),assert.AssertionError);
});
