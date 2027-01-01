// Offline comparison. Only the simulator decides which actions to take.
const fs=require('node:fs'), {join}=require('node:path'), assert=require('node:assert/strict')
const [dir,audit,gapFile,turnDir=dir]=process.argv.slice(2)
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'))
const baseline=read(join(audit,'summary.json'))
const gaps=read(gapFile)
const rows={collision:read(join(dir,'collision.json')),turn:read(join(turnDir,'turn.json')),
  gradient:read(join(dir,'gradient.json'))}
const start=baseline.last-1
const prior=read(join(audit,'decisions.json')).filter(r=>r.sec>=start).slice(0,rows.turn.length)
const branch=rows.turn[0]
const same=(p,q)=>p[0]===q[0]&&p[1]===q[1]
const center=[baseline.plant.x,baseline.plant.z]
const distance=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1])
const initial=prior[0].view.p
for(const group of Object.values(rows)){
  assert.equal(group.length,prior.length)
  assert.deepEqual(group[0].view.p,initial)
  assert.equal(group[0].view.heading,prior[0].view.heading)
  for(const [i,r] of group.entries()){
    assert.equal(r.sec,start+i)
    if(i>0)assert.deepEqual(r.view.p,group[i-1].position_after)
    if(!r.options)continue
    assert.equal(new Set(r.options.map(c=>c.method)).size,r.options.length)
    assert(Math.abs(r.options.reduce((v,c)=>v+c.probability,0)-1)<1e-9)
  }
}
assert.deepEqual(rows.collision[0].options,prior[0].options)
assert.deepEqual(branch.options,prior[0].options)
assert.equal(branch.steer.method,prior[0].chosen)
assert.equal(branch.stride.first,baseline.entry.turn)
function metrics(group){
  const tail=group.slice(1)
  const checked=group.filter(r=>r.stride?.turn)
  return {actions:group.slice(0,2).map(r=>r.steer.method),at1093:group[0].position_after,
    center_distance:distance(group[0].position_after,center),open:tail[0].view.open,
    mobile:tail[0].options.filter(c=>['walk','climb','run'].includes(c.action)).length,
    moved:tail.filter(r=>!same(r.view.p,r.position_after)).length,closed:tail.filter(r=>!r.view.open).length,
    checks:checked.length,revised:checked.filter(r=>r.stride.first!==r.stride.selected).length,
    walk_without_motion:group.filter(r=>r.steer.action==='walk'&&same(r.view.p,r.position_after)).length,
    end_H:tail.at(-1).food_H,end:tail.at(-1).position_after}
}
const summary={actor:baseline.actor,start,until:prior.at(-1).sec,frames_after_step:prior.length-1,
  site:baseline.site,initial,center,turn_step:branch.stride,applied_heading:branch.steer.heading,
  prior:{position:baseline.position,open:prior[1].view.open,center_distance:baseline.separation,
    p_left:baseline.entry.selected.probability,moved:prior.slice(1).filter(r=>!same(r.view.p,baseline.position)).length},
  trials:Object.fromEntries(Object.entries(rows).map(([k,v])=>[k,metrics(v)])),
  gaps:gaps.map(({gap,width,profile,options,fits,straight_prior,opening_mass,front_mass,trial_path})=>
    ({gap,width,profile,options,fits,straight_prior,opening_mass,front_mass,verified_steps:trial_path.length-1}))}
fs.writeFileSync(join(dir,'comparison.json'),JSON.stringify(summary,null,2)+'\n')
console.log(summary.trials,summary.turn_step)

// Local diagram of the measured displacement. The circles use the
// existing oak and body radii in LW units, rounded for display.
const colors={old:'#b34943',collision:'#9b6d28',turn:'#077668',gradient:'#2655bd'}
const label=(x,y,t,col='#21323a',sz=15,weight=500)=>`<text x="${x}" y="${y}" font-size="${sz}" font-weight="${weight}" fill="${col}">${t}</text>`
const line=(a,b,color,w=3,dash='')=>`<line x1="${a[0]}" y1="${a[1]}" x2="${b[0]}" y2="${b[1]}" stroke="${color}" stroke-width="${w}" stroke-dasharray="${dash}" stroke-linecap="round"/>`
const dot=([x,y],r,c,stroke=c,opacity=1)=>`<circle cx="${x}" cy="${y}" r="${r}" fill="${c}" fill-opacity="${opacity}" stroke="${stroke}" stroke-width="1.5"/>`
const project=p=>[206+270*(p[0]-center[0]),275-270*(p[1]-center[1])]
const [root,origin]=[center,initial].map(project)
const stem=(p,k)=>dot(p,.425*k,'#f0e6dc','#bda391')+dot(p,.225*k,'#7a5139')
let art=label(38,49,'幹に入る直前の B',undefined,25,700)+label(38,80,'1,092 秒の観測位置から。点は身体の中心。上が +Z。')
art+=label(38,133,'幹と身体が重なる範囲','#845735')+stem(root,270)
art+=line(origin,project(baseline.position),colors.old,3,'5 6')+dot(project(baseline.position),6,'white',colors.old)
art+=label(100,430,'旧版　幹に侵入',colors.old,16,700)
art+=dot(origin,7,'white','#273e50')+label(origin[0]-14,origin[1]+32,'開始')
const plot=(k,n)=>{let prev=origin;for(const row of rows[k].slice(0,n)){
 const next=project(row.position_after)
 if(!same(prev,next)){art+=line(prev,next,colors[k])+dot(next,5,colors[k])}
 prev=next
}}
plot('turn',1)
plot('gradient',2)
art+=label(321,187,'側方確認で左 56.25° へ',colors.turn,16,700)+label(402,457,'見回し後、高ρで通路へ',colors.gradient,16,700)
const panel=gap=>gaps.filter(t=>t.width===128&&t.gap===gap)
art+=label(650,49,'木と木の隙間',undefined,25,700)+label(650,80,'同じ画像を 7 方向と 73 方向に分解。身体の直径は 0.40 LW。')
for(const [i,gap] of [.30,.65,1.20].entries()){
 const x=654,y=157+i*124, [lo,hi]=panel(gap), zoom=55
 const xy=[846,y]
 for(const sign of [-1,1])art+=stem([xy[0]+sign*zoom*(gap/2+.225),y],zoom)
 art+=label(x,y+5,gap.toFixed(2)+' LW',undefined,17,700)
 if(hi.options){art+=line([xy[0],y+46],[xy[0],y-46],colors.turn)}
 art+=dot(xy,.2*zoom,hi.fits?colors.turn:colors.old,undefined,.85)
 art+=label(940,y-8,'低ρ　通路候補 '+lo.options)+label(940,y+22,'高ρ　通路候補 '+hi.options,hi.fits?colors.turn:colors.old,16,700)
}
art+=line([619,28],[619,475],'#d9e0df',1)+line([38,490],[1138,490],'#d9e0df',1)
art+=label(38,525,'物理判定だけを加えた場合は元の一歩が阻まれ、同じ位置に留まった。淡い円は幹の半径に身体の半径を足した範囲。','#54616a',14)
fs.writeFileSync(join(dir,'comparison.svg'),`<svg xmlns="http://www.w3.org/2000/svg" width="1176" height="555" viewBox="0 0 1176 555" font-family="Yu Gothic UI,Meiryo,sans-serif"><rect width="100%" height="100%" fill="#fafaf7"/>${art}</svg>`)
