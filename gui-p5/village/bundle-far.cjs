// Offline comparison. The renderer never loads data from the network.
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const {createHash}=require('node:crypto');
const {gzipSync}=require('node:zlib');
const {extractFar}=require('./extract-far.cjs');
const extractField=require('./extract-far-field.cjs');
const read=name=>fs.readFileSync(path.join(__dirname,name),'utf8');

function bundleFar(off,on,geometryFile,out) {
  const json=(dir,name)=>JSON.parse(fs.readFileSync(path.join(dir,name+'.json'),'utf8'));
  const world=json(off,'world');
  assert.deepEqual(json(on,'world'),world,'Use the same terrain, stock, clock and seed');
  const geometry=fs.readFileSync(geometryFile);
  assert.equal(createHash('sha256').update(geometry).digest('hex'),world.geometry_sha,'Wrong village layout');
  const field=extractField(world,JSON.parse(geometry));
  const timings=[], runs=[], states=[];
  for(const [index,dir] of [off,on].entries()){
    const raw=json(dir,'far');
    assert.equal(!!raw.landmarks,!!index,'Expected MB off, then MB on');
    assert(Number.isFinite(raw.stats.time) && raw.stats.time>0);
    timings.push(raw.stats.time);
    const {cognition,...track}=extractFar(raw,world);
    states.push(cognition??null);
    runs.push(track);
  }
  const same=require('node:util').isDeepStrictEqual(runs[0],runs[1]);
  // Share the full track only after the two extracted recordings compare equal.
  if(same)runs.pop();
  const archive=gzipSync(JSON.stringify({timings,field,runs,states}));
  writeReplay(archive,out);
  console.log(path.resolve(out),world.seconds,'seconds',same?'same replay':'distinct replays');
}
// Both comparisons use the same camera, controls, resident rig and offline player.
function writeReplay(archive,out,{title,style,extension}={}) {
  const html=read('far.html.in')
    .replace(/<title>.*?<\/title>/,old=>title?'<title>'+title+'</title>':old)
    .replace('<link rel="stylesheet" href="far.css">',()=>'<style>\n'+read('far.css')+
      (style?'\n'+read(style):'')+'</style>')
    .replace('FAR_RECORDS',()=>archive.toString('base64'))
    .replace('<script src="far-replay.js"></script>',old=>
      (extension?'<script src="'+extension+'"></script>\n':'')+old)
    .replace(/<script src="([^"]+)"><\/script>/g,(_,file)=>{
      const license=file==='vendor/three.min.js'?'/*\n'+read('vendor/LICENSE')+'*/\n':'';
      return '<script>\n'+license+read(file).replace(/<\/script/gi,'<\\/script')+'\n</script>';
    });
  assert.equal(path.extname(out),'.html');
  fs.mkdirSync(path.dirname(out),{recursive:true});
  fs.writeFileSync(out,html);
}
if(require.main===module) {
  const args=process.argv.slice(2);
  if(args.length!==4)throw Error('Usage: node bundle-far.cjs OFF_DIR ON_DIR geometry.json replay.html');
  bundleFar(...args);
}
module.exports={bundleFar,writeReplay};
