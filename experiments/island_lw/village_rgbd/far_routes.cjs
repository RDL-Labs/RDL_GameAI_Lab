// Offline overview and time scrubber. No external assets or simulator callbacks.
const fs = require('node:fs')
const {join} = require('node:path')
const [dir,outerDir,landmarkReport] = process.argv.slice(2)
const read = key => JSON.parse(fs.readFileSync(join(dir,key+'.json'),'utf8'))
const w = read('world'), report = landmarkReport?JSON.parse(fs.readFileSync(landmarkReport,'utf8')):read('report')
const trials = outerDir?[read('far'),JSON.parse(fs.readFileSync(join(outerDir,landmarkReport?'far.json':'outer.json'),'utf8'))]:['ordinary','far'].map(read)
const titles = {ordinary:'通常の食料配置',far:'近場の食料なし',outer:'旧マップの外だけに食料'}
const dest = outerDir||dir
const ink='#163642', paper='#f7f6ee'
const colors=['#134aab','#c03b23','#007767','#80368b']
const size=672, top=156, scale=size/(w.extent[1]-w.extent[0])
const fmt = x=>Number(x.toFixed(1))
const label = (x,y,s,n=18,c=ink,b=400)=>'<text x="'+x+'" y="'+y+'" font-size="'+n+'" fill="'+c+'" font-weight="'+b+'">'+s+'</text>'
const line = (d,c,width,extra='')=>'<path d="'+d+'" stroke="'+c+'" stroke-width="'+width+'" fill="none" '+extra+'/>'
const dot = (x,y,r,c,extra='')=>'<circle cx="'+x+'" cy="'+y+'" r="'+r+'" fill="'+c+'" '+extra+'/>'
const rect = (x,y,width,height,c,extra='')=>'<rect x="'+x+'" y="'+y+'" width="'+width+'" height="'+height+'" fill="'+c+'" '+extra+'/>'
let svg='<svg xmlns="http://www.w3.org/2000/svg" width="1440" height="1030" viewBox="0 0 1440 1030" font-family="Meiryo, sans-serif">'
svg+=rect(0,0,1440,1030,paper)+label(36,48,'四軒村  /  ４人の探索と帰還',30,ink,700)
svg+=label(1056,45,'192 × 192 LW     ｜     '+w.seconds.toLocaleString('en-US')+' 秒     ｜     北 ↑',18)
svg+=dot(46,85,3.6,'#7c6228')+label(60,91,'食料あり（開始時）')
svg+=line('M250 84h36','#476e76',2,'stroke-dasharray="5 4"')+label(296,91,'旧マップ')
svg+=line('M404 84h36',ink,2,'stroke-dasharray="8 4"')+label(450,91,'半径 '+w.min_food+' LW')
svg+=dot(615,84,9,'#f4d3aa','stroke="#8c541b"')+label(632,91,'村の範囲')
svg+=label(756,91,'◆',21,'#af6600')+label(785,91,'採取')+dot(879,84,6,ink,'stroke="white" stroke-width="2"')+label(894,91,'現在地')
svg+=label(1058,91,'緑は森林、黄緑は草原、水色は海',17)
const records=[]
for(const [side,trial] of trials.entries()){
  const base=32+side*704, run=landmarkReport?(side?report.on:report.off):report[trial.label]
  const sites=trial.label==='outer'?JSON.parse(fs.readFileSync(join(outerDir,'world.json'),'utf8')).sites:w.sites
  const X=x=>fmt(base+(x-w.extent[0])*scale), Y=z=>fmt(top+(w.extent[3]-z)*scale)
  const cx=X(w.home[0]),cy=Y(w.home[1])
  const title=landmarkReport?'目印MB '+(side?'あり':'なし')+'　'+run.stats.time.toFixed(1)+' 秒':titles[trial.label]
  const nearest=landmarkReport?report.nearest_lw:run.nearest_lw
  svg+=label(base,138,title,22,ink,700)
  svg+=label(base+318,138,'最寄り '+nearest.toFixed(1)+' LW    /    採取 '+run.stats.picks+'    /    入庫 '+run.stats.unloaded,17)
  svg+=rect(base,top,size,size,'#bcdee4')
  for(let j=0;j<w.n;j++){
    for(let i=0,last;i<w.n;i=last){
      const id=w.surface[j*w.n+i]
      last=i+1
      while(last<w.n && w.surface[j*w.n+last]===id) last++
      if(id!==6) svg+=rect(base+i*w.cell*scale,top+(w.n-1-j)*w.cell*scale,(last-i)*w.cell*scale,w.cell*scale,id===3?'#b3cfac':'#e2e8c6')
    }
  }
  const [west,east,south,north]=w.old_extent
  svg+=rect(X(west),Y(north),scale*(east-west),scale*(north-south),'none','stroke="#476e76" stroke-dasharray="5 4" stroke-width="1.5"')
  svg+=dot(cx,cy,scale*w.min_food,'none','stroke="'+ink+'" stroke-dasharray="8 4" stroke-width="1.5"')
  svg+=dot(cx,cy,scale*w.camp_radius,'#f4d3aa','stroke="#8c541b"')
  for(const p of sites) if(p[trial.label==='ordinary'?'stock':'far']>0) svg+=dot(X(p.x),Y(p.z),2.4,'#7c6228')
  svg+=rect(base,top,size,size,'none','stroke="#7f9990"')
  svg+=line('M'+(base+size-110)+' '+(top+size-24)+'h'+(scale*24),ink,3)+label(base+size-98,top+size-34,'24 LW',15)
  for (const [offset,title] of [[0,'住人'],[96,'最大距離'],[246,'採取'],[365,'広場帰還 / 外出'],[590,'入庫']]) {
    svg+=label(base+offset,866,title,17,'#466268')
  }
  for (const [i,p] of run.people.entries()) {
    const pts=trial.paths[p.actor].map(([sec,x,z])=>[sec,X(x),Y(z)])
    const id=records.length, color=colors[i], bottom=901+i*34
    records.push({pts,i})
    svg+='<g class="person-'+i+'">'+line('M'+pts.map(row=>row.slice(1).join(',')).join('L'),color,2,'opacity=".83" id="path'+id+'" stroke-linejoin="round"')
    for(const pick of trial.people[i].pickups){
      svg+='<path data-at="'+pick.t+'" d="M'+X(pick.x)+' '+Y(pick.z)+'l6 6 -6 6 -6 -6Z" transform="translate(0,-6)" fill="#ffc443" stroke="#6e4700" stroke-width="1.5"/>'
    }
    svg+=dot(pts.at(-1)[1],pts.at(-1)[2],5.5,color,'id="pos'+id+'" stroke="white" stroke-width="2"')+'</g>'
    svg+=line('M'+base+' '+(bottom-7)+'h22',color,4)+label(base+30,bottom,p.actor.at(-1).toUpperCase(),20,color,700)
    svg+=label(base+96,bottom,p.peak_lw.toFixed(1)+' LW')+label(base+246,bottom,p.picks??p.pickups.length)
    svg+=label(base+395,bottom,p.returns+' / '+(p.outings??p.trips))+label(base+590,bottom,p.unloaded)
  }
}
svg+='</svg>'
fs.writeFileSync(join(dest,'routes.svg'),svg)
function scrub(){
  const seek=document.querySelector('input')
  function draw(){
    const now=+seek.value
    document.querySelector('output').textContent=now+' 秒'
    records.forEach(({pts},id)=>{
      let end=pts.findIndex(row=>row[0]>now)
      if(end<0) end=pts.length
      const [,x,y]=pts[end-1]
      document.getElementById('path'+id).setAttribute('d','M'+pts.slice(0,end).map(r=>r.slice(1).join(',')).join('L'))
      const pos=document.getElementById('pos'+id)
      pos.setAttribute('cx',x)
      pos.setAttribute('cy',y)
    })
    for(const p of document.querySelectorAll('[data-at]'))p.style.display=+p.dataset.at<=now?'':'none'
  }
  seek.oninput=draw
  document.querySelectorAll('button').forEach((b,i)=>b.onclick=()=>{
    const off=b.getAttribute('aria-pressed')==='true'
    b.setAttribute('aria-pressed',String(!off))
    document.querySelectorAll('.person-'+i).forEach(g=>g.style.display=off?'none':'')
  })
  draw()
}
const buttons=colors.map((c,i)=>'<button aria-pressed="true" style="background:'+c+'">'+String.fromCharCode(65+i)+'</button>').join('')
fs.writeFileSync(join(dest,'routes.html'),'<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>四軒村の遠方探索</title><style>body{background:'+paper+';max-width:1440px;margin:auto;color:'+ink+';font:16px sans-serif}nav{display:flex;align-items:center;gap:10px;padding:14px;position:sticky;top:0;background:white}button{color:white;font:bold 18px sans-serif;padding:7px 12px;border:0;border-radius:4px;cursor:pointer}button[aria-pressed=false]{opacity:.3}input{flex:1;min-width:60px}svg{display:block;width:100%;height:auto}output{width:74px}footer{padding:0 2% 20px}</style><nav>'+buttons+'<input aria-label="経過秒" type="range" min="0" max="'+w.seconds+'" value="'+w.seconds+'"><output></output></nav>'+svg+'<footer>ボタンで各人の経路を表示・非表示。つまみで経過秒を変更。集計値は全期間の合計です。</footer><script>const records='+JSON.stringify(records)+';('+scrub.toString()+')()</script></html>')
