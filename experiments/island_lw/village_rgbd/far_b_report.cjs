// Offline. Times refer to the observation before choosing each one-second action.
const fs=require('node:fs'), {join}=require('node:path'), assert=require('node:assert/strict')
const [dir,prior]=process.argv.slice(2)
const read=(d,name)=>JSON.parse(fs.readFileSync(join(d,name+'.json'),'utf8'))
const rows=read(dir,'decisions'), proof=read(dir,'matched')
const prev=read(prior,'far'), world=read(prior,'world')
const actor='npc_b', site=world.sites[proof.site-1], index=prev.people.findIndex(p=>p.actor===actor)
const last=prev.paths[actor].at(-1)[0], tail=rows.filter(r=>r.sec>=last)
assert.equal(proof.field_sha,world.field_sha)
assert.equal(proof.seconds,world.seconds)
assert.equal(tail.length,world.seconds-last)
const moves=c=>['walk','run','climb'].includes(c.action)
const sum=items=>items.reduce((a,b)=>a+b,0)
const mass=(r,test)=>r.options?sum(r.options.filter(test).map(c=>c.probability)):null
const counts=arr=>Object.fromEntries(Object.entries(Object.groupBy(arr,x=>x)).map(([k,v])=>[k,v.length]))
const range=arr=>[Math.min(...arr),Math.max(...arr)]
const at=t=>rows[t-rows[0].sec]
const position=r=>prev.trial[r.sec].positions[index]
const separation=r=>Math.hypot(position(r)[0]-site.x,position(r)[1]-site.z)
const trace=rows.map(r=>{
  const frame=prev.trial[r.sec]
  assert.deepEqual(position(r),r.view.p)
  assert.equal(frame.actions[index],r.final.action)
  for(const c of r.options??[]){
    assert(Math.abs(c.score-(c.priority+c.learned-c.penalty+c.prior))<1e-9)
    assert(Math.abs(c.penalty-(c.forecast_H??c.node_H)/c.threshold)<1e-9)
  }
  if(r.options?.length) assert(Math.abs(mass(r,()=>true)-1)<1e-9)
  return {sec:r.sec,distance:separation(r),heading:r.view.heading,width:r.view.width,
    open:r.view.open,physical:r.view.clear.filter(c=>c.step && c.status==='performed').length,
    generated_steps:r.generated?.filter(s=>s.startsWith('step_')).length??null,options:r.options?.length??null,
    mobile:r.options?.filter(moves).length??null,P_move:mass(r,moves),P_scan:mass(r,c=>c.action==='scan'),
    P_rest:mass(r,c=>c.action==='rest'),food_H:r.food_H,home_H:r.home_H,active_H:r.active_H,
    family:r.family,chosen:r.chosen,method:r.final.method,action:r.final.action,rule:r.final.rule}
})
function csv(name,items){
  const fields=Object.keys(items[0])
  const quote=x=>x==null?'':'"'+String(x).replaceAll('"','""')+'"'
  fs.writeFileSync(join(dir,name+'.csv'),[fields.join(','),...items.map(row=>fields.map(key=>quote(row[key])).join(','))].join('\r\n')+'\r\n')
}
csv('timeline',trace)
csv('candidates',rows.flatMap(r=>(r.options??[]).map(c=>({sec:r.sec,family:r.family,loop_H:r.loop_H,chosen:c.method===r.chosen,...c}))))
const choices=tail.filter(r=>r.options?.length)
const viewChecks=tail.flatMap(r=>r.view.clear)
const entry=at(last-1)
const [x,z]=position(entry)
const wrap=angle=>(angle+540)%360-180
const byFamily=Object.fromEntries(Object.entries(Object.groupBy(choices,r=>r.family)).map(([family,group])=>{
  const options=group.flatMap(row=>row.options)
  return [family,{first:group[0].sec,last:group.at(-1).sec,
    max_node_H:Math.max(...options.map(c=>c.node_H)),
    max_forecast_H:Math.max(...options.map(c=>c.forecast_H??0)),
    max_penalty:Math.max(...options.map(c=>c.penalty))}]
}))
const switches=tail.filter((r,i)=>!i||r.family!==tail[i-1].family)
const snapshot=r=>({sec:r.sec,family:r.family,food_H:r.food_H,home_H:r.home_H,active_H:r.active_H,
  arrival_H:r.options?.find(c=>c.method==='goal_arrival:home')?.forecast_H??null})
const report={actor,last,site:proof.site,plant:site,matched_seconds:proof.seconds,position:proof.stop,
  separation:separation(at(last)),time_steps:tail.length,
  entry:{stem_angle:wrap(Math.atan2(site.x-x,site.z-z)*180/Math.PI-entry.view.heading),
    turn:wrap(at(last).view.heading-entry.view.heading),
    selected:entry.options.find(c=>c.method===entry.chosen),result:at(last).last_result},
  first_options:at(last).options,
  switches:switches.map(snapshot),byFamily,
  checkpoints:[1200,1800,2400,3000,3267,3599].filter(t=>t<proof.seconds).map(t=>snapshot(at(t))),
  before:trace.filter(t=>t.sec>=last-4 && t.sec<=last+3),
  actions:counts(tail.map(r=>r.final.action)),methods:counts(tail.map(r=>r.final.method)),
  rules:counts(tail.map(r=>r.final.rule??'none')),capacity:counts(tail.map(r=>r.capacity)),
  triggered:tail.filter(r=>r.final.fixed).length,choices:choices.length,
  non_draw:counts(tail.filter(r=>!r.options?.length).map(r=>r.final.method)),
  replaced:choices.filter(r=>r.chosen!==r.final.method).length,
  motion_available:choices.filter(r=>r.options.some(moves)).length,
  motor_costs:choices.flatMap(r=>r.motor).filter(c=>c.cost!=null).length,
  directions:viewChecks.length,physical_step:viewChecks.filter(c=>c.step).length,
  physical_probe:viewChecks.filter(c=>c.probe).length,body_performs:viewChecks.filter(c=>c.status==='performed').length,
  image_open:sum(tail.map(r=>r.view.open)),widths:counts(tail.map(r=>r.view.width)),
  clearance:range(tail.flatMap(r=>r.view.range).filter(x=>x!=null)),
  families:counts(choices.map(r=>r.family)),food_H:range(tail.map(r=>r.food_H)),home_H:range(tail.map(r=>r.home_H)),
  options:counts(choices.map(r=>r.options.map(c=>c.method).join(','))),
  mean_mass:Object.fromEntries(['scan','rest'].map(action=>[action,sum(choices.map(r=>mass(r,c=>c.action===action)))/choices.length])),
  ablations:rows.filter(r=>r.ablation).map(r=>({sec:r.sec,...r.ablation}))}
fs.writeFileSync(join(dir,'summary.json'),JSON.stringify(report,null,2)+'\n')
console.log({actor,last,draws:report.choices,mobile:report.motion_available,
  actions:report.actions,physical:report.physical_step,open:report.image_open,byFamily})
// Embed numeric samples only. The two cameras are the same pose and optics.
function inspect(){
  const at=id=>document.getElementById(id)
  const number=x=>x==null?'—':Number(x.toFixed(4)).toString()
  for (const [id,panels] of Object.entries(views)) {
    const canvas=at(id)
    canvas.width=panels[0][0].length*2
    canvas.height=panels[0].length
    const ctx=canvas.getContext('2d')
    panels.forEach((rows,i)=>rows.forEach((row,y)=>row.forEach((color,x)=>{
      ctx.fillStyle='#'+color.toString(16).padStart(6,'0')
      ctx.fillRect(i*row.length+x,y,1,1)
    })))
  }
  function show(second){
    const row=observations[second-observations[0].sec]
    at('seek').value=second
    at('sec').textContent=second+' 秒'
    at('state').textContent='選択　'+row.final.method+'　｜　食料 H '+number(row.food_H)+'　｜　帰還 H '+number(row.home_H)
    at('sight').textContent='画像で歩ける方向　'+row.view.open+'/5　｜　実際に歩ける方向　'+row.view.clear.filter(c=>c.step&&c.status==='performed').length+'/5'
    const body=at('scores')
    body.replaceChildren()
    for(const c of row.options??[]){
      const tr=body.insertRow()
      if(c.method===row.chosen) tr.className='choice'
      for(const v of [c.method,number(c.priority),number(c.node_H),number(c.forecast_H),number(c.penalty),
        number(c.score),number(c.probability*100)+'%']) tr.insertCell().textContent=v
    }
    at('empty').hidden=!!row.options?.length
  }
  at('seek').min=observations[0].sec
  at('seek').max=observations.at(-1).sec
  at('seek').oninput=e=>show(+e.target.value)
  for(const t of [start-2,start-1,start,start+3,1200,1800,2400,3000,3140,3267,3599]){
    if(t>observations.at(-1).sec) continue
    const b=document.createElement('button')
    b.textContent=t
    b.onclick=()=>show(t)
    at('jump').append(b)
  }
  show(start)
}
const views={before:read(dir,'actual'),after:read(dir,'without-stem')}
const payload=JSON.stringify(rows.map(r=>({sec:r.sec,food_H:r.food_H,home_H:r.home_H,view:r.view,options:r.options,chosen:r.chosen,final:r.final}))).replaceAll('<','\\u003c')
fs.writeFileSync(join(dir,'inspect.html'),`<!doctype html><html lang="ja"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>四軒村　Bの停止を追う</title>
<style>body{font:16px/1.6 sans-serif;max-width:1040px;margin:auto;padding:20px;color:#15393d;background:#faf9f2}
h1{font-size:25px} h2{font-size:20px} small{color:#455f5b}main{display:flex;gap:16px}section{flex:1;min-width:0}
canvas{width:100%;image-rendering:pixelated}table{border-collapse:collapse;width:100%;background:white;font:15px/1.6 monospace}
td,th{text-align:right;white-space:nowrap;border-bottom:1px solid #c6d5d3;padding:6px}td:first-child,th:first-child{text-align:left}
th{background:#234a52;color:white}.choice{background:#fbe5af}input{width:100%;accent-color:#008075}
button{font:inherit;border:1px solid #88a9a5;background:white;border-radius:5px;padding:3px 10px;margin:2px;cursor:pointer}
button:hover,button:focus{background:#d8ebe6}article{overflow:auto}p{margin:9px 0}output{color:#097365}</style>
<h1>四軒村　／　Bが止まったときの視界</h1>
<main><section>1,093 秒　幹あり<canvas id="before"></canvas></section>
<section>同じ姿勢　幹だけを除外<canvas id="after"></canvas></section></main>
<small>上は停止時の左右パネルをCPUで再描画した固定画像です。右側の比較画像は本人に渡していません。</small>
<h2>判断の記録　<output id="sec"></output></h2><div id="jump"></div>
<input aria-label="経過秒" id="seek" type="range"><p id="state"></p><p id="sight"></p>
<article><table><thead><tr><th>候補</th><th>優先度</th><th>手段H</th><th>指定H</th><th>H減点</th><th>得点</th><th>選択確率</th></tr></thead><tbody id="scores"></tbody></table></article>
<p id="empty">この秒は移動候補の抽選を通っていません。</p>
<small>黄色は抽選された手段。指定Hがあれば手段Hに優先します。得点は優先度に学習分・観測の補正を加え、H減点を引いた値です。実際の通行は世界側の0.5 LWの歩行検査です。</small>
<script>const views=${JSON.stringify(views)},observations=${payload},start=${last};(${inspect.toString()})()</script></html>`)
