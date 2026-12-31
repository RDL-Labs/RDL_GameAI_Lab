// Offline checks for the visitor and the specific projection we ship.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const T=require('./vendor/three.min.js');
const read=file=>fs.readFileSync(path.join(__dirname,file+'.js'),'utf8');
const {region,stops,bounds,coast,sites,traces,make,kitOf,point}=vm.runInNewContext(
  ['kit','layout','district','outskirts','ramble','recording','recorded'].map(read).join('\n')+
  '\n({region:villageDistrict,stops:villageStops,bounds:villageBounds,coast:shoreAt,sites:fieldSites,'+
  'traces:[villageRecording,villageReturnRecording],make:visitorState,kitOf:villageKit,point:villagePoint})',
  {makeResident:(T,kit,i)=>{assert.equal(i,4);return {root:kit.group(kit.scene),animate(){}};}});
assert.equal(region.cells.length,64);
assert.equal(region.sites.length,556);
const initial=JSON.stringify([region,traces]);
for(const trace of traces)for(const {positions} of trace)for(const raw of positions){
  const [x,z]=point(raw);
  assert.ok(x>=bounds.west && x<=bounds.east && z>=bounds.north && z<=bounds.south && z>coast(x));
}
const scene=new T.Scene();
const visitor=make(T,kitOf(T,scene,742),[],new T.MeshBasicMaterial(),[]);
assert.equal(visitor.active,false);
for(let i=0;i<stops.length;i++){
  visitor.arrive(i);
  const {x,z,name}=stops[i];
  assert.equal(visitor.location()[0],name);
  assert.equal(visitor.position.x,x);
  assert.equal(visitor.position.z,z);
  assert.ok(z>coast(x));
  assert.ok(visitor.press('ArrowRight'));
  visitor.update(.1,.1);
  visitor.release('ArrowRight');
  assert.ok(visitor.position.x>x);
  visitor.moveTo(x,z);
  for(let j=0;j<5;j++)visitor.update(.2+.1*j,.1);
  assert.ok(Math.hypot(visitor.position.x-x,visitor.position.z-z)<.04);
}
visitor.arrive(2);
assert.ok(sites.some(([x,z,k,n])=>x===6&&z===-46&&k==='shell'&&n===3));
visitor.moveTo(6,-60);
for(let i=0;i<75;i++)visitor.update(i*.1,.1);
assert.ok(visitor.position.z>=coast(6)+.34 && visitor.position.z< -46);
visitor.arrive(-1);
assert.equal(visitor.stop,stops.length-1);
visitor.activate(false);
assert.equal(visitor.actor.root.visible,false);
assert.equal(JSON.stringify([region,traces]),initial);
console.log('PASS',stops.length,'destinations, movement, shore, both LW traces in bounds, original data intact');
