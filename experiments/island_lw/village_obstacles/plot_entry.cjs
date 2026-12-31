// Plot only the recorded movement of A. The doorway and arrival circle are
// post-hoc annotations from the village geometry and the configured house rule.
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const {createCanvas} = require('@napi-rs/canvas');
const {read, run, solid, house, door, wall, margin} = require('./house_a_geometry.cjs');
const arrivalRadius = .48; // A's house radius (0.6 LW) × arrival_fraction (0.8)
const distance = ([x,z],[u,v]) => Math.hypot(x-u,z-v);

function trajectory(raw,title,color) {
  for(const key of ['source_sha','geometry_sha','seed','mode','seconds'])
    assert.equal(raw[key],run[key],key);
  assert.equal(raw.resolved.length,run.seconds);
  const actor = raw.people.findIndex(p=>p.actor==='npc_a');
  const start = raw.people[actor].deposits.at(-1).t;
  const steps = raw.resolved.map(f=>f.paths[actor]);
  const position = t=>t===raw.seconds ? steps.at(-1).at(-1) : steps[t][0];
  const length = raw.resolved.slice(start).reduce((sum,f)=>sum+f.travel[actor],0);
  const times = Array.from({length:raw.seconds-start+1},(_,i)=>i+start);
  const toHome = t=>distance(position(t),house);
  // As in configured_house_plan!, allow for roundoff at the stopping radius.
  const arrival = times.find(t=>toHome(t)<=arrivalRadius+8*Number.EPSILON*Math.abs(house[1]));
  const nearest = times.reduce((a,b)=>toHome(a)<=toHome(b)?a:b);
  return {title,color,start,steps,position,length,arrival,nearest,toHome};
}
const before=trajectory(run,'変更前','#294fb0');
const after=trajectory(read('entry-a'),'A のみ変更','#007c68');
const focus=read('entry-a-views').filter(r=>r.actor==='npc_a' && r.entry);
const from=focus[0].sec, to=after.arrival;
assert.deepEqual([before.start,after.start,before.arrival,from,to],[376,376,undefined,382,386]);
assert.deepEqual(before.steps.slice(0,from),after.steps.slice(0,from));
assert.deepEqual(before.position(from),after.position(from));
assert.deepEqual(focus.map(r=>r.sec),[382,383,384,385]);
assert(focus.every(r=>r.entry.rho==='fine'));
assert(after.steps.slice(to).flat().every(p=>distance(p,after.position(to))===0));
const canvas = createCanvas(1950,1530), c = canvas.getContext('2d');
c.scale(1.5,1.5);
c.lineJoin = c.lineCap = 'round';
const ink='#183348', muted='#506679', gold='#915708', arrivalFill='#fff2d5', wallColor='#657789';
function text(str,x,y,size=16,color=ink,bold=false,align='left',halo=false) {
  c.font=(bold?'bold ':'')+size+'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  c.textAlign=align;
  c.textBaseline='middle';
  if(halo){c.lineWidth=5;c.strokeStyle='white';c.strokeText(str,x,y);}
  c.fillStyle=color;
  c.fillText(str,x,y);
}
function rect(x,y,w,h,color) {
  c.fillStyle=color;
  c.fillRect(x,y,w,h);
}
function circle([x,y],radius,fill,stroke) {
  c.beginPath();
  c.arc(x,y,radius,0,Math.PI*2);
  c.fillStyle=fill;
  c.fill();
  if(stroke){c.strokeStyle=stroke;c.lineWidth=1.5;c.stroke();}
}
function line([x,y],[u,v],color,width=1) {
  c.beginPath();
  c.moveTo(x,y);
  c.lineTo(u,v);
  c.strokeStyle=color;
  c.lineWidth=width;
  c.stroke();
}
function marker([x,y],label,dx,dy,color) {
  line([x,y],[x+dx,y+dy],color,1.5);
  circle([x,y],7,color,'white');
  text(label,x+dx,y+dy+Math.sign(dy)*9,16,color,true,'center',true);
}

// Identical projection in each pair of panels, north up.
const width=606;
function projection(height,center,scale,unit) {
  // Keep both runs in frame even if the second walk strays farther.
  for(const {steps,start} of [before,after]){
    const paths = unit===1 ? steps.slice(start) : steps.slice(from,to);
    for(const [x,z] of paths.flat())
      scale=Math.min(scale,(width/2-45)/Math.abs(x-center[0]),(height/2-38)/Math.abs(z-center[1]));
  }
  return {height,center,scale,unit};
}
const fullMap=projection(399,[-3.38,7.95],65,1);
const detailMap=projection(319,[-2.65,7.40],130,.5);
function map(left,top,{height,center,scale,unit}) {
  const point=([x,z])=>[left+width/2+(x-center[0])*scale,top+height/2+(center[1]-z)*scale];
  c.save();
  c.beginPath();
  c.rect(left,top,width,height);
  c.clip();
  rect(left,top,width,height,'white');
  const [x0,y0]=point([0,0]), spacing=scale*unit;
  for(let x=x0-Math.floor((x0-left)/spacing)*spacing;x<left+width;x+=spacing)
    line([x,top],[x,top+height],'#e6edf2');
  for(let y=y0-Math.floor((y0-top)/spacing)*spacing;y<top+height;y+=spacing)
    line([left,y],[left+width,y],'#e6edf2');
  for(const extra of [margin,0])for(const o of solid)
    circle(point([o.x,o.z]),(o.radius+extra)*scale,extra?'#dfe7ed':o.kind==='house'?wallColor:'#90a0ae');
  circle(point(house),arrivalRadius*scale,arrivalFill,gold);
  const [x,y]=point(house);
  circle([x,y],3.5,gold);
  text('自宅',x,y-(unit===1?16:24),16,gold,true,'center');
  const scaleY=top+height-21;
  line([left+20,scaleY],[left+20+spacing,scaleY],ink,2);
  for(const x of [left+20,left+20+spacing])line([x,scaleY-4],[x,scaleY+4],ink,2);
  text(unit+' LW',left+20+spacing/2,scaleY-14,14,ink,true,'center',true);
  return point;
}
function trace(trial,point,from,to,zoom) {
  const {color,steps}=trial;
  for(let t=from;t<to;t++)for(let i=1;i<steps[t].length;i++){
    const a=point(steps[t][i-1]),b=point(steps[t][i]);
    line(a,b,color,zoom?4:2.4);
    if(zoom && distance(a,b)>38){
      const angle=Math.atan2(b[1]-a[1],b[0]-a[0]);
      const x=.42*a[0]+.58*b[0],y=.42*a[1]+.58*b[1];
      for(const s of [-1,1])
        line([x,y],[x-10*Math.cos(angle+s*.6),y-10*Math.sin(angle+s*.6)],color,3.4);
    }
  }
}
rect(0,0,1300,1020,'#f2f6f8');
text('A の帰宅経路と玄関前の動き',30,33,28,ink,true);
text('四軒村   /   seed '+run.seed+'   /   '+run.seconds+' 秒     •     北が上',1270,34,16,muted,false,'right');
text('376 秒の荷下ろしから 382 秒までの経路は一致。右の試行では自宅付近で A の ρ を高め、観測した奥行きから入口を探す設定を使った。',31,75,17,muted);
for(const [i,trial] of [before,after].entries()){
  const {title,color,length,start,position,nearest,arrival,toHome}=trial;
  const left=30+i*634;
  text(title,left,118,21,color,true);
  text(arrival==null ? run.seconds+' 秒まで未到着' : arrival+' 秒に到着（荷下ろしから '+(arrival-start)+' 秒）',left+130,118,18,ink,true);
  text('移動 '+length.toFixed(2)+' LW',left+width,118,18,color,true,'right');
  const full=map(left,142,fullMap);
  c.globalAlpha=.65;
  trace(trial,full,start,run.seconds,false);
  c.globalAlpha=1;
  trace(trial,full,from,to,true);
  marker(full(position(start)),start+' 秒  荷下ろし',32,11,color);
  marker(full(position(from)),from+' 秒',61,-11,color);
  if(arrival==null)marker(full(position(nearest)),nearest+' 秒',113,-12,color);
  const lastPoint=full(position(run.seconds));
  marker(lastPoint,arrival?arrival+' 〜 '+run.seconds+' 秒':run.seconds+' 秒',arrival?150:62,-28,color);
  c.restore();

  text('玄関付近　'+from+' 〜 '+to+' 秒',left,574,19,ink,true);
  text(to+' 秒　自宅中心まで '+toHome(to).toFixed(3)+' LW',left+width,574,16,color,true,'right');
  const zoom=map(left,599,detailMap);
  const jamb=n=>zoom([wall(n).x,wall(n).z]);
  c.setLineDash([4,5]);
  line(jamb(4),jamb(38),gold,2);
  c.setLineDash([]);
  const [dx,dy]=zoom(door);
  line([dx,dy],[dx-66,dy+38],gold,1.5);
  text('玄関',dx-85,dy+42,16,gold,true,'center',true);
  trace(trial,zoom,from,to,true);
  for(let t=from;t<=to;t++)circle(zoom(position(t)),5,color,'white');
  marker(zoom(position(from)),from+' 秒',33,-22,color);
  marker(zoom(position(to-1)),(to-1)+' 秒',14,27,color);
  if(arrival==null)marker(zoom(position(to)),to+' 秒',-46,-24,color);
  else marker(zoom(position(to)),to+' 秒',-18,-24,color);
  c.restore();
}
circle([42,957],10,arrivalFill,gold);
text('到着圏（自宅中心から '+arrivalRadius+' LW 以内）',63,957,16,ink,true);
circle([469,957],12,'#dfe7ed');
circle([469,957],6,wallColor);
text('障害物と身体半径 '+margin.toFixed(2)+' LW 分の余白',491,957,16,muted);
line([882,957],[912,957],ink,4);
text('太線が拡大した区間。下段の点は 1 秒ごとの位置。',925,957,15,muted);
text('変更前の最接近は '+before.nearest+' 秒で、自宅中心まで '+before.toHome(before.nearest).toFixed(3)+' LW。到着と最接近は 1 秒ごとの位置で判定。破線は作図用に玄関の両端を結んだ線。',31,993,15,muted);
fs.writeFileSync(path.join(__dirname,'entry.png'),canvas.toBuffer('image/png'));
for(const {title,start,length,arrival,toHome} of [before,after])
  console.log({title,start,length,arrival,from,to,distanceAtEndOfZoom:toHome(to)});
