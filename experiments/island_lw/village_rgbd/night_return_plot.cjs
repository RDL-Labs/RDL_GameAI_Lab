// node night_return_plot.cjs <dir> — post-process only the first paired trials.
// The map is an observer view. No world coordinates go back to the walkers.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const dir = process.argv[2];
assert(dir, 'Usage: node night_return_plot.cjs <dir>');
const read = name => JSON.parse(fs.readFileSync(path.join(dir,name),'utf8'));
const inputs = ['new-1.json','full-1.json'].map(read);
const cfg = inputs[0].conditions;
const {actors, houses, seconds, home=[0,6], clearing=6, centre=1.25} = cfg;
assert.deepEqual(actors, ['npc_a','npc_b','npc_c','npc_d']);
for (const k of ['actors','houses','seconds','home','clearing','centre','positions','seed','mesh_sha'])
  assert.deepEqual(cfg[k], inputs[1].conditions[k], 'Different trial settings: '+k);
assert.deepEqual(inputs[0].trial[0].positions,inputs[1].trial[0].positions);
const lights = require('../../../godot/four-houses/lighting.json').lights;
assert.deepEqual([lights[0].x, lights[0].z],home);
const trees = fs.existsSync(path.join(dir,'geometry.json')) ?
  read('geometry.json').obstacles.filter(o=>o.kind==='tree'||o.kind==='rock')
    .map(o=>[o.x,o.z,o.radius,o.kind==='rock']) : [];
const dist = (p,q)=>Math.hypot(p[0]-q[0],p[1]-q[1]);
function sample(record) {
  assert.equal(record.resolved.length, seconds);
  assert.equal(record.trial.length, seconds);
  const rows = actors.map((id,i)=>{
    const start = record.trial[0].positions[i];
    const points = [start], index=[0], travel=[0], actions=['start'];
    // Include substeps in the line. Count arrivals only at tick boundaries
    // like home_activity_inside, even when a substep crosses a boundary.
    let village=dist(start,home)<=clearing ? 0 : null;
    let square=dist(start,home)<=centre ? 0 : null;
    record.resolved.forEach((f,k)=>{
      const p=f.paths[i];
      assert(dist(points.at(-1),p[0])<1e-8 && p.length>0);
      let d=travel[k];
      for (let j=1;j<p.length;j++) {
        const step=dist(p[j],p[j-1]);
        d+=step;
        if (step>0) points.push(p[j]);
      }
      index.push(points.length-1);
      travel.push(d);
      actions.push(record.trial[k].actions[i]);
      if (dist(p.at(-1),home)<=clearing) village ??= k+1;
      if (dist(p.at(-1),home)<=centre) square ??= k+1;
    });
    const receipts=record.receipts.filter(r=>r.actor===id).map(r=>[r.t,r.amount]);
    const house=houses[id];
    return {house:[house.x,house.z],points:points.map(p=>p.map(x=>+x.toFixed(4))),
      index,travel:travel.map(v=>+v.toFixed(2)),actions,village,square,receipts};
  });
  return {rows,cost:record.stats.time.toFixed(2)};
}
const data = {seconds,home,clearing,centre,trees,lamps:lights.slice(1).map(l=>[l.x,l.z]),both:inputs.map(sample)};

function viewer({seconds,home,clearing,centre,trees,lamps,both}) {
  const colors=['#61d7fa','#ff927d','#a1e293','#c4a5ff'], letters='ABCD';
  const labels={start:'出発',walk:'歩行',run:'走行',scan:'見回し',rest:'休息',sleep:'睡眠',
    pickup:'採取',climb:'登攀',eat:'食事',deposit:'入庫動作',inactive:'非活動',retrieve:'取出し',wait:'待機'};
  const $=s=>document.querySelector(s), slider=$('#elapsed'), play=$('#play'), zoom=$('#zoom');
  let selected=-1, animation=0;
  slider.max=seconds;
  slider.value=seconds;
  const stamp=t=>Math.floor(t/60)+':'+String(t%60).padStart(2,'0');
  const cards=Array.from(document.querySelectorAll('article'));
  const keys=Array.from(document.querySelectorAll('nav button'));
  keys.forEach((b,i)=>{
    if (i) b.style.setProperty('--accent',colors[i-1]);
    b.onclick=()=>{selected=i-1;draw()};
  });
  const mapBounds=()=>{
    const pts=both.flatMap(b=>b.rows.flatMap((r,i)=>selected<0||selected===i?r.points:[]));
    const x=[home[0]-9,home[0]+9],z=[home[1]-8,home[1]+8];
    if (!zoom.checked) for(const p of pts){x.push(p[0]);z.push(p[1])}
    const left=Math.min(...x),right=Math.max(...x),bottom=Math.min(...z),top=Math.max(...z);
    return {x:(left+right)/2,z:(top+bottom)/2,scale:474/Math.max(right-left,top-bottom)};
  };
  function chart(c,rows,t,b) {
    const ctx=c.getContext('2d'),s=b.scale;
    ctx.setTransform(2,0,0,2,0,0);
    ctx.fillStyle='#101e29';ctx.fillRect(0,0,540,540);
    const X=p=>270+(p[0]-b.x)*s,Y=p=>270-(p[1]-b.z)*s;
    function circle(p,r,fill,line) {
      ctx.beginPath();ctx.arc(X(p),Y(p),r,0,2*Math.PI);
      if(fill){ctx.fillStyle=fill;ctx.fill()}
      if(line){ctx.strokeStyle=line;ctx.stroke()}
    }
    function label(word,x,y,color,size=13) {
      ctx.font='bold '+size+'px system-ui';ctx.fillStyle=color;
      ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(word,x,y);
    }
    ctx.lineWidth=1;ctx.strokeStyle='#20303b';ctx.beginPath();
    for(let i=-100;i<=100;i+=5){
      const x=X([i,0]),y=Y([0,i]);
      if(x>0&&x<540){ctx.moveTo(x,0);ctx.lineTo(x,540)}
      if(y>0&&y<540){ctx.moveTo(0,y);ctx.lineTo(540,y)}
    }
    ctx.stroke();
    for (const [x,z,r,rock] of trees) circle([x,z],r*s,rock?'#36424f':'#1c3a36');
    ctx.setLineDash([5,4]);circle(home,clearing*s,'#6bc9aa10','#77a6a0');ctx.setLineDash([]);
    circle(home,centre*s,'#f8bb502b','#ffc261');
    circle(home,4,'#ffd080');
    for (const r of rows) {
      const x=X(r.house),y=Y(r.house);
      ctx.beginPath();ctx.moveTo(x-9,y);ctx.lineTo(x,y-9);ctx.lineTo(x+9,y);
      ctx.lineTo(x+9,y+10);ctx.lineTo(x-9,y+10);ctx.closePath();
      ctx.fillStyle='#37475a';ctx.fill();ctx.strokeStyle='#bec6cf';ctx.stroke();
    }
    for (const p of lamps) circle(p,2.8,'#ffb051','#281e17');
    for (const [i,r] of rows.entries()) {
      label(letters[i],X(r.house),Y(r.house)+3,'#eef1f2',11);
      if (selected>=0&&i!==selected) continue;
      const start=r.points[0],color=colors[i];
      ctx.lineWidth=2;ctx.lineJoin='round';ctx.beginPath();
      for(let j=0;j<=r.index[t];j++){
        const p=r.points[j];
        if(j)ctx.lineTo(X(p),Y(p));else ctx.moveTo(X(p),Y(p));
      }
      ctx.strokeStyle=color;ctx.globalAlpha=.8;ctx.stroke();ctx.globalAlpha=1;
      circle(start,5.5,'#101e29',color);
      const end=r.points[r.index[t]];
      circle(end,10,color,'#101e29');label(letters[i],X(end),Y(end)+.6,'#101e29');
    }
    const span=s*5>140?2:5;
    ctx.fillStyle='#c3d7e0';ctx.fillRect(17,520,span*s,2);
    label(span+' LW',17+span*s/2,508,'#c3d7e0');label('↑ 北',507,22,'#c3d7e0');
  }
  function draw() {
    const t=Number(slider.value),bounds=mapBounds();
    $('output').textContent=stamp(t)+' / '+stamp(seconds);
    keys.forEach((b,i)=>b.setAttribute('aria-pressed',String(selected===i-1)));
    both.forEach(({rows,cost},i)=>{
      const card=cards[i];
      chart(card.querySelector('canvas'),rows,t,bounds);
      card.querySelector('small').textContent='全区間の処理 '+cost+' 秒';
      const table=card.querySelector('tbody');
      table.replaceChildren();
      const reached=value=>value===null||value>t?'—':stamp(value);
      rows.forEach((r,j)=>{
        const tr=table.insertRow();
        if(selected>=0&&j!==selected)tr.style.opacity=.45;
        const depot=r.receipts.filter(([time])=>time<=t);
        const stored=depot.reduce((n,[,amount])=>n+amount,0);
        [letters[j],labels[r.actions[t]]??r.actions[t],r.travel[t].toFixed(1),
          reached(r.village),reached(r.square),stored?stamp(depot[0][0])+' · '+stored+'個':'—'].forEach((v,k)=>{
          const td=tr.insertCell();td.textContent=v;
          if(!k)td.style.color=colors[j];
        });
      });
    });
  }
  function pause(){cancelAnimationFrame(animation);animation=0;play.textContent='▶ 再生'}
  play.onclick=()=>{
    if(animation){pause();return}
    if(Number(slider.value)===seconds)slider.value=0;
    play.textContent='Ⅱ 停止';
    let then=performance.now(),progress=+slider.value;
    function tick(now) {
      progress+=(now-then)*Number($('select').value)/1000;then=now;
      const t=Math.min(seconds,Math.floor(progress));
      if(t!==+slider.value){slider.value=t;draw()}
      if(t<seconds)animation=requestAnimationFrame(tick);else pause();
    }
    draw();animation=requestAnimationFrame(tick);
  };
  slider.oninput=()=>{pause();draw()};
  $('#reset').onclick=()=>{pause();slider.value=0;draw()};
  zoom.onchange=draw;
  draw();
}

const card = (title,moon)=>`<article><header><h2><span>${moon}</span> ${title}</h2><small></small></header>
<canvas width="1080" height="1080" aria-label="${title}の帰還経路"></canvas>
<table><thead><tr><th>人</th><th>行動</th><th>移動 LW</th><th>村内</th><th>広場</th><th>入庫</th></tr></thead><tbody></tbody></table></article>`;
const html=`<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>海辺の四軒村　月明かりと帰り道</title>
<style>
*{box-sizing:border-box}body{max-width:1180px;margin:auto;padding:18px;background:#09141d;color:#edf3f7;font:15px/1.5 system-ui,sans-serif;font-variant-numeric:tabular-nums}
h1,h2,p{margin:0}h1{font-size:clamp(21px,3vw,30px)}h2{font-size:1.25em}span{color:#ffcf88}small,p,label{color:#afc7d7}
main{display:grid;grid-template-columns:1fr 1fr;gap:16px}article{min-width:0;background:#192a37;border:1px solid #314551;border-radius:14px;overflow:hidden}
header,nav,section{display:flex;align-items:center;gap:8px;flex-wrap:wrap}header{justify-content:space-between;padding:9px 14px}
nav,section{margin:12px 0}label{margin-left:auto}canvas{width:100%;display:block}table{width:100%;padding:7px 3px;text-align:center;font-size:clamp(11px,1.25vw,14px)}
th{color:#aec4cf;font-weight:normal}td,th{padding:3px 1px}td:first-child{font-weight:bold}button,select{--accent:#daeefa;font:inherit;cursor:pointer;background:#172b38;color:var(--accent);padding:5px 11px;border:1px solid #345062;border-radius:7px}
button[aria-pressed=true]{background:var(--accent);color:#12212c}input{accent-color:#ffc261}input[type=range]{min-width:120px;flex:1}
output{font-weight:bold}footer{color:#b1c5d1;margin-top:12px;font-size:13px}p{margin:5px 0}#play{min-width:78px}
@media(max-width:740px){body{padding:10px;font-size:14px}main{grid-template-columns:1fr}table{font-size:13px}input[type=range]{order:5;flex-basis:100%}nav,section{gap:5px}button,select{padding:5px 9px}}
</style>
<h1>海辺の四軒村　月明かりと帰り道</h1>
<p>実測した最初の1組を同じ縮尺・同じ時刻で表示。○ は出発点、文字入りの丸は現在地。</p>
<nav><button>全員</button><button>A</button><button>B</button><button>C</button><button>D</button><label><input id="zoom" type="checkbox"> 村を拡大</label></nav>
<section><button id="reset">先頭</button><button id="play">▶ 再生</button><input id="elapsed" type="range" min="0" step="1" aria-label="経過秒">
<output></output><select aria-label="再生速度"><option value="1">1倍</option><option value="5">5倍</option><option value="15" selected>15倍</option><option value="60">60倍</option></select></section>
<main>${card('新月','●')}${card('満月','○')}</main>
<footer><p>北が上。破線は村内の集計範囲（半径${clearing} LW）、<span>金色の円</span>は中央広場（半径${centre} LW）、小さな橙の点は松明。家の文字は所有者。住人の視界や照度を表す図ではありません。</p>
<p>村内と広場は、各秒末の位置で判定した初到達時刻です。入庫は初回時刻と自宅に入れた累計個数。時刻は開始からの分と秒、行動は直前の1秒間。移動距離には衝突回避中の細かな折れ曲がりも含みます。</p></footer>
<script>(${viewer.toString()})(${JSON.stringify(data).replace(/</g,'\\u003c')});</script></html>`;
fs.writeFileSync(path.join(dir,'night-paths.html'),html);
