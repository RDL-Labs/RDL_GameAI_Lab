// Draw the measured RGB pixels from a misidentification corrected at
// higher resolution. The crop and example selection happen after scoring.
const fs=require('node:fs'), {join}=require('node:path')
const dir=process.argv[2]
const read=file=>JSON.parse(fs.readFileSync(join(dir,file),'utf8'))
const {near_low:low,near_high:high}=read('details.json')
const frames=read('views.json')
const at=low.details.findIndex((r,i)=>r.outcome==='wrong' && high.details[i].outcome==='correct')
if(at<0)throw Error('No corrected error in this trial')
const probe=low.details[at], other=probe.nearest, target=probe.index
const paper='#f7f6f0', ink='#173832'
let svg='<svg xmlns="http://www.w3.org/2000/svg" width="1060" height="642" font-family="Yu Gothic UI, sans-serif">'
const box=(x,y,w,h,fill)=>svg+='<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+fill+'"/>'
const text=(x,y,label,size=18,fill=ink,weight=600)=>svg+='<text x="'+x+'" y="'+y+'" font-size="'+size+'" fill="'+fill+'" font-weight="'+weight+'">'+label+'</text>'
function draw(x,y,{rgb,width:w}){
  const h=w/2, scale=192/(w/4), hex=n=>'#'+n.toString(16).padStart(6,'0')
  for(let col=3*w/8;col<5*w/8;col++) for(let row=w/8;row<3*w/8;row++){
    box(x+(col-3*w/8)*scale,y+(row-w/8)*scale,scale,scale,hex(rgb[col*h+row]))
  }
}
box(0,0,1060,642,paper)
text(36,47,'四軒村   /   低ρで見間違えた木を、同じ位置から見直す',28)
text(36,82,'同じ種類の24本から照合　　画面中央を同じ倍率で拡大　　木の番号は検証用',17,'#426159')
text(165,130,'記憶　木 '+other)
text(373,130,'記憶　木 '+target)
text(581,130,'再観測　木 '+target)
text(800,130,'照合結果')
for(const [j,run] of [low,high].entries()){
  const {width,distance}=run.stats, y=147+212*j, result=run.details[at]
  const frame=(i,angle)=>frames.find(f=>f.width===width && f.i===i && f.angle===angle)
  text(36,y+84,j?'高ρ':'低ρ',26)
  text(36,y+116,width+' × '+width/2,17,'#426159')
  draw(165,y,frame(other,0))
  draw(373,y,frame(target,0))
  draw(581,y,frame(target,probe.bearing))
  const color=j?'#006c56':'#a04926'
  text(800,y+80,'木 '+result.nearest,31,color)
  text(800,y+118,j?'正しく識別':'見間違い',20,color)
  if(j)text(36,603,'記憶時 '+distance+' LW　／　再観測時 '+(distance+read('summary.json').plot.backstep)+' LW・視点角 '+probe.bearing+'°　　判定にはRGBと深度を使用',17,'#426159')
}
fs.writeFileSync(join(dir,'comparison.svg'),svg+'</svg>\n')
