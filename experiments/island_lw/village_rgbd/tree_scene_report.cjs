// Plot the measured RGB channel only. All labels come after the decisions.
const fs=require('node:fs'), {join}=require('node:path')
const dir=process.argv[2]
const cases=JSON.parse(fs.readFileSync(join(dir,'examples.json'),'utf8'))
cases.sort((a,b)=>b.r.slot-a.r.slot)
const ink='#193931', muted='#4c665e', green='#006849', copper='#a5431f'
let svg='<svg xmlns="http://www.w3.org/2000/svg" width="1040" height="718" font-family="Yu Gothic UI, sans-serif">'
const rect=(x,y,w,h,c)=>svg+='<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+c+'"/>'
const text=(x,y,label,size=18,c=ink)=>svg+='<text x="'+x+'" y="'+y+'" font-size="'+size+'" fill="'+c+'" font-weight="600">'+label+'</text>'
function picture(x,y,pixels){
  const height=Math.sqrt(pixels.length/2), scale=128/height
  // Same vertical crop at both resolutions. Keep both edges of the field.
  for(let col=0;col<2*height;col++){
    for(let row=height/8;row<7*height/8;row++){
      const rgb=pixels[col*height+row]
      rect(x+col*scale,y+(row-height/8)*scale,scale,scale,'#'+rgb.toString(16).padStart(6,'0'))
    }
  }
}
function label(x,y,trial){
  const outcome=trial.outcome
  const word={correct:'正解',defer:'保留',neighbour:'隣の木',replacement:'別の木',wrong:'誤認'}[outcome]
  text(x,y,word,22,outcome==='correct'?green:outcome==='defer'?muted:copper)
}
rect(0,0,1040,718,'#f8f7f1')
text(26,43,'帰り道の木 20 を探す',27)
text(26,76,'岩・家・隣の木も覚えると、手がかりが増える。同じ場所の別の木を見誤ることもある。',17,muted)
text(26,124,'再観測の条件')
text(235,124,'覚えた景色')
text(509,124,'再観測した景色')
text(792,124,'樹形だけ')
text(907,124,'配置も照合')
cases.forEach(({r,lesson,current},i)=>{
  const y=148+i*134
  rect(26,y-13,988,1,'#cbd6cb')
  const slot=['左','中央','右'][r.slot-1]
  text(26,y+25,slot+{present:'に木 20',removed:'は空き地',replaced:'に別の木 44'}[r.condition],20)
  text(26,y+58,'並び　'+r.order.map(n=>n||'－').join('・'),16,muted)
  text(26,y+87,r.paired.inspected?'注視後の高ρ':'低ρのみ',16,muted)
  picture(235,y,lesson)
  picture(509,y,current)
  label(792,y+55,r.shape)
  label(907,y+55,r.paired)
})
text(26,700,'学習時は正面の木が対象。番号は採点後の注記。判定には画像と深度を使用し、図は色だけを表示。',16,muted)
fs.writeFileSync(join(dir,'comparison.svg'),svg+'</svg>\n')
