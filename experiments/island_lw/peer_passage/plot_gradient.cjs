// Count physical encounters across every pair and tick, regardless of who steered.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {createCanvas}=require('@napi-rs/canvas');
const out=path.resolve(__dirname,'../../../outputs/peer-passage');
const source=path.join(out,'gradient.json');
const {seconds,runs}=JSON.parse(fs.readFileSync(fs.existsSync(source)?source:
  path.join(__dirname,'gradient.json'),'utf8'));
const seeds=[...new Set(runs.map(r=>r.seed))].sort((a,b)=>a-b);
const modes=['turn','gradient'];
const bySeed=seeds.map(seed=>modes.map(mode=>{
  const matching=runs.filter(r=>r.seed===seed&&r.mode===mode);
  assert.equal(matching.length,1);
  const {episodes,pair_seconds,people}=matching[0];
  const trips=people.flatMap(p=>p.trips);
  return {count:episodes.length,seconds:pair_seconds,back:trips.filter(t=>t.arrival!=null).length,
    out:trips.length,units:people.reduce((sum,p)=>sum+p.unloaded,0)};
}));
const total=modes.map((_,i)=>Object.fromEntries(Object.keys(bySeed[0][i]).map(key=>
  [key,bySeed.reduce((sum,pair)=>sum+pair[i][key],0)])));
const max=key=>Math.max(1,...bySeed.flat().map(d=>d[key]));
const width=1140,row=76,start=245,height=start+row*seeds.length+80;
const canvas=createCanvas(width*2,height*2),ctx=canvas.getContext('2d');
ctx.scale(2,2);
const paper='#f6f6f2',ink='#132f43',muted='#506878',colors=['#ba591e','#05768a'];
function text(value,x,y,size=17,color=ink,bold=false,align='left'){
  ctx.font=(bold?'bold ':'')+size+'px "Segoe UI","Yu Gothic","Meiryo",sans-serif';
  ctx.textAlign=align;ctx.textBaseline='middle';ctx.fillStyle=color;ctx.fillText(String(value),x,y);
}
function block(x,y,w,h,color){
  ctx.fillStyle=color;ctx.fillRect(x,y,w,h);
}
const fields=[
  {key:'count',label:'接触場面数',x:177,span:224},
  {key:'seconds',label:'接触した延べ組秒',x:467,span:224},
  {key:'back',label:'帰還／探索',x:842},
  {key:'units',label:'荷下ろし個数',x:1022}
];
const show=(d,key)=>key==='back'?d.back+' / '+d.out:d[key];
block(0,0,width,height,paper);
text('四軒村　すれ違い方と接触の変化',28,36,30,ink,true);
text(runs[0].people.length+' 人  ×  '+seeds.length+' シード  ／  各 '+seconds+' 秒',1112,39,18,muted,false,'right');
for(const [i,x,description] of [[0,29,'上段　近づいた時の一歩だけ左右に避ける'],[1,467,'下段　相手が見えた時から接近の見込みを歩行に反映']]){
  block(x,79,29,11,colors[i]);text(description,x+42,84,17,colors[i],true);
}
block(24,116,1092,88,'#e7edeb');
text('合計',45,158,19,ink,true);
for(const {key,label,x,span} of fields){
  const cx=span?x+span/2:x;
  text(label,cx,137,16,muted,true,'center');
  text(show(total[0],key),cx-19,175,23,colors[0],true,'right');
  text('→',cx,175,18,muted,false,'center');
  text(show(total[1],key),cx+19,175,23,colors[1],true);
}
text('シード',45,225,15,muted,true);
for(const {label,x,span} of fields)text(label,span?x+span/2:x,225,15,muted,true,'center');
bySeed.forEach((pair,index)=>{
  const top=start+row*index;
  block(24,top,1092,row-2,index%2?'#fbfcfb':'white');
  text(seeds[index],45,top+row/2-1,18,ink,true);
  pair.forEach((d,i)=>{
    const y=top+row/2+(i?13:-15);
    for(const {key,x,span} of fields){
      if(span){
        block(x,y-6,span,12,'#e9eff0');
        block(x,y-6,span*d[key]/max(key),12,colors[i]);
        text(d[key],x+43+span,y,17,colors[i],true,'right');
      }else text(show(d,key),x,y,18,colors[i],true,'center');
    }
  });
});
text('全員の組み合わせを毎秒確認。同じ２人の連続した接触を１場面、１秒のうち一度でも接触した組を１組秒と数える。',28,height-49,15,muted);
text('棒の長さは各列内で共通。帰還は食料を持たずに戻った回も含み、荷下ろしは実際に預けた個数を示す。',28,height-22,15,muted);
fs.mkdirSync(out,{recursive:true});
fs.writeFileSync(path.join(out,'gradient.png'),canvas.toBuffer('image/png'));
