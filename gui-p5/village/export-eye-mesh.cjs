// node gui-p5/village/export-eye-mesh.cjs outputs/village-spacious/geometry.json outputs/village-rgbd/mesh.bin [--check] [--original-crowns]
// Local daylight eye sensor only. Each little-endian record is 10 Float32s:
// three absolute (east,up,north) points in LW units, then numeric 0xRRGGBB.
// No identities, instance numbers, collision radii or semantic channels.
'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const T=require('./vendor/three.min.js');
const {villageLayout}=require('./layout.js');
const [input,output,...flags]=process.argv.slice(2);
assert(input && output && flags.every(f=>['--check','--original-crowns'].includes(f)),
  'Expected geometry.json and a fresh output file [--check] [--original-crowns]');
const geometryBytes=fs.readFileSync(input);
const geometry=JSON.parse(geometryBytes);
const digest=bytes=>require('node:crypto').createHash('sha256').update(bytes).digest('hex');
assert.equal(geometry.schema,2);
assert(geometry.layout);
const layout=villageLayout(geometry.layout);

// As in export-obstacles, the canvas paints only ground texture and grass.
const nop=()=>{},gradient=()=>({addColorStop:nop});
const canvasContext={beginPath:nop,lineTo:nop,moveTo:nop,ellipse:nop,closePath:nop,
  fill:nop,fillRect:nop,stroke:nop,scale:nop,rotate:nop,translate:nop,restore:nop,save:nop,
  createRadialGradient:gradient,createLinearGradient:gradient,getImageData:()=>({data:[]})};
const document={createElement(tag){
  assert.equal(tag,'canvas');
  return {getContext:()=>canvasContext};
}};
const files=['kit','layout','recording','district','outskirts','orchard','shore','island',
  'huts','props','residents','stage'];
const source=files.map(file=>fs.readFileSync(path.join(__dirname,file+'.js'),'utf8')).join('\n');
const {createVillageStage,villagePoint,VILLAGE_CROWN_BASE,villageDoorPlanes}=vm.runInNewContext(
  source+'\n({createVillageStage,villagePoint,VILLAGE_CROWN_BASE,villageDoorPlanes})',{document});
const [originX,originZ]=villagePoint([0,0]),scale=villagePoint([1,0])[0]-originX;
assert.equal(originZ-villagePoint([0,1])[1],scale);

const chunks=[],counts={},palette=new Set();
let block=Buffer.alloc(40*8192),used=0;
const edgeA=new T.Vector3(),edgeB=new T.Vector3();
function writeTriangle(kind,a,b,c,rgb){
  if(edgeA.subVectors(b,a).cross(edgeB.subVectors(c,a)).lengthSq()===0)return;
  if(used===block.length){chunks.push(block);block=Buffer.alloc(block.length);used=0;}
  for(const p of [a,b,c]){
    assert(Number.isFinite(p.x+p.y+p.z));
    block.writeFloatLE((p.x-originX)/scale,used);
    block.writeFloatLE(p.y/scale,used+4);
    block.writeFloatLE((originZ-p.z)/scale,used+8);
    used+=12;
  }
  block.writeFloatLE(rgb,used);used+=4;
  counts[kind]=(counts[kind]||0)+1;
  palette.add(rgb);
}

// The viewer paints a solid door AND an unbroken cylinder. Open only the
// front doorway in this export, matched to the passage width in LW. Split
// intersected triangles so the rest of the wall is not lost at either jamb.
function outsideDoor(face,planes){
  const parts=[];
  for(const plane of planes){
    const inside=[],outside=[];
    let a=face.at(-1),da=plane.distanceToPoint(a);
    for(const b of face){
      const db=plane.distanceToPoint(b);
      if((da>=0)!==(db>=0)){
        const cut=a.clone().lerp(b,da/(da-db));
        inside.push(cut);outside.push(cut);
      }
      (db>=0?inside:outside).push(b);
      a=b;da=db;
    }
    if(outside.length>=3)parts.push(outside);
    if(inside.length<3)break;
    face=inside;
  }
  return parts;
}

function emit(kind,root,halfDoor=0){
  root.updateWorldMatrix(true,true);
  const planes=halfDoor?villageDoorPlanes(T,halfDoor):null;
  const local=root.matrixWorld.clone().invert();
  root.traverseVisible(mesh=>{
    if(!mesh.isMesh||!mesh.material.visible||mesh.material.transparent)return;
    const {index,attributes:{position,color}}=mesh.geometry;
    const matrix=halfDoor?local.clone().multiply(mesh.matrixWorld):mesh.matrixWorld;
    const points=Array.from({length:position.count},(_,j)=>
      new T.Vector3().fromBufferAttribute(position,j).applyMatrix4(matrix));
    const id=j=>index?index.getX(j):j;
    const paint=new T.Color();
    for(let i=0;i<(index?index.count:points.length);i+=3){
      const a=points[id(i)],b=points[id(i+1)],c=points[id(i+2)];
      const rgb=(color&&mesh.material.vertexColors?
        paint.fromBufferAttribute(color,id(i)).multiply(mesh.material.color):
        mesh.material.color).getHex(T.SRGBColorSpace);
      if(!halfDoor){writeTriangle(kind,a,b,c,rgb);continue;}
      for(const part of outsideDoor([a,b,c],planes)){
        const face=part.map(p=>p.clone().applyMatrix4(root.matrixWorld));
        for(let j=2;j<face.length;j++)writeTriangle(kind,face[0],face[j-1],face[j],rgb);
      }
    }
  });
}

const houses=[];
let props,rocks=0;
function capture(kind,object,parts){
  // Capture only solid ledges before baking them into the shells and surf.
  if(kind==='rock'){emit(kind,object);rocks++;}
  if(kind==='house')houses.push([object.parent,parts.opening.scale.x/2]);
  if(kind==='fire')props=parts.wood.parent;
}
// Archived RGB-D recordings used the original, sometimes eye-level crowns.
const stage=createVillageStage(T,{shadowMap:{}},null,capture,layout,true,
  flags.includes('--original-crowns') ? 0 : undefined);
stage.updateProps(0);
assert.equal(houses.length,4);
assert.equal(rocks,geometry.obstacles.filter(o=>o.kind==='rock').length);
assert.equal(stage.landscape.trees.length,geometry.obstacles.filter(o=>o.kind==='tree').length);
for(const [house,halfDoor] of houses)emit('houses',house,halfDoor);
emit('props',props);
for(const {meshTree} of stage.landscape.trees)if(!meshTree.userData.forage)emit('trees',meshTree);
for(const rgb of [0xf5d49e,0xff7819,0xffad13,0x955631,0x435d84])assert(palette.has(rgb));
const bytes=Buffer.concat([...chunks,block.subarray(0,used)]);
assert.equal(bytes.length,40*Object.values(counts).reduce((a,b)=>a+b));
if(flags.includes('--check')){
  assert(bytes.equals(fs.readFileSync(output)),'Eye mesh differs from regenerated data');
  assert.equal(fs.readFileSync(output+'.geometry','utf8').trim(),digest(geometryBytes)+' '+digest(bytes));
  // Check the actual serialized doorway faces, independently of the Julia
  // renderer. All 4 buildings should have an opening and retain their walls.
  const row=new Float32Array(10);
  const a=new T.Vector3(),b=new T.Vector3(),c=new T.Vector3(),intersection=new T.Vector3();
  const housesStart=counts.rock*40,housesEnd=housesStart+counts.houses*40;
  assert.deepEqual(Object.keys(counts),['rock','houses','props','trees']);
  if(!flags.includes('--original-crowns')){
    // Check actual exported vertices after scaling and baking, including
    // conifers. Only the trunk and roots are allowed below the crown.
    const crownFloorLW=VILLAGE_CROWN_BASE/scale;
    assert(crownFloorLW>.70,'Canopy enters the LW walking band');
    for(let off=housesEnd+counts.props*40;off<bytes.length;off+=40){
      const color=bytes.readFloatLE(off+36);
      if(color===0x955631 || color===0x844427)continue;
      for(const dy of [4,16,28])assert(bytes.readFloatLE(off+dy)>=crownFloorLW-1e-6,
        'Low branch or foliage in the eye mesh');
    }
  }
  function firstWall(origin,direction){
    const ray=new T.Ray(origin,direction);
    let nearest=Infinity;
    for(let offset=housesStart;offset<housesEnd;offset+=40){
      for(let i=0;i<9;i++)row[i]=bytes.readFloatLE(offset+i*4);
      a.fromArray(row);b.fromArray(row,3);c.fromArray(row,6);
      if(ray.intersectTriangle(a,b,c,false,intersection))
        nearest=Math.min(nearest,intersection.distanceTo(origin));
    }
    return nearest;
  }
  for(const [x,z] of Object.values(layout.houses)){
    const center=new T.Vector3(x,.64,6+z);
    const forward=new T.Vector3(-x,0,-z).normalize();
    const right=new T.Vector3(forward.z,0,-forward.x);
    const at=offset=>firstWall(center.clone().addScaledVector(right,offset),forward);
    for(const dx of [0,.18,-.18])assert(at(dx)>1,'Blocked doorway');
    for(const dx of [.30,-.30])assert(at(dx)<.9,'Missing jamb');
    assert(firstWall(center,forward.negate())<.9,'Missing rear wall');
  }
  console.log('PASS original bytes, doorways, jambs and back walls');
}else{
  fs.mkdirSync(path.dirname(output),{recursive:true});
  fs.writeFileSync(output,bytes,{flag:'wx'});
  fs.writeFileSync(output+'.geometry',digest(geometryBytes)+' '+digest(bytes)+'\n',{flag:'wx'});
}
console.log('PASS static eye mesh',counts,bytes.length/40,'triangles',palette.size,'colours');
