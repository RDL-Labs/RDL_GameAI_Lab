// From the connected recording only. The post hoc sweep is never sent to LW.
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const {createCanvas} = require('@napi-rs/canvas');
const {actor, start, run, poses, steps, solid, house, door, clearance, margin, straight, read}=require('./house_a_geometry.cjs');
const eye=read('parameters').eye;
const best = straight.reduce((a,b)=>clearance(a.p,house)>clearance(b.p,house)?a:b);
const next = steps[best.sec].at(-1);
function turn([x,z]){
  return (Math.atan2(x-best.p[0],z-best.p[1])*180/Math.PI-best.heading+540)%360-180;
}
assert.deepEqual([start,best.sec,run.seconds],[376,510,600]);
assert.deepEqual(best.p,steps[best.sec][0]);
assert(clearance(next,house)<0 && turn(house)>45 && turn(house)<90);
assert.deepEqual(best.probes.map(p=>[p.angle,p.clear]),[[-90,true],[-45,false],[0,true],[45,false],[90,false]]);
const length = run.resolved.slice(start).reduce((sum,f)=>sum+f.travel[actor],0);
const canvas = createCanvas(1950,1230), c = canvas.getContext('2d');
c.scale(1.5,1.5);
c.lineCap='round';
const ink='#183348', muted='#506679', grid='#e5ecf0', wallColor='#647483';
const ok='#00836c', blocked='#bd3d3f', gold='#a36500', blue='#1249aa';
function text(str,x,y,size=16,color=ink,bold=false,align='left',halo=false){
  c.font=(bold?'bold ':'')+size+'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  c.textAlign=align;
  c.textBaseline='middle';
  if(halo){ c.strokeStyle='white'; c.lineWidth=5; c.strokeText(str,x,y); }
  c.fillStyle=color;
  c.fillText(str,x,y);
}
function rect(x,y,w,h,color){
  c.fillStyle=color;
  c.fillRect(x,y,w,h);
}
function dot([x,y],r,color){
  c.beginPath();
  c.arc(x,y,r,0,Math.PI*2);
  c.fillStyle=color;
  c.fill();
}
function line([x,y],[u,v],color,width=1,dash=[]){
  c.beginPath();
  c.moveTo(x,y);
  c.lineTo(u,v);
  c.strokeStyle=color;
  c.lineWidth=width;
  c.setLineDash(dash);
  c.stroke();
  c.setLineDash([]);
}
function arrow([x,y],[u,v],color,width){
  const a = Math.atan2(v-y,u-x);
  line([x,y],[u,v],color,width);
  for(const s of [-1,1])
    line([u,v],[u-width*2.4*Math.cos(a+s*.53),v-width*2.4*Math.sin(a+s*.53)],color,width);
}
// Both panels preserve aspect ratio, with positive LW z pointing north.
function map(left,width,west,north,scale,spacing,visual=false){
  const top=145, height=492;
  const point=([x,z])=>[left+(x-west)*scale,top+(north-z)*scale];
  c.save();
  c.beginPath();
  c.rect(left,top,width,height);
  c.clip();
  rect(left,top,width,height,'white');
  for(let x=Math.ceil(west/spacing)*spacing;x<west+width/scale;x+=spacing)
    line(point([x,north]),point([x,north-height/scale]),grid);
  for(let z=Math.floor(north/spacing)*spacing;z>north-height/scale;z-=spacing)
    line(point([west,z]),point([west+width/scale,z]),grid);
  for(const extra of (visual?[0]:[margin,0]))for(const o of solid){
    if(visual && (o.height<eye || o.kind==='fire'))continue;
    dot(point([o.x,o.z]),(o.radius+extra)*scale,extra?'#e0e7ec':o.kind==='house'?wallColor:'#8a9ba9');
  }
  const scaleY=top+height-22;
  line([left+22,scaleY],[left+22+spacing*scale,scaleY],ink,2);
  for(const x of [left+22,left+22+spacing*scale])line([x,scaleY-4],[x,scaleY+4],ink,2);
  text(spacing+' LW',left+22+spacing*scale/2,scaleY-15,13,ink,true,'center');
  return point;
}
function label(str,[x,y],dx,dy,color=ink,align='center'){
  text(str,x+dx,y+dy,16,color,true,align,true);
}
rect(0,0,1300,820,'#f2f6f8');
text('A の帰宅経路と玄関前の通行判定',30,34,29,ink,true);
text('四軒村   /   障害物接続・帰宅補正あり     •     北が上',1270,36,16,muted,false,'right');
text('荷下ろし後、自宅の中心まで直進できた観測時点は '+straight.length+' 回。障害物との余裕が最大の 510 秒（'+clearance(best.p,house).toFixed(3)+' LW）でも、中心方向は歩行検査の 2 本の間にあった。',31,77,17,muted);
text('376 〜 600 秒　実際の移動',30,121,20,ink,true);
text(length.toFixed(2)+' LW',602,121,19,blue,true,'right');
text('510 秒　玄関付近の拡大',630,121,20,ink,true);
text('各方向の検査距離  1 LW',1270,121,16,muted,false,'right');
const route=map(30,572,-6.89,11.02,79,1);
const colors=['#00908a','#765baf',blue];
for(let t=start;t<run.seconds;t++){
  const color=colors[t<428?0:t<best.sec?1:2];
  c.globalAlpha=.72;
  for(let i=1;i<steps[t].length;i++)line(route(steps[t][i-1]),route(steps[t][i]),color,2.25);
  c.globalAlpha=1;
  if([382,389,407,435,461,481,518,552,578,598].includes(t))
    arrow(route(steps[t][0]),route(steps[t].at(-1)),color,3);
}
label('自宅',route(house),0,0);
for(const [p,str,dx,dy,color,align] of [
  [steps[start][0],'376 秒  荷下ろし',27,26,colors[0],'right'],
  [steps[428][0],'428 秒',78,30,colors[1]],
  [best.p,'510 秒',89,-14,blue],
  [steps.at(-1).at(-1),'600 秒',35,-42,blue]
]){
  const [x,y]=route(p);
  line([x,y],[x+dx,y+dy],color,1.6);
  dot([x,y],8,'white');
  dot([x,y],5.8,color);
  label(str,[x,y],dx,dy+(dy>0?9:-8),color,align);
}
c.restore();
for(const [i,str] of ['376 〜 428 秒','428 〜 510 秒','510 〜 600 秒'].entries()){
  const x=43+188*i;
  line([x,665],[x+31,665],colors[i],3.5);
  text(str,x+41,665,15,muted,true);
}
const zoom=map(630,640,-4.41,8.61,176,.5);
const origin=zoom(best.p);
const offsets=[ [17,16],[0,20],[-15,16],[-28,16],[-17,-20] ];
best.probes.forEach(({angle,clear},i)=>{
  const rad=(best.heading+angle)*Math.PI/180;
  const end=[best.p[0]+Math.sin(rad),best.p[1]+Math.cos(rad)];
  assert.equal(clearance(best.p,end)>0,clear);
  const [x,y]=zoom(end), color=clear?ok:blocked;
  line(origin,[x,y],color,3,clear?[]:[6,5]);
  if(clear)dot([x,y],5,color);
  else for(const s of [-1,1])line([x-5,y-s*5],[x+5,y+s*5],color,3);
  label((angle>0?'+':'')+angle+'°',[x,y],...offsets[i],color);
});
line(origin,zoom(house),gold,3.4,[10,5]);
dot(zoom(house),5,gold);
label('自宅中心',zoom(house),-4,-25,gold);
const doorPoint=zoom(door);
line([doorPoint[0]-50,doorPoint[1]+32],doorPoint,ink,1.3);
label('玄関',doorPoint,-67,34);
label('壺',zoom([-2.4,8.32]),0,0,muted);
arrow(origin,zoom(next),blue,5);
dot(origin,10,'white');
dot(origin,7,blue);
label('510 秒',origin,16,-5,blue,'left');
label('511 秒',zoom(next),-3,24,blue);
label('中心へ +'+turn(house).toFixed(1)+'°',origin,27,-58,gold,'left');
label('実際の一歩 +'+turn(next).toFixed(2)+'°',origin,50,25,blue,'left');
c.restore();
for(const [x,color,str,dash] of [[641,ok,'通行可',[]],[760,blocked,'通行不可',[6,5]],[897,blue,'実移動',[]],[1020,gold,'中心への直線（事後検査）',[10,5]]]){
  line([x,665],[x+32,665],color,3.5,dash);
  text(str,x+42,665,15,muted,true);
}
line([30,701],[1270,701],'#ccd8df');
text('右45° は壁、右90° は壺に遮られる。右33.75° へ一歩進んだ 511 秒には、自宅中心への直線も壁にかかった。',30,734,18,ink,true);
dot([41,781],11,'#e0e7ec');
dot([41,781],5,wallColor);
text('灰色は障害物、薄い帯は身体半径 '+margin.toFixed(2)+' LW 分。角度は A の正面を 0° とし、右回りを正とする。金色の線は A の観測記録に含まれない。',61,781,16,muted);
fs.writeFileSync(path.join(__dirname,'house_a.png'),canvas.toBuffer('image/png'));
console.log('Direct sweep clear at',straight.map(r=>r.sec),'max clearance',clearance(best.p,house));

// A sight line can reach the far wall where a body's path is blocked.
const trace=read('house-a').find(r=>r.sec===best.sec);
function along(p,yaw,d){
  const rad=yaw*Math.PI/180;
  return [p[0]+Math.sin(rad)*d,p[1]+Math.cos(rad)*d];
}
rect(0,0,1300,820,'#f2f6f8');
text('玄関を見通せたとき、歩ける方向はどう決まったか',30,34,27,ink,true);
text('四軒村   /   A の帰宅     •     北が上',1270,36,16,muted,false,'right');
text('左は実際の視線。右はその 1 秒後の身体の通行判定。各時点の正面を 0° とし、右回りを正とする。',31,77,17,muted);
text('510 秒　視線は奥の壁に届く',30,121,20,ink,true);
text('511 秒　右 90° の一歩は候補から外れる',660,121,20,ink,true);
const view=map(30,610,-4.68,9.13,198,.5,true);
for(const r of trace.rays){
  const end=view(along(best.p,best.heading+r.angle,r.distance));
  const through=r.angle===60||r.angle===90;
  line(view(best.p),end,through?ok:'#c0ccd6',through?3.5:1.8);
  if(through){
    dot(end,5.5,ok);
    label('+'+r.angle+'°  '+r.distance.toFixed(2)+' LW',end,r.angle===60?20:0,r.angle===60?27:-30,ok);
  }
}
dot(view(best.p),8,blue);
label('A',view(best.p),20,8,blue);
label('玄関',view(door),17,31,ink);
c.restore();
const foot=map(660,610,-4.47,8.68,204,.5);
const at=poses.find(o=>o.sec===511);
const short=along(at.p,at.heading+90,.5), far=along(at.p,at.heading+90,1);
assert(clearance(at.p,far)<0 && clearance(at.p,short)>0 && clearance(short,house)>0);
const arrive=short.map((v,i)=>house[i]+.48*(v-house[i])/Math.hypot(short[0]-house[0],short[1]-house[1]));
dot(foot(house),.48*204,'#edf7f4');
dot(foot(house),4,ink);
label('到着圏',foot(house),0,-25);
line(foot(short),foot(far),blocked,3,[6,5]);
for(const s of [-1,1]){
  const [x,y]=foot(far);
  line([x-5,y-s*5],[x+5,y+s*5],blocked,3);
}
label('1 LW の検査先',foot(far),20,-9,blocked,'left');
line(foot(at.p),foot(short),ok,4,[7,4]);
line(foot(short),foot(arrive),ok,4,[7,4]);
dot(foot(short),5,ok);
dot(foot(arrive),5,ok);
label('0.5 LW で向き直る場合',foot(short),19,18,ok,'left');
arrow(foot(at.p),foot(steps[511].at(-1)),blue,5);
dot(foot(at.p),8,blue);
label('A',foot(at.p),25,2,blue);
label('実移動  −67.5°',foot(steps[511].at(-1)),23,-9,blue,'left');
c.restore();
text('緑の 2 本はともに「障害物に当たった」と記録された。',32,671,16,ok,true);
text('緑の破線は事後の検査。A が選んだ経路は青の矢印。',662,671,16,ok,true);
line([30,701],[1270,701],'#ccd8df');
text('511 秒の右 90° は、0.566 LW 先で身体が壁に触れる。0.5 LW で止まれば、そこから到着圏まで 0.238 LW の直線が通る。',30,734,17,ink,true);
text('左は目の高さの遮蔽物。右は低い壺も含む。薄い灰色は身体半径に必要な余白。短い一歩を試した場合の行動は未検証。',31,781,16,muted);
fs.writeFileSync(path.join(__dirname,'house_a_door.png'),canvas.toBuffer('image/png'));
