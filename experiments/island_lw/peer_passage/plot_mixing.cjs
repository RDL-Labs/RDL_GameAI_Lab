// Run after mixing.jl with @napi-rs/canvas and a Japanese font.
const {createCanvas}=require('@napi-rs/canvas');
const fs=require('node:fs'), path=require('node:path');
const dir=path.resolve(__dirname,'../../../outputs/peer-passage');
const report=JSON.parse(fs.readFileSync(path.join(dir,'mixing.json'),'utf8'));
const [all,occasional]=report.conditions;
const canvas=createCanvas(2080,1504), ctx=canvas.getContext('2d');
ctx.scale(2,2);
const ink='#153248', muted='#516979', paper='#faf9f5', blue='#126287', orange='#b94b1c';
function rect(x,y,w,h,color){
  ctx.fillStyle=color;ctx.fillRect(x,y,w,h);
}
function text(value,x,y,size=18,color=ink,align='left',bold=false){
  ctx.font=(bold?'bold ':'')+size+'px "Segoe UI", "Yu Gothic", "Meiryo", sans-serif';
  ctx.fillStyle=color;ctx.textAlign=align;ctx.textBaseline='middle';ctx.fillText(String(value),x,y);
}
function shade(p){
  const end=p<.5?[18,98,135]:[185,75,28], t=Math.abs(2*p-1);
  return 'rgb('+[236,237,231].map((v,i)=>Math.round(v+(end[i]-v)*t)).join(',')+')';
}
rect(0,0,1040,752,paper);
text('左寄りの4人と、右寄りの4人を混ぜると？',36,40,29,ink,'left',true);
text('8人全員のよけやすい側が揃った組数',37,91,20,ink,'left',true);
text('各条件とも同じ54組',1000,91,16,muted,'right');
text('出身の違う人と会う頻度',38,133,16,muted);
for (const [k,t] of [28,56,112,210,420,630,840].entries()){
  const x=253+108*k;
  text(t+'回後',x+49,133,16,muted,'center');
  for (const [j,c] of [all,occasional].entries()){
    const y=155+45*j, p=c.progression.find(row=>row.t===t);
    const count=p.left+p.right, ratio=count/c.members.length;
    if(!k)text(j?'7回に1回':'7回に4回（総当たり）',38,y+19,17,ink,'left',true);
    rect(x,y,98,39,'#e2ebe7');
    rect(x,y+34,98*ratio,5,'#1b776d');
    text(count,x+49,y+17,20,ink,'center',true);
  }
}
rect(38,263,962,1,'#cbd7d8');
text('総当たりでの2例',37,299,21,ink,'left',true);
text('数字は次に自分の右によける確率（%）',256,299,16,muted);
text('左へ',756,299,16,blue,'right',true);
for(let i=0;i<160;i++)rect(770+i,290,1,17,shade(i/159));
text('右へ',944,299,16,orange,'left',true);
function panel(x,title,history){
  text(title,x,345,20,ink,'left',true);
  const rows=history.filter(h=>![7,14,630].includes(h.t));
  rows.forEach(({t,residents},k)=>{
    const x0=x+65+58*k;
    text(t+'回',x0+28,383,15,muted,'center');
    residents.forEach(({right_probability:p},j)=>{
      const y=402+j*30+(j>=4?9:0);
      if(!k)text((j<4?'左':'右')+(j%4+1),x+23,y+14,16,j<4?blue:orange,'center',true);
      rect(x0,y,56,28,shade(p));
      text(Math.round(p*100),x0+28,y+14,16,Math.abs(p-.5)>.29?'white':ink,'center',true);
    });
  });
  const end=history.at(-1);
  text('終盤の集団間の通過率',x,680,16,muted);
  text((100*end.cross_pass/end.cross).toFixed(1)+'%',x+211,680,20,ink,'left',true);
  text(end.cross_pass+' / '+end.cross+' 回',x+469,680,16,muted,'right');
}
panel(36,'左に揃った組',all.example);
panel(534,'左右が入れ替わった組',all.reversal.history);
text('左1〜4・右1〜4は混合前の所属。確率は整数に丸めた。終盤は1人あたり631〜840回目。',37,725,16,muted);
fs.writeFileSync(path.join(dir,'mixing.png'),canvas.toBuffer('image/png'));
