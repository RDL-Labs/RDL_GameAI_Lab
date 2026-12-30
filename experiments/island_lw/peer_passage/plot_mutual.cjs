// Draw observed and measured geometry in the same world axes.
const fs=require('node:fs'),path=require('node:path');
const {createCanvas}=require('@napi-rs/canvas');
const out=path.resolve(__dirname,'../../../outputs/peer-passage');
const file=path.join(out,'mutual.json');
const r=JSON.parse(fs.readFileSync(fs.existsSync(file)?file:path.join(__dirname,'mutual.json'),'utf8'));
const hit=r.history.find(f=>f.t===r.event.start);
const canvas=createCanvas(1560,1068),c=canvas.getContext('2d');
c.scale(1.5,1.5);
const ink='#192f3b',slate='#496370',base='#f1f5f5',red='#ad4035',color=['#007099','#ba5416'];
const add=(a,b)=>a.map((v,i)=>v+b[i]);
const norm=p=>Math.hypot(...p);
function label(s,x,y,size=16,col=ink,bold=false,align='left'){
  c.fillStyle=col;c.font=(bold?'bold ':'')+size+'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  c.textAlign=align;c.textBaseline='middle';c.fillText(s,x,y);
}
function rect(x,y,w,h,fill){c.fillStyle=fill;c.fillRect(x,y,w,h);}
function circle(p,r,fill,stroke){
  c.beginPath();c.arc(...p,r,0,2*Math.PI);c.fillStyle=fill;c.fill();
  c.lineWidth=1.7;c.strokeStyle=stroke;c.stroke();
}
function arrow(a,b,col){
  const theta=Math.atan2(b[1]-a[1],b[0]-a[0]);
  c.strokeStyle=col;c.lineWidth=2.7;c.beginPath();c.moveTo(...a);c.lineTo(...b);c.stroke();
  c.save();c.translate(...b);c.rotate(theta);c.fillStyle=col;c.beginPath();
  c.moveTo(0,0);c.lineTo(-11,5);c.lineTo(-11,-5);c.closePath();c.fill();c.restore();
}
function world(yaw,[x,z]){
  const sn=Math.sin(yaw*Math.PI/180),cs=Math.cos(yaw*Math.PI/180);
  return [x*cs+z*sn,z*cs-x*sn];
}
function paths(i){
  if(i===2)return hit.actors;
  const me=hit.actors[i],d=r.rows[i],chosen=d.costs.find(o=>o.selected);
  const other={position:add(me.position,world(me.yaw+d.sight.angle,[0,d.estimated_distance])),
    delta:world(me.yaw,d.estimated_velocity)};
  const self={position:me.position,delta:world(me.yaw+d.intent.heading+chosen.turn,[0,d.intent.span*chosen.pace])};
  return i===0?[self,other]:[other,self];
}
rect(0,0,1040,712,base);
label('25秒目   /   AとBの見込みと、実際の一歩',24,31,24,ink,true);
label('青  A',843,32,16,color[0],true);label('橙  B',920,32,16,color[1],true);
label('上が北。小さい点が開始位置、円が1秒後の身体。中心間の距離が0.400 LW以下になると接触。',24,65,15,slate);
for(let i=0;i<3;i++){
  const x=24+i*334,people=paths(i),points=people.flatMap(a=>[a.position,add(a.position,a.delta)]);
  const center=[0,1].map(j=>{const a=points.map(p=>p[j]);return (Math.min(...a)+Math.max(...a))/2;});
  const xy=([u,v])=>[x+162+(u-center[0])*164,213-(v-center[1])*164];
  rect(x,90,324,274,'white');
  label(['Aの推定   /   Bとほぼ並んで進む','Bの推定   /   Aの速度はゼロ','実際   /   互いに接近'][i],x+15,114,17,ink,true);
  people.forEach(({position,delta},k)=>{
    const a=xy(position),b=xy(add(position,delta)),col=color[k];
    circle(b,r.diameter*82,col+'20',col);
    circle(a,3.5,col,col);if(norm(delta)>0)arrow(a,b,col);
  });
  const gap=i===2?hit.closest:r.rows[i].estimated_min;
  label('最小間隔',x+16,335,16,slate);label(gap.toFixed(3)+' LW',x+306,335,22,i===2?red:ink,true,'right');
}
for(const [i,d] of r.rows.entries()){
  const x=24+i*503;
  rect(x,378,489,252,'white');
  label(i?'B   /   食料へ接近中':'A   /   歩行中',x+15,402,18,color[i],true);
  const cols=[120,229,335,469];
  ['補正','対人反発','得点','仮の最小間隔'].forEach((s,k)=>label(s,x+cols[k],437,15,slate,false,'right'));
  const entries=[[0,1],[-11.25,1],[11.25,1],[0,.5],[0,0]];
  for(const [j,[turn,pace]] of entries.entries()){
    const m=d.costs.find(o=>o.turn===turn&&o.pace===pace),y=466+j*34;
    if(m.selected)rect(x+8,y-15,473,31,color[i]+'15');
    const name=['直進','左11.25°','右11.25°','直進半歩','停止'][j];
    [name,m.risk.toFixed(4),m.score.toFixed(4),m.gap_with_recorded_peer.toFixed(3)].forEach((s,k)=>
      label(s,x+cols[k],y,16,k===3&&+s<=r.diameter?red:m.selected?color[i]:ink,m.selected,'right'));
  }
}
label('各19案から5案を抜粋。色帯が選択。得点 ＝ 予定方向への前進量 − 対人反発 − 地形の追加費用（今回は0）。',24,658,15,slate);
label('右端は相手の動きを実際と同じに保ち、本人の一歩だけ変えた場合の最小間隔（LW）。赤は接触。判定は事後に実施。',24,687,15,slate);
fs.mkdirSync(out,{recursive:true});
fs.writeFileSync(path.join(out,'mutual.png'),canvas.toBuffer('image/png'));
