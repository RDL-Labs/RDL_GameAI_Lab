// One file, opens offline. Read exactly the inspected B5 case, never re-select.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const village=path.resolve(__dirname,'../../../gui-p5/village');
const read=(file,base=__dirname)=>fs.readFileSync(path.join(base,file),'utf8');
const sample=JSON.parse(read('eyes-sample.json',village)).scenes.find(
  s=>s.trial==='return'&&s.actor==='B'&&s.sec===5);
const out=path.resolve(process.argv[2]||path.join(__dirname,'../../../outputs/log-b5'));
const report=JSON.parse(read('result.json',process.argv[3]||__dirname));
const observed=report.rows.find(r=>r.height===report.obstacle.height&&r.energy_enabled);
assert.deepEqual(observed.options.map(o=>o.key),['step','jump','climb','left','right']);
const model={origin:sample.origin,eye:sample.eye,yaw:sample.yaw,sec:sample.sec,
  ...observed,goal:report.goal,bodyHeight:report.body_height};
const scripts=['vendor/three.min.js','kit.js','layout.js','huts.js','residents.js','props.js',
  'district.js','shore.js','orchard.js','outskirts.js','island.js','stage.js'];
const tags=scripts.map(file=>{
  const license=file.startsWith('vendor/')?'/*\n'+read('vendor/LICENSE',village)+'*/\n':'';
  return '<script>\n'+license+read(file,village).replace(/<\/script/gi,'<\\/script')+'\n</script>';
});
const html=read('animation.html.in').replace('<!-- village -->',()=>tags.join('\n'))
  .replace('__B5_MODEL__',()=>JSON.stringify(model))
  .replace('/* motions */',()=>read('motions.js'));
fs.mkdirSync(out,{recursive:true});
fs.writeFileSync(path.join(out,'animation.html'),html);
console.log(path.join(out,'animation.html'));
