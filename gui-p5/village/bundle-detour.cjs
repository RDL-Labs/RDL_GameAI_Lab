// Either pack the recorded four-house comparison or import the original trial.
const fs=require('node:fs');
const path=require('node:path');
const {gzipSync,gunzipSync}=require('node:zlib');
const {readDetour}=require('./extract-detour.cjs');
const {writeReplay}=require('./bundle-far.cjs');
const saved=path.resolve(__dirname,'../../experiments/island_lw/village_rgbd/food_detour_replay.json.gz');
function bundleDetour(out,dir,save=false) {
  const archive=dir?gzipSync(JSON.stringify(readDetour(dir)),{level:9}):fs.readFileSync(saved);
  const {runs}=JSON.parse(gunzipSync(archive));
  if(runs.length!==2||runs.some((r,i)=>r.label!==['nuts-1','all-1'][i]||r.frames.length!==600))
    throw Error('Expected the two 600 s detour recordings');
  writeReplay(archive,out,{title:'海辺の四軒村 ｜ 帰還中の寄り道',style:'detour.css',extension:'detour.js'});
  if(save)fs.writeFileSync(saved,archive,{flag:'wx'});
  console.log(path.resolve(out),fs.statSync(out).size,'bytes');
}
if(require.main===module){
  const [out,dir,save,...extra]=process.argv.slice(2);
  if(!out||extra.length||save&&save!=='--save')throw Error('Usage: node bundle-detour.cjs OUTPUT.html [TRIAL_DIR [--save]]');
  bundleDetour(out,dir,!!save);
}
module.exports={bundleDetour};
