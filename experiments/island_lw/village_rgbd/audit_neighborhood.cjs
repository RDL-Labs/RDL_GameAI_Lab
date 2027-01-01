// Offline only. These material tags never enter the camera or place estimator.
// node audit_neighborhood.cjs <mesh.bin> <directory with walk-*.json and trade.json> [new directory for ablation]
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const [file,dir,ablation]=process.argv.slice(2);
assert(file && dir,'Expected mesh.bin and experiment directory');
const read=name=>JSON.parse(fs.readFileSync(path.join(dir,name+'.json'),'utf8'));

// shore.js ledges and island.js static trees. Forage plants are separate
// moving-stock proxies in vision.jl, with their own colours.
const rocks=new Set([0x98644c,0xc68761,0xe8b27d,0xd69b73,0xf0bf8e,
  0x52536a,0x73758b,0xa0a2af,0x7f8696,0x979ba7]);
const trees=new Set([0x955631,0x844427,0x8f5339,0x296c57,0x30815c,0x439658,0x78af54,
  0x4d9038,0x7eb837,0x97ca42,0x447f44,0x6bb550,0xa6d94b,0x548a33,0x88b33a,0xa6c745]);

// export-eye-mesh.cjs writes rock, houses, props, trees in order, before
// BVH sorting. Reject ambiguous colours rather than counting buildings.
const mesh=fs.readFileSync(file);
const sha=createHash('sha256').update(mesh).digest('hex');
assert.equal(mesh.length%40,0);
const triangles=mesh.length/40;
const color=i=>mesh.readFloatLE(i*40+36);
let rockEnd=0,treeStart=triangles;
while(rockEnd<triangles && rocks.has(color(rockEnd))) rockEnd++;
while(treeStart>0 && trees.has(color(treeStart-1))) treeStart--;
assert(rockEnd>0 && rockEnd<treeStart && treeStart<triangles,'Unexpected mesh layout');
assert.equal(color(treeStart),0x955631,'Expected first trunk after props');
const palette=(start,end)=>{
  const seen=new Set();
  for(let i=start;i<end;i++) seen.add(color(i));
  return seen;
};
assert.deepEqual(palette(0,rockEnd),rocks);
assert.deepEqual(palette(treeStart,triangles),trees);
for(const rgb of palette(rockEnd,treeStart))
  assert(!rocks.has(rgb) && !trees.has(rgb),'House/prop colour overlaps natural surfaces');
for(const rgb of trees) assert(!rocks.has(rgb));

const trade=read(fs.existsSync(path.join(dir,'trade.json')) ? 'trade' : 'trade_result');
const result={mesh:{sha,triangles,rockTriangles:rockEnd,treeTriangles:triangles-treeStart}};
function memory(cells,colors){
  const rows=cells.filter(c=>colors.has(c.rgb));
  // A view can support multiple cells. These are cell-view pairs, not frames.
  return {cells:rows.length,colors:new Set(rows.map(c=>c.rgb)).size,
    cellViews:rows.reduce((sum,c)=>sum+c.views,0)};
}
// One sample is one person's frame, regardless of how many colours matched.
function matches(samples){
  const fits=samples.filter(colors=>colors!==null);
  return {samples:samples.length,fits:fits.length,
    tree:fits.filter(colors=>colors.some(c=>trees.has(c))).length,
    rock:fits.filter(colors=>colors.some(c=>rocks.has(c))).length};
}
for(const [mode,start] of [['doors','doors'],['walk','input']]){
  const walk=read('walk-'+start);
  assert.equal(walk.start,start);
  assert.equal(walk.mesh_sha,sha);
  assert.equal(walk.geometry_sha,trade.geometry_sha);
  const residents=walk.residents.map(({actor,neighborhood})=>{
    assert(Array.isArray(neighborhood),actor+' has no neighborhood record');
    return {actor,cells:neighborhood.length,tree:memory(neighborhood,trees),rock:memory(neighborhood,rocks)};
  });
  const pair=walk.residents.slice(0,2);
  const trials=trade.trials.filter(t=>t.place_mode===mode);
  assert.deepEqual(trials.map(t=>t.name).sort(),['away','face','fire','mistake','turn']);
  const all=[];
  const cases=trials.map(({name,frames})=>{
    assert(frames.length>0);
    const people=pair.map(({actor,neighborhood},i)=>{
      const known=new Set(neighborhood.map(c=>c.rgb));
      const samples=frames.map(frame=>{
        const area=frame.people[i].place.area;
        if(area===null) return null;
        assert(Array.isArray(area.colors) && area.colors.every(rgb=>known.has(rgb)),
          mode+' '+name+' '+actor+' matched outside personal memory');
        return area.colors;
      });
      all.push(...samples);
      return {actor,...matches(samples)};
    });
    return {name,people};
  });
  result[mode]={residents,cases,total:matches(all)};
}
// Optional paired control. Write new files only, after the unmodified
// experiment has been audited. Leave the RGB-D input and flame memory alone.
if(ablation){
  fs.mkdirSync(ablation);
  for(const start of ['doors','input']){
    const name='walk-'+start;
    const walk=read(name);
    for(const actor of walk.residents){
      actor.neighborhood=actor.neighborhood.filter(c=>!trees.has(c.rgb) && !rocks.has(c.rgb));
    }
    walk.excluded='static trees and rocks in neighborhood memory only';
    fs.writeFileSync(path.join(ablation,name+'.json'),JSON.stringify(walk),{flag:'wx'});
  }
}
console.log(JSON.stringify(result,null,2));
