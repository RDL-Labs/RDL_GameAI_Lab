// After scoring only. Show actual exposures and add the planting numbers
// above the trees. A missed or deferred association is never corrected here.
const fs=require('node:fs'), {join}=require('node:path')
const dir=process.argv[2]
const {angles,examples,hfov}=JSON.parse(fs.readFileSync(join(dir,'examples.json'),'utf8'))
const cases=[
  examples.find(e=>!e.hi && e.r.adaptive==='correct'),
  examples.find(e=>e.hi && e.r.adaptive==='correct'),
  examples.find(e=>e.hi && e.r.adaptive==='wrong'),
]
if(cases.some(v=>!v))throw Error('Expected example unavailable for this run')
const ink='#173832', muted='#45625c', paper='#f8f7f1'
let svg='<svg xmlns="http://www.w3.org/2000/svg" width="990" height="730" font-family="Yu Gothic UI, sans-serif">'
const box=(x,y,w,h,c)=>svg+='<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+c+'"/>'
const text=(x,y,label,size=18,c=ink,anchor='start')=>svg+='<text x="'+x+'" y="'+y+'" text-anchor="'+anchor+'" font-size="'+size+'" fill="'+c+'" font-weight="600">'+label+'</text>'
function photo(x,y,rgb,r){
  const h=Math.sqrt(rgb.length/2), k=h/32, scale=6/k
  for(let col=5*k;col<59*k;col++)for(let row=6*k;row<26*k;row++){
    const pixel=rgb[col*h+row]
    box(x+(col-5*k)*scale,y+(row-6*k)*scale,scale,scale,'#'+pixel.toString(16).padStart(6,'0'))
  }
  for(const [i,a] of angles.entries()){
    const centre=x+162+192*Math.tan((a-r.yaw)*Math.PI/180)/Math.tan(hfov*Math.PI/360)
    text(centre,y-7,r.order[i],16,r.order[i]===r.index?'#00694d':muted,'middle')
  }
}
box(0,0,990,730,paper)
text(30,43,'帰り道の目印　／　焚き火のそばで覚えた木 20 を探す',26)
text(30,78,'同じ3本を並べ替えて再観測。画面上の番号は採点後に追記。',17,muted)
text(285,118,'低ρ　64 × 32',19)
text(635,118,'注視したときの高ρ　128 × 64',19)
cases.forEach(({lo,hi,r},i)=>{
  const y=158+179*i
  box(30,y-27,930,1,'#ced7ca')
  text(30,y+30,'木 20 が'+['左','中央','右'][r.order.indexOf(r.index)],20)
  text(30,y+63,hi?'低ρで保留 → 注視':'低ρで判別',16,muted)
  const chosen=angles.map((a,j)=>[Math.abs(a-r.yaw-r.angle),j]).sort((a,b)=>a[0]-b[0])[0][1]
  const right=r.adaptive==='correct'
  text(30,y+102,'木 '+r.order[chosen]+(right?'　正解':'　誤認'),22,right?'#00694d':'#a04926')
  photo(285,y,lo,r)
  if(hi)photo(635,y,hi,r)
  else{
    box(635,y,324,120,'#e5ece2')
    text(797,y+66,'追加撮影なし',18,muted,'middle')
  }
})
text(30,706,'同じ範囲を拡大表示。識別には色と深度を使用。目印への加点までを検査。',16,muted)
fs.writeFileSync(join(dir,'landmarks.svg'),svg+'</svg>\n')
