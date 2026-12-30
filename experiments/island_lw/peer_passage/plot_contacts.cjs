// Reconstruct the same closest approach within a tick as passage_gap().
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {createCanvas}=require('@napi-rs/canvas');
const out=path.resolve(__dirname,'../../../outputs/peer-passage');
const source=path.join(out,'contact_frames.json');
const {diameter,results}=JSON.parse(fs.readFileSync(fs.existsSync(source)?source:
  path.join(__dirname,'contact_frames.json'),'utf8'));
const delta=(p,q)=>[p[0]-q[0],p[1]-q[1]];
const lerp=(p,q,t)=>p.map((x,i)=>x+t*(q[i]-x));
const norm=p=>Math.hypot(...p);
const panels=new Map();
let contacts=0;
for(const {seed,details} of results)for(const event of details){
  const {actor,peer,t,done,turn,history}=event;
  const key=[seed,done,...[actor,peer].sort()].join('/');
  contacts++;
  if(panels.has(key)){
    const previous=panels.get(key);
    assert.equal(previous.actor,peer);
    assert.equal(previous.peer,actor);
    assert.equal(previous.t,t);
    previous.otherTurn=turn;
    continue;
  }
  const steps=history.filter(f=>t<=f.t&&f.t<=done);
  const {actor:a,peer:b}=steps.at(-1);
  const r=delta(a.position,b.position),v=delta(delta(a.finish,b.finish),r);
  const u=norm(v)?Math.max(0,Math.min(1,-(r[0]*v[0]+r[1]*v[1])/norm(v)**2)):0;
  const bodies=[a,b].map(p=>lerp(p.position,p.finish,u));
  const closest=norm(delta(...bodies));
  assert(closest<=diameter);
  const initial=norm(delta(steps[0].actor.position,steps[0].peer.position));
  const points=steps.flatMap(f=>[f.actor,f.peer].flatMap(p=>[p.position,p.finish]));
  const bounds=[0,1].map(i=>{
    const coords=points.map(p=>p[i]),lo=Math.min(...coords),hi=Math.max(...coords);
    return {center:(lo+hi)/2,span:hi-lo+diameter};
  });
  panels.set(key,{seed,actor,peer,t,done,turn,steps,bodies,initial,closest,bounds});
}
const entries=Array.from(panels.values()).sort((a,b)=>a.seed-b.seed||a.done-b.done);
const scale=Math.min(...entries.map(p=>Math.min(316/p.bounds[0].span,160/p.bounds[1].span)));
const width=1136,height=192+Math.ceil(entries.length/3)*264;
const canvas=createCanvas(width*2,height*2),ctx=canvas.getContext('2d');
ctx.scale(2,2);
ctx.lineJoin=ctx.lineCap='round';
const paper='#f6f6f2',ink='#132f43',muted='#506878',blue='#046e91',orange='#ce591c';
function text(label,x,y,size=16,color=ink,bold=false,align='left'){
  ctx.font=(bold?'bold ':'')+size+'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  ctx.textAlign=align;ctx.textBaseline='middle';ctx.fillStyle=color;ctx.fillText(label,x,y);
}
function line(a,b,color,w=1){
  ctx.beginPath();ctx.moveTo(...a);ctx.lineTo(...b);ctx.lineWidth=w;ctx.strokeStyle=color;ctx.stroke();
}
function circle(p,r,color,fill){
  ctx.beginPath();ctx.arc(...p,r,0,2*Math.PI);
  ctx.fillStyle=fill;ctx.fill();ctx.lineWidth=1.7;ctx.strokeStyle=color;ctx.stroke();
}
function motion(a,b,color){
  const v=delta(b,a);
  if(norm(v)<1)return;
  line(a,b,color,2.8);
  ctx.save();ctx.translate(...b);ctx.rotate(Math.atan2(v[1],v[0]));
  ctx.beginPath();ctx.moveTo(1,0);ctx.lineTo(-10,-5);ctx.lineTo(-8,0);ctx.lineTo(-10,5);ctx.closePath();
  ctx.lineWidth=1;ctx.strokeStyle='#fff';ctx.stroke();ctx.fillStyle=color;ctx.fill();ctx.restore();
}
ctx.fillStyle=paper;ctx.fillRect(0,0,width,height);
text('四軒村　すれ違いで接触した瞬間',28,36,29,ink,true);
text(entries.length+' 場面  ／  '+contacts+' 人分の接触判定',width-28,38,19,ink,true,'right');
motion([30,86],[70,86],blue);text('避けた本人',80,86);
motion([210,86],[250,86],orange);text('相手',260,86);
circle([350,86],4.5,muted,'white');text('初手の開始位置',365,86);
circle([550,86],13,blue,blue+'33');circle([566,86],13,orange,orange+'33');
text('接触した秒の最接近時の身体',591,86);
text('中心間 '+diameter.toFixed(2)+' LW 以下で接触',width-28,86,16,ink,true,'right');
const label=actor=>actor.slice(-1).toUpperCase();
const side=turn=>turn<0?'左':'右';
entries.forEach((e,index)=>{
  const x=28+364*(index%3),y=120+264*Math.floor(index/3);
  const pos=([px,pz])=>[x+176+(px-e.bounds[0].center)*scale,y+127-(pz-e.bounds[1].center)*scale];
  ctx.fillStyle='white';ctx.fillRect(x,y,352,250);
  text(label(e.actor)+' '+side(e.turn),x+14,y+22,18,blue,true);
  const stationary=e.steps.every(f=>norm(delta(f.peer.finish,f.peer.position))===0);
  text(label(e.peer)+(e.otherTurn?' '+side(e.otherTurn):stationary?' 静止':''),x+77,y+22,18,orange,true);
  text('seed '+e.seed+'  ·  '+(e.t===e.done?e.done:e.t+'–'+e.done)+' 秒',x+338,y+22,15,muted,false,'right');
  for(let axis=0;axis<2;axis++){
    const span=axis===0?173:84;
    for(let d=0;d<=span;d+=scale/2)for(const offset of d?[d,-d]:[0]){
      const q=x+176+offset,w=y+127+offset;
      if(axis===0)line([q,y+43],[q,y+211],'#edf1f2');
      else line([x+7,w],[x+345,w],'#edf1f2');
    }
  }
  const actors=['actor','peer'],colors=[blue,orange];
  e.bodies.forEach((center,i)=>circle(pos(center),diameter*scale/2,colors[i],colors[i]+'33'));
  actors.forEach((key,i)=>{
    for(const frame of e.steps)motion(pos(frame[key].position),pos(frame[key].finish),colors[i]);
    circle(pos(e.steps[0][key].position),4,colors[i],'white');
  });
  const early=e.initial<=diameter;
  text(early?'開始時に接触済み':e.t===e.done?'初手で接触':(e.done-e.t+1)+' 秒目に接触',
    x+14,y+231,15,early?'#992645':ink,true);
  text(e.initial.toFixed(3)+' → '+e.closest.toFixed(3)+' LW',x+338,y+231,16,ink,true,'right');
});
text('上が北。格子は全図で 0.5 LW。矢印は各１秒の実移動、右下の数値は初手の開始距離 → 接触した秒の最短距離。',28,height-48,16,muted);
text('左右は本人の進行方向を基準にした選択。両者が互いを避けた場面は１つにまとめた。',28,height-20,16,muted);
fs.mkdirSync(out,{recursive:true});
fs.writeFileSync(path.join(out,'contacts.png'),canvas.toBuffer('image/png'));
