// Offline demo. Keep the two recorded runs, reconstruct large scenery using
// the same Three.js export as the original benchmark. No Julia required.
const fs=require('node:fs'), path=require('node:path'), assert=require('node:assert/strict');
const {gzipSync,gunzipSync}=require('node:zlib');
const {execFileSync}=require('node:child_process');
const root=path.resolve(__dirname,'../..');
const artifact=path.join(root,'experiments/island_lw/village_rgbd/godot_replay.json.gz');
const [flag,arg,...extra]=process.argv.slice(2);
const keys=['godot','gpu','plants','terrain'];
assert(!extra.length);
if(flag==='--pack'){
  // Package only display data from a completed run.
  const read=key=>JSON.parse(fs.readFileSync(path.join(arg,key+'.json'),'utf8'));
  const {conditions,rows}=read('timing');
  assert.equal(rows.length,4);
  assert.equal(conditions.seconds,600);
  const data={mesh_sha:conditions.mesh_sha,geometry_sha:conditions.geometry_sha};
  for(const key of keys){
    const raw=read(key);
    if(key==='gpu'||key==='godot'){
      assert.equal(raw.geometry_sha,conditions.geometry_sha);
      assert.equal(raw.trial.length,conditions.seconds);
      data[key]={geometry_sha:raw.geometry_sha,trial:raw.trial.map(({actions})=>({actions})),
        people:raw.people.map(({pickups,trips,deposits})=>({pickups,trips,deposits})),
        resolved:raw.resolved.map(({paths,travel,times})=>({paths,travel,times}))};
    }else data[key]=raw;
  }
  fs.writeFileSync(artifact,gzipSync(JSON.stringify(data)),{flag:'wx'});
}else{
  assert(!arg,'Usage: node replay.cjs [new-directory]');
  const out=flag?path.resolve(flag):path.join(root,'outputs/village-godot/600');
  assert(!fs.existsSync(out),'Choose a fresh replay directory');
  const data=JSON.parse(gunzipSync(fs.readFileSync(artifact)));
  const generate=(script,...args)=>execFileSync(process.execPath,['gui-p5/village/'+script,...args],
    {cwd:root,stdio:'inherit'});
  generate('export-obstacles.cjs','--layout','gui-p5/village/spacious.json','--out',out);
  generate('export-eye-mesh.cjs',path.join(out,'geometry.json'),path.join(out,'mesh.bin'),'--original-crowns');
  const sums=fs.readFileSync(path.join(out,'mesh.bin.geometry'),'utf8').trim().split(/\s+/);
  assert.deepEqual(sums,[data.geometry_sha,data.mesh_sha]);
  for(const key of keys)fs.writeFileSync(path.join(out,key+'.json'),JSON.stringify(data[key]),{flag:'wx'});
  console.log('Ready:',out);
}
