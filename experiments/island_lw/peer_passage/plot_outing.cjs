// Observer only. The colour split at the farthest point is not an inferred goal.
const fs=require('node:fs'), path=require('node:path');
const {createCanvas}=require('@napi-rs/canvas');
const dir=path.resolve(__dirname,'../../../outputs/peer-passage');
const {seed_example,home,clearing,deposit,houses,seconds,example}=JSON.parse(
  fs.readFileSync(path.join(dir,'outing.json'),'utf8'));
const canvas=createCanvas(2080,1672), ctx=canvas.getContext('2d');
ctx.scale(2,2);
ctx.lineJoin=ctx.lineCap='round';
const ink='#163349', muted='#4c6575', paper='#faf9f5', sky='#12768e', ember='#c85d23';
const grass='#e0f0e1', harvest='#a32156', other='#9ca9b3';
function text(label,x,y,size=16,color=ink,align='left',bold=false){
  ctx.font=(bold?'bold ':'')+size+'px "Segoe UI", "Yu Gothic", "Meiryo", sans-serif';
  ctx.textAlign=align;ctx.textBaseline='middle';ctx.fillStyle=color;ctx.fillText(label,x,y);
}
function line(a,b,color,width){
  ctx.beginPath();ctx.moveTo(...a);ctx.lineTo(...b);
  ctx.strokeStyle=color;ctx.lineWidth=width;ctx.stroke();
}
function dot(x,y,r,fill,border='white',width=1.5){
  ctx.beginPath();ctx.arc(x,y,r,0,2*Math.PI);ctx.fillStyle=fill;ctx.fill();
  ctx.strokeStyle=border;ctx.lineWidth=width;ctx.stroke();
}
function arrow(x,y,angle,color){
  ctx.save();ctx.translate(x,y);ctx.rotate(angle);
  ctx.beginPath();ctx.moveTo(7,0);ctx.lineTo(-5,-5);ctx.lineTo(-3,0);ctx.lineTo(-5,5);ctx.closePath();
  ctx.lineWidth=1;ctx.strokeStyle='white';ctx.stroke();ctx.fillStyle=color;ctx.fill();ctx.restore();
}
const radius=([,x,z])=>Math.hypot(x-home[0],z-home[1]);
const points=example.flatMap(row=>row.path.map(([,x,z])=>[x,z]));
const bounds=home.map((center,i)=>{
  const coords=points.map(p=>p[i]);
  return [Math.min(...coords,center-clearing),Math.max(...coords,center+clearing)];
});
const [[west,east],[south,north]]=bounds;
const scale=Math.min(435/(east-west),199/(north-south));
const grid=5; // LW units; visual reference only
ctx.fillStyle=paper;ctx.fillRect(0,0,1040,836);
text('海辺の四軒村　探索から帰還まで',32,37,29,ink,'left',true);
text('開始から '+seconds+' 秒  /  seed '+seed_example,1008,39,17,muted,'right');
for(const [x,color,label] of [[34,sky,'最遠点まで'],[218,ember,'最遠点の後'],[407,other,'探索区間外']]){
  line([x,87],[x+34,87],color,3);if(color!==other)arrow(x+20,87,0,color);
  text(label,x+46,87);
}
for(const [x,color,label] of [[606,harvest,'採取'],[700,grass,'広場'],[795,'#ffe6a6','荷下ろし圏'],[938,ink,'終点']]){
  dot(x,87,7,color,color===grass?'#7ba289':color===ink||color===harvest?'white':'#ad8939');text(label,x+15,87);
}
function panel(row,index){
  const x=30+500*(index%2), y=119+327*Math.floor(index/2);
  const pos=([px,pz])=>[x+240+scale*(px-(east+west)/2),y+161-scale*(pz-(north+south)/2)];
  const name=row.actor.split('_').at(-1).toUpperCase();
  const completed=row.trips.filter(t=>t.arrival!=null).length;
  const kinds=[...new Set(row.pickups.map(p=>p.kind))].join('・');
  ctx.fillStyle='#fff';ctx.fillRect(x,y,480,308);
  text(name,x+17,y+23,23,ink,'left',true);
  text('探索 '+row.trips.length+' 回   帰還 '+completed+' 回',x+58,y+23,17,ink,'left',true);
  text('拠点から最遠 '+Math.max(...row.path.map(radius)).toFixed(1)+' LW',x+465,y+23,15,muted,'right');
  ctx.save();ctx.beginPath();ctx.rect(x+9,y+45,462,232);ctx.clip();
  const [cx,cy]=pos(home), step=grid*scale;
  for(let i=-Math.ceil(462/step);i<=Math.ceil(462/step);i++){
    line([cx+i*step,y],[cx+i*step,y+277],'#e3ecee',1);
    line([x,cy+i*step],[x+480,cy+i*step],'#e3ecee',1);
  }
  dot(cx,cy,scale*clearing,grass,'#9cbfaa',1);
  dot(cx,cy,scale*deposit,'#ffe6a6','#ad8939',1);
  for(const house of houses){
    const [hx,hy]=pos(house);ctx.fillStyle='#779389';ctx.fillRect(hx-3,hy-3,6,6);
  }
  const journeys=row.trips.map(trip=>{
    const inTrip=row.path.filter(([t])=>t>=trip.depart && t<=(trip.arrival??seconds));
    const farthest=inTrip.reduce((a,b)=>a && radius(a)>=radius(b)?a:b,null);
    return {...trip,turn:farthest?.[0]??trip.depart};
  });
  let distance=0;
  for(let i=1;i<row.path.length;i++){
    const [t,px,pz]=row.path[i], [,ax,az]=row.path[i-1];
    const a=pos([ax,az]),b=pos([px,pz]);
    const trip=journeys.find(j=>j.depart<=t && t<=(j.arrival??seconds));
    const color=!trip?other:t<=trip.turn?sky:ember;
    line(a,b,color,trip?2.7:1.8);
    distance+=Math.hypot(b[1]-a[1],b[0]-a[0]);
    if(trip && distance>58){
      arrow(...b,Math.atan2(b[1]-a[1],b[0]-a[0]),color);distance=0;
    }
  }
  for(const p of row.pickups)dot(...pos([p.x,p.z]),5,harvest);
  dot(...pos(row.path.at(-1).slice(1)),4.5,ink);
  ctx.restore();
  text('採取 '+row.pickups.length+' 個'+(kinds?'（'+kinds+'）':''),x+17,y+292,16);
  text('荷下ろし '+row.unloaded+' 個',x+464,y+292,16,ink,'right',true);
}
example.forEach(panel);
text('上が北・各図は同じ縮尺。格子は '+grid+' LW、緑の円は半径 '+clearing+' LW。四角は各戸。',32,788,16,muted);
text('探索の色分けは実際の位置から計算。最遠点は各探索中に拠点から最も離れた地点。',32,816,16,muted);
fs.writeFileSync(path.join(dir,'outing.png'),canvas.toBuffer('image/png'));
