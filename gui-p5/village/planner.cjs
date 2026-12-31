// The editor is a portable, offline map of this village. No server or saved
// trial is required. Use the meshes from a fresh export, including fixtures.
const fs=require('node:fs'),path=require('node:path');
const {villageLayout,villageGroup}=require('./layout.js');
module.exports=function planner(obstacles,sites,files){
  const local=(x,z)=>Math.abs(x)<=12 && Math.abs(z)<=10;
  const data={
    spacious:villageLayout(require('./spacious.json')),
    pieces:obstacles.filter(o=>villageGroup(o)||local(o.x,o.z-6)),
    sites:sites.filter(([x,z])=>local(x,z))
  };
  const read=file=>fs.readFileSync(path.join(__dirname,file),'utf8');
  const stage=['/*'+read('vendor/LICENSE')+'*/',read('vendor/three.min.js'),
    ...files.filter(id=>id!=='recorded').map(id=>read(id+'.js')),read('preview-layout.js')].join('\n');
  const source='<style>body{margin:0;background:#d4e4af}canvas{display:block}</style><body><script>'+
    stage.replace(/<\/script/gi,'<\\/script')+'</script>';
  const js=[read('layout.js'),'const district='+JSON.stringify(data)+';',
    'const previewSource='+JSON.stringify(source).replaceAll('<','\\u003c')+';',read('planner.js')].join('\n');
  const out=path.resolve(__dirname,'../../outputs/village-layout.html');
  fs.mkdirSync(path.dirname(out),{recursive:true});
  fs.writeFileSync(out,read('planner.html.in').replace('/* scripts */',()=>js.replace(/<\/script/gi,'<\\/script')));
  console.log(out);
};
