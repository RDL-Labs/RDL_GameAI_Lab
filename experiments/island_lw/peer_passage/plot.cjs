// Optional static report. Run after run.jl with @napi-rs/canvas, plus a Japanese font.
const {createCanvas}=require('@napi-rs/canvas');
const fs=require('node:fs'), path=require('node:path');
const dir=path.resolve(__dirname,'../../../outputs/peer-passage');
const report=JSON.parse(fs.readFileSync(path.join(dir,'result.json'),'utf8'));
const canvas=createCanvas(2080,1536), ctx=canvas.getContext('2d');
ctx.scale(2,2);
const ink='#19344a', muted='#536b7b', paper='#faf9f5';
const left=[21,100,131], right=[179,74,20], middle=[236,237,231];
const rgb=a=>'rgb('+a.join(',')+')';
function rect(x,y,w,h,color){
  ctx.fillStyle=color;ctx.fillRect(x,y,w,h);
}
function text(value,x,y,size=18,color=ink,align='left',bold=false){
  ctx.font=(bold?'bold ':'')+size+'px "Segoe UI", "Yu Gothic", "Meiryo", "Noto Sans CJK JP", sans-serif';
  ctx.fillStyle=color;ctx.textAlign=align;ctx.textBaseline='middle';ctx.fillText(String(value),x,y);
}
rect(0,0,1040,768,paper);
text('すれ違いを重ねると、左右の癖はどう変わる？',40,41,29,ink,'left',true);
text('各マスは次に自分の右へよける確率（%）',40,85,18,muted);
text('左寄り',722,85,16,rgb(left),'right',true);
for(let i=0;i<161;i++)rect(735+i,77,1,16,shade(i/160));
text('右寄り',910,85,16,rgb(right),'left',true);
function shade(p){
  const end=p<.5?left:right, t=Math.abs(2*p-1);
  return rgb(middle.map((v,i)=>Math.round(v+(end[i]-v)*t)));
}
function panel(mode,y,heading){
  const row=report.conditions.find(r=>r.mode.name===mode);
  text(heading,40,y,21,ink,'left',true);
  text('最初の1組   /   seed '+report.config.seed,992,y,15,muted,'right');
  text('対面回数',42,y+35,15,muted);
  report.residents.forEach((id,j)=>text(id,80,y+69+j*35,20,ink,'center',true));
  row.example.forEach(({t,residents},i)=>{
    const w=864/row.example.length, x=128+i*w;
    text(t,x+w/2,y+35,16,muted,'center',true);
    residents.forEach(({right_probability:p},j)=>{
      rect(x+1,y+52+j*35,w-2,33,shade(p));
      text(Math.round(p*100),x+w/2,y+69+j*35,19,Math.abs(p-.5)>.30?'white':ink,'center',true);
    });
  });
  const final=row.progression.at(-1);
  text('全'+report.config.villages+'組の最終時点',42,y+219,16,muted);
  text('全員が左寄り   '+final.left+'組',286,y+219,17,rgb(left),'left',true);
  text('全員が右寄り   '+final.right+'組',535,y+219,17,rgb(right),'left',true);
  text('その他   '+final.mixed_or_tied+'組',992,y+219,17,muted,'right',true);
}
panel('practice',139,'動いた側に慣れる');
rect(40,385,952,1,'#d0d7d9');
panel('both',422,'動いた側に慣れ、通れる見込みとの差を H に残す');
rect(40,670,952,1,'#d0d7d9');
text('正面から来る2人がそれぞれ自分の右によけると、互いに反対の側を通る。左同士も同じ。',42,701,17,ink);
text('4人が順に相手を替え、1人240回対面。50%ちょうどの人がいる組は「その他」に含む。',42,733,16,muted);
fs.writeFileSync(path.join(dir,'habits.png'),canvas.toBuffer('image/png'));
