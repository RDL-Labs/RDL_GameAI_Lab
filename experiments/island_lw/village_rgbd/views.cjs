// Build a self-contained review of exposures actually used in the trial.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const dir=process.argv[2];
const frames=fs.readdirSync(dir).filter(f=>/^(start|food)_npc_[abcd]\.json$/.test(f)).sort().reverse().map(f=>{
  const {a,t,images}=JSON.parse(fs.readFileSync(path.join(dir,f)));
  assert.equal(images.length,2);
  return {a,t,food:f.startsWith('food'),images};
});
assert.ok(frames.length>=4);
const page=`<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>四軒村　住人の視覚</title>
<style>
body{margin:0 auto;padding:4vw 4vw 6vw;background:#f5f3eb;color:#203c34;max-width:1100px;font:16px/1.65 "Yu Gothic",sans-serif}
h1{font-size:clamp(20px,4vw,32px);margin:0}p{margin:8px 0 20px}
#choose{display:flex;flex-wrap:wrap;gap:8px}button{font:inherit;padding:6px 12px;border:1px solid #c4ccbd;border-radius:8px;background:white;color:inherit;cursor:pointer}
button[aria-pressed=true]{background:#165944;color:white}
#label{font-size:18px;margin:23px 0 5px;font-weight:bold}section{display:grid;grid-template-columns:repeat(2,1fr);gap:8px}
canvas{display:block;width:100%;image-rendering:pixelated}small{color:#3f5f57}footer{margin-top:20px;border-top:1px solid #c4ccbd;padding-top:12px}
</style>
<h1>住人が見た四軒村</h1>
<p>上段は色、下段は同じ瞬間の奥行き。近い面ほど明るく、黒は距離を取得できなかった画素です。</p>
<nav id="choose"></nav><div id="label"></div>
<section><small>左 45°</small><small>右 45°</small>
<canvas></canvas><canvas></canvas><canvas></canvas><canvas></canvas></section>
<footer>左右の画角は各110°。中央付近は重なります。奥行きの明るさは表示用に変換しています。色は材質の基本色で、照明や影は含みません。<br>「食料候補」は最初に食料らしい見た目を検出した場面です。実際に採れたかは行動記録で確認します。</footer>
<script>
const frames=${JSON.stringify(frames).replaceAll('<','\\u003c')};
const nav=document.querySelector('nav'),label=document.querySelector('#label');
function show(k){
  const current=frames[k],rgb=current.images[0].rgb;
  label.textContent=nav.children[k].textContent+'　'+current.t+'秒　'+rgb[0].length+' × '+rgb.length+' px / 片側';
  [...nav.children].forEach((b,i)=>b.setAttribute('aria-pressed',String(i===k)));
  document.querySelectorAll('canvas').forEach((canvas,i)=>{
    const {rgb,depth}=current.images[i%2];
    canvas.width=rgb[0].length;canvas.height=rgb.length;
    const ctx=canvas.getContext('2d'),data=ctx.createImageData(canvas.width,canvas.height);
    for(let y=0;y<rgb.length;y++)for(let x=0;x<canvas.width;x++){
      const d=depth[y][x],c=i<2?rgb[y][x]:d>0?Math.round(255/(1+d/3))*65793:0;
      data.data.set([c>>16,(c>>8)&255,c&255,255],(y*canvas.width+x)*4);
    }
    ctx.putImageData(data,0,0);
  });
}
frames.sort((a,b)=>a.food-b.food||a.a.localeCompare(b.a)).forEach((f,i)=>{
  const b=document.createElement('button');
  b.textContent=f.a.slice(-1).toUpperCase()+(f.food?' 食料候補':' 出発');
  b.onclick=()=>show(i);nav.appendChild(b);
});
show(0);
</script></html>`;
fs.writeFileSync(path.join(dir,'views.html'),page);
console.log('Exposures',frames.map(s=>[s.a,s.t]));
