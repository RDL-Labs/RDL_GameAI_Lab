// node gui-p5/village/export-obstacles.cjs [--check]
// node gui-p5/village/export-obstacles.cjs --layout PLAN.json --out DIR [--check]
// Reuse the complete stage and its seeded placement order. Only the local
// 600 s trial consumes these ground-level cylinders. No GPU is required.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const T=require('./vendor/three.min.js');
const {villageLayout,villageConflict}=require('./layout.js');
const args=process.argv.slice(2).filter(v=>v!=='--check');
const check=process.argv.includes('--check');
const editor=args.length===1 && args[0]==='--editor' && !check;
if(!editor && args.length && !(args.length===4 && args[0]==='--layout' && args[2]==='--out'))
  throw Error('Expected --check, --editor or --layout PLAN.json --out DIR [--check]');
const layout=!editor && args.length ? villageLayout(JSON.parse(fs.readFileSync(args[1],'utf8'))) : undefined;
const original=path.join(__dirname,'../../outputs/village-obstacles');
const output=path.join(layout?path.resolve(args[3]):original,'geometry.json');
if(layout && path.dirname(output).toLowerCase()===original.toLowerCase())
  throw Error('Use a separate directory for custom geometry');

// Paint is irrelevant to the solid meshes. Only decorative grass, tiny stones
// and flowers use the ground texture readback, after the last tree is placed.
const nop=()=>{},gradient=()=>({addColorStop:nop});
const canvasContext={beginPath:nop,lineTo:nop,moveTo:nop,ellipse:nop,closePath:nop,
  fill:nop,fillRect:nop,stroke:nop,scale:nop,rotate:nop,translate:nop,restore:nop,save:nop,
  createRadialGradient:gradient,createLinearGradient:gradient,getImageData:()=>({data:[]})};
const document={createElement(tag){
  assert.equal(tag,'canvas');
  return {getContext:()=>canvasContext};
}};
const files=['kit','layout','recording','recorded','district','outskirts','orchard','shore','island',
  'huts','props','residents','stage'];
const source=files.map(file=>fs.readFileSync(path.join(__dirname,file+'.js'),'utf8')).join('\n');
const {createVillageStage,villagePoint,fieldSites,villageDistrict,starts}=vm.runInNewContext(
  source+'\n({createVillageStage,villagePoint,fieldSites,villageDistrict,starts:villageRecording[0].positions})',
  {document});

// Invert the replay projection. LW +Z north, Three +Z south.
const [east0,north0]=villagePoint([0,0]);
const scale=villagePoint([1,0])[0]-east0;
assert.equal(north0-villagePoint([0,1])[1],scale);
const obstacles=[],serials=new Map(),doors=new Map();
const tidy=n=>Number(n.toFixed(8)); // discard floating-point noise in mesh transforms
function cylinder(kind,id,point,radius,top,forage=false){
  assert([point.x,point.z,radius,top].every(Number.isFinite) && radius>0 && top>0,id);
  obstacles.push({id,kind,x:tidy((point.x-east0)/scale),z:tidy((north0-point.z)/scale),
    radius:tidy(radius/scale),height:tidy(top/scale),solid:true,forage});
}
const worldPosition=obj=>obj.getWorldPosition(new T.Vector3());
const bounds=obj=>new T.Box3().setFromObject(obj,true);
function localBounds(obj){
  const model=obj.clone();
  model.position.setScalar(0);
  model.rotation.set(0,0,0);
  return bounds(model);
}

// A row of overlapping discs follows the long axis, including rotations.
// The outer endpoints match the original length, with rounded end corners.
function row(kind,id,a,b,radius,top){
  const length=a.distanceTo(b),span=length-2*radius;
  assert(span>0,id);
  const intervals=Math.ceil(span/radius);
  for(let i=0;i<=intervals;i++){
    const point=a.clone().lerp(b,(radius+span*i/intervals)/length);
    cylinder(kind,id+':'+(i+1),point,radius,top);
  }
}
function capture(kind,obj,parts={}){
  const serial=(serials.get(kind)||0)+1;
  serials.set(kind,serial);
  const id=kind+':'+(parts.owner||serial);
  const center=worldPosition(obj);
  const geo=obj.geometry?.parameters;
  if(kind==='house'){
    // One sample per wall facet. Keep the doorway and interior open so the
    // original LW entrance and rest point are still on the same radial line.
    const n=geo.radialSegments,outer=geo.radiusBottom;
    const tube=outer*Math.sin(Math.PI/n),ring=outer-tube;
    const halfDoor=parts.opening.scale.x/2;
    doors.set(parts.owner,{outer,halfDoor});
    const top=center.y+geo.height/2;
    for(let i=0;i<n;i++){
      const angle=2*Math.PI*i/n;
      const x=ring*Math.sin(angle),z=ring*Math.cos(angle);
      if(z>0 && Math.abs(x)<halfDoor+tube)continue;
      const point=obj.localToWorld(new T.Vector3(x,0,z));
      cylinder(kind,id+':'+(i+1),point,tube,top);
    }
  }else if(kind==='log'){
    const end=sign=>obj.localToWorld(new T.Vector3(0,sign*geo.height/2,0));
    const radius=geo.radiusBottom*obj.scale.x;
    row(kind,id,end(-1),end(1),radius,center.y+radius);
  }else if(kind==='table'){
    const box=new T.Box3();
    for(const board of parts.boards)box.union(bounds(board));
    row(kind,id,center.clone().setX(box.min.x),center.clone().setX(box.max.x),
      (box.max.z-box.min.z)/2,box.max.y);
  }else if(kind==='laundry'){
    // Recover the dimensions before the hut and clothesline rotations.
    const local=localBounds(obj);
    const axis=local.getCenter(new T.Vector3());
    const end=x=>obj.localToWorld(axis.clone().setX(x));
    row(kind,id,end(local.min.x),end(local.max.x),(local.max.z-local.min.z)/2,local.max.y);
  }else if(kind==='fire' || kind==='statue' || kind==='workshop'){
    // Exclude flames, smoke and open space under the canopy. The separate
    // workshop posts reach eye level. The two table tops do not.
    cylinder(kind,id,center,geo.radiusBottom,bounds(parts.wood||parts.head||obj).max.y);
  }else{
    const box=localBounds(obj);
    const size=box.getSize(new T.Vector3());
    cylinder(kind,id,center,Math.max(size.x,size.z)/2,box.max.y);
  }
}

const {landscape,homes}=createVillageStage(T,{shadowMap:{}},null,capture,layout);
// Use the final set after the southern extension removes overlapping trees.
// A tree blocks at its trunk. Harvest sites retain a separate flag to let
// the LW sight test distinguish the target itself from an intervening tree.
for(const [index,{x,z,s,meshTree}] of landscape.trees.entries()){
  const {trunkRadius,forage}=meshTree.userData;
  cylinder('tree','tree:'+(index+1),{x,z},trunkRadius*s,bounds(meshTree).max.y,!!forage);
}
serials.set('tree',landscape.trees.length);
assert.equal(new Set(obstacles.map(o=>o.id)).size,obstacles.length);
assert.equal(serials.get('house'),homes.length);
assert.equal(serials.get('log'),2);
assert.equal(obstacles.filter(o=>o.forage).length,
  fieldSites.filter(([,,kind])=>kind==='acorn'||kind==='fruit').length);
// Verify the whole route from bed through each original LW entrance and
// out past the wall. Use the door width to test clearance, without supplying
// this route to any actor.
for(const [i,home] of homes.entries()){
  const {outer,halfDoor}=doors.get(home.id);
  const distance=Math.hypot(home.x,home.z);
  const [x,z]=layout ? [home.x,home.z].map(v=>v*(1-.6*scale/distance)) : villagePoint(starts[i]);
  const norm=Math.hypot(x-home.x,z-home.z);
  assert(norm>0 && norm<outer,home.id);
  const ux=(x-home.x)/norm,uz=(z-home.z)/norm;
  for(const o of obstacles){
    const [a,b]=villagePoint([o.x,o.z]);
    const dx=a-home.x,dz=b-home.z;
    const along=Math.max(0,Math.min(outer+halfDoor,dx*ux+dz*uz));
    assert(Math.hypot(dx-along*ux,dz-along*uz)>=halfDoor+o.radius*scale,
      'Obstructed entrance '+home.id+' at '+o.id);
  }
}
for(const o of obstacles){
  const [x,z]=villagePoint([o.x,o.z]);
  const sites=villageDistrict.sites.filter(([u,v])=>Math.hypot(x-u,z-v)<o.radius*scale);
  if(o.forage)assert(sites.some(([u,v,k])=>u===x && v===z && (k==='acorn'||k==='fruit')),o.id);
  else assert.equal(sites.length,0,'Overlapping food site at '+o.id);
}
const sites=villageDistrict.sites.map(([x,z])=>[x/scale,-z/scale]);
if(layout)assert.equal(villageConflict(layout,obstacles,sites),null);
const json=JSON.stringify(layout?{schema:2,layout,obstacles}:{schema:1,obstacles})+'\n';
if(editor)require('./planner.cjs')(obstacles,sites,files);
else if(check)assert.equal(fs.readFileSync(output,'utf8'),json);
else {
  fs.mkdirSync(path.dirname(output),{recursive:true});
  fs.writeFileSync(output,json,{flag:layout?'wx':'w'});
}
console.log('PASS',obstacles.length,'cylinders',Object.fromEntries(serials));
