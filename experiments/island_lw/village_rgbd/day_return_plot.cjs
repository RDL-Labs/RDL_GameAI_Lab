// Offline only. Usage: node day_return_plot.cjs DIR npc_c FROM_SEC TO_SEC
// Both bounds are absolute, zero-based pre-action seconds, inclusive.
'use strict';
const fs = require('node:fs');
const {join} = require('node:path');
const {createInterface} = require('node:readline');
const assert = require('node:assert/strict');
const [dir,actor,from,to] = process.argv.slice(2);
assert(dir && /^npc_[a-d]$/.test(actor) && from && to,
  'Usage: node day_return_plot.cjs DIR npc_c FROM_SEC TO_SEC');
const start=Number(from), end=Number(to);
const read=name=>JSON.parse(fs.readFileSync(join(dir,name),'utf8'));
const {conditions:cfg,trial,resolved,views,cognition,people,receipts}=read('day.json');
const {actors,home,seconds,day_seconds:period=seconds}=cfg;
const index=actors.indexOf(actor), person=people[index], history=cognition[actor];
assert(index>=0 && person.actor===actor && history[0].sec===0);
assert(Number.isSafeInteger(start) && Number.isSafeInteger(end) && start>=0 && start<end && end<seconds);
const between=t=>t>=start && t<=end;
const delta=(p,q)=>Math.hypot(p[0]-q[0],p[1]-q[1]);
const short=n=>n==null?null:+n.toPrecision(6);
const point=p=>p.map(short);
const names=new Map();
function code(name){
  if(!names.has(name)) names.set(name,names.size);
  return names.get(name);
}

// Keep the leading candidates and the one actually drawn, even if not in
// the leading group. Totals always use the full pre-draw distribution.
function scoreTable(options,chosen) {
  if(!options?.length) return null;
  const total=options.reduce((s,c)=>s+(c.probability??0),0);
  assert(total===0||Math.abs(1-total)<1e-8);
  const list=options.slice().sort((a,b)=>total?b.probability-a.probability:b.score-a.score);
  const groups=new Map();
  const rows=[];
  for(const [i,c] of list.entries()){
    const m=c.method;
    const key=m.split(/[:_]/,1)[0],g=groups.get(key)??{count:0,p:0};
    g.p+=c.probability??0;g.count++;groups.set(key,g);
    if(i<5 || m===chosen) rows.push([code(m),m===chosen,short(c.probability), short(c.score),
      short(c.forecast_H??c.H),short(c.penalty),short(c.priority),short(c.learned),short(c.prior)]);
  }
  const mass=[...groups].sort((a,b)=>b[1].p-a[1].p).map(([k,g])=>[k,g.count,short(g.p)]);
  return {n:list.length,rows,mass:total?mass:null};
}
async function decisions(){
  const trace=new Map();
  const input=fs.createReadStream(join(dir,'decisions-'+actor+'.jsonl'));
  for await (const line of createInterface({input,crlfDelay:Infinity})){
    const d=JSON.parse(line),t=d.sec;
    if(!between(t)) continue;
    assert(!trace.has(t) && delta(d.position,trial[t].positions[index])<1e-7, 'Trace position mismatch at '+t);
    const c=d.capacity_review;
    trace.set(t,{method:d.plan.method,returning:d.returning,load:d.load,
      homeH:short(d.home_H),move:scoreTable(d.options,d.chosen),family:d.family,
      wear:short(d.wear),fatigue:short(d.fatigue),body:scoreTable(d.capacity_choices,c?.choice),
      review:c && {hours:short(c.return_hours),now:short(c.body_appraisal),forecast:short(c.projected_appraisal)}});
  }
  assert(trace.size,'No decisions found in this interval');
  return trace;
}

async function build(){
  const trace=await decisions(),frames=[],path=[],events=[],marks=[];
  const add=(sec,title,kind)=>{if(between(sec)) events.push({sec,title,kind})};
  let state=0,length=0,sleep=0,previous=null,firstError=null,dark=null,longest=null;
  // Count consecutive observed inactive hypotheses; time asleep is not evidence.
  for(let t=start;t<=end;t++){
    const p=trial[t].positions[index],v=views[t*actors.length+index],d=trace.get(t);
    assert(v.sec===t && v.actor===actor && trial[t].sec===t);
    if(v.options) assert.equal(v.options.total,d?.move?.n??0,'Candidate mismatch at '+t);
    while(history[state+1]?.sec<=t) state++;
    const sleeping=history[state].state==='sleeping';
    if(t>start && sleeping!==frames.at(-1).sleeping) add(sleeping?t-1:t,sleeping?'睡眠の判断':'起床',sleeping?'rest':'wake');
    if(sleeping) sleep++;
    if(t===start) path.push(point(p));
    else{
      const prior=resolved[t-1];
      for(const q of prior.paths[index].slice(1)){
        const next=point(q);
        if(delta(path.at(-1),next)>0) path.push(next);
      }
      assert(delta(prior.paths[index].at(-1),p)<1e-7);
      length+=prior.travel[index];
    }
    const l=v.location;
    let belief=null;
    if(l){
      const a=l.heading*Math.PI/180,c=Math.cos(a),s=Math.sin(a);
      const q=[p[0]+l.right*c+l.forward*s,p[1]+l.forward*c-l.right*s];
      const error=delta(home,q);
      belief={q:point(q),id:l.id,H:short(l.H),R:short(l.R),active:l.effective>0,
        error:short(error),miss:short(v.omission?.added)};
      if(previous?.active && belief.active && previous.error<=5 && error>5 && firstError===null){
        firstError=t; add(t,'位置誤差が5 LWを超える','error');
      }
      if(!belief.active){
        if(!dark || dark.id!==l.id) dark={id:l.id,sec:t,n:0};
        dark.n++;
        if(!longest || dark.n>longest.n) longest=dark;
      }else dark=null;
    }else if(v.observed) dark=null;
    previous=belief;
    frames.push({i:path.length-1,distance:short(delta(p,home)),length:short(length),sleeping,
      action:trial[t].actions[index],belief,d,ranked:v.recall?.checked?v.recall.ranked:null,hearth:v.hearth});
  }
  if(longest){
    let first=longest.sec;
    while(first>start && frames[first-1-start].belief?.id===longest.id) first--;
    if(first<longest.sec) add(first,'位置仮説 #'+longest.id+' の初観測','hypothesis');
    add(longest.sec,'位置仮説 #'+longest.id+' が消灯','dark');
  }
  for(const {t,kind,x,z} of person.pickups) if(between(t)){
    marks.push([t,x,z]);
    const prev=events.at(-1);
    if(prev?.kind==='pick' && prev.sec===t-1 && prev.title===kind){prev.sec=t;prev.n++}
    else events.push({sec:t,title:kind,n:1,kind:'pick'});
  }
  for(const e of events) if(e.kind==='pick') e.title+=' '+e.n+'個を採取';
  for(const r of receipts) if(r.actor===actor) add(r.t,'自宅に'+r.amount+'個入庫','deposit');
  for(const trip of person.trips) if(trip.arrival!=null) add(trip.arrival,'広場に帰還','home');
  const fire=frames.findIndex(f=>f.hearth);
  if(fire>=0) add(start+fire,'焚き火を視認','fire');
  for(let t=start+1;t<=end;t++) if(t%period===0) add(t,'日付変更','date');
  events.sort((a,b)=>a.sec-b.sec);
  const data={start,end,period,dusk:cfg.dusk_us/1e6,seed:cfg.seed,day:cfg.day??1,home,clearing:cfg.clearing,
    actor:actor.slice(-1).toUpperCase(),house:[cfg.houses[actor].x,cfg.houses[actor].z],
    frames,path,events,marks,names:[...names.keys()],sleep};
  const file=join(dir,'return-'+actor+'.html');
  fs.writeFileSync(file,page(data));
  console.log(file,{frames:frames.length,decisions:trace.size,events:events.length,bytes:fs.statSync(file).size});
}

// Self-contained client. Coordinates for comparison are evaluated offline,
// never supplied back to the observer or to its candidate selection.
function viewer({start,end,period,day,dusk,home,house,clearing,actor,frames,path,events,marks,names,sleep}){
  const $=id=>document.getElementById(id),num=(x,n=2)=>x==null?'—':x.toFixed(n);
  const number=x=>x.toLocaleString('ja-JP'), pct=x=>x==null?'—':x>0 && x<.001?'<0.1%':num(100*x,1)+'%';
  const put=(id,text)=>{$(id).textContent=text};
  const stamp=t=>(day+Math.floor(t/period))+'日目 '+number(t%period)+'秒';
  const selected=events.find(e=>e.kind==='dark')??events.find(e=>e.kind==='error');
  let t=selected?.sec??start;
  const labels={walk:'歩行',run:'走行',scan:'見回し',climb:'登攀',rest:'休息',eat:'食事',
    pickup:'採取',deposit:'入庫',inactive:'待機',retrieve:'出庫'};
  const methods={survey:'見回し',sleep_here:'現地で眠る',sleep_then_home:'眠ってから帰る',home:'帰る',continue:'続ける',
    rest:'休息',opening:'隙間',cue:'目印',step:'一歩',reposition:'位置替え',ground:'地面',mb:'MB',climb:'登攀',goal:'目標',horizon:'遠景'};
  const method=m=>methods[m]??m?.replace(/^reposition_(-?\d+)$/,'位置替え $1°')
    .replace(/^step_(-?\d+)$/,'一歩 $1°').replace(/^opening:/,'隙間 ').replace(/^cue:/,'目印 ')
    .replace(/^mb_recheck:home:(.{4}).*$/,'帰還の再確認 $1').replace(/^目印 surface:grass:/,'目印 草地 ')
    .replace(/^goal_arrival:food$/,'食料へ接近').replace(/^goal_arrival:home$/,'拠点へ接近')??'—';
  const family={home:'帰還',food:'食料'};
  const color={actual:'#ffce76',estimate:'#ff8c78',current:'#63e3d2',muted:'#a9bdca'};
  const select=$('events'),slider=$('seek');
  select.add(new Option('場面を選ぶ',''));
  const titles=new Map();
  for(const e of events) titles.set(e.sec,(titles.has(e.sec)?titles.get(e.sec)+'・':'')+e.title);
  for(const [sec,title] of titles) select.add(new Option(stamp(sec)+'　'+title,sec));
  slider.max=end;slider.min=start;
  put('range',stamp(start)+' 〜 '+stamp(end));
  put('total',num(frames.at(-1).length,1)+' LW');
  put('sleep',number(sleep)+'秒');
  function canvas(id){
    const el=$(id), c=el.getContext('2d'), w=el.clientWidth,h=el.clientHeight;
    const ratio=Math.min(devicePixelRatio||1,3);
    el.width=w*ratio;el.height=h*ratio;c.scale(ratio,ratio);c.lineJoin='round';c.lineCap='round';
    return {c,w,h};
  }
  function text(c,value,x,y,fill,align='left',size=12){
    c.font='600 '+size+'px system-ui,sans-serif';c.textAlign=align;c.textBaseline='middle';
    c.fillStyle=fill;c.fillText(value,x,y);
  }
  let xmin=Infinity,xmax=-Infinity,zmin=Infinity,zmax=-Infinity;
  function include([x,z]){
    xmin=Math.min(xmin,x);xmax=Math.max(xmax,x);zmin=Math.min(zmin,z);zmax=Math.max(zmax,z);
  }
  path.forEach(include);
  for(const f of frames) if(f.belief) include(f.belief.q);
  for(const p of [house,home]) include(p);
  function chart(f){
    const {c,w,h}=canvas('route');
    const scale=Math.min((w-54)/Math.max(10,xmax-xmin),(h-48)/Math.max(10,zmax-zmin));
    const X=x=>w/2+(x-(xmin+xmax)/2)*scale,Y=z=>h/2-(z-(zmin+zmax)/2)*scale;
    function disk(p,r,fill,line,width=1){
      c.beginPath();c.arc(X(p[0]),Y(p[1]),r,0,2*Math.PI);
      if(fill){c.fillStyle=fill;c.fill()}
      if(line){c.strokeStyle=line;c.lineWidth=width;c.stroke()}
    }
    function stroke(points,line,width){
      c.beginPath(); for(const [x,z] of points) c.lineTo(X(x),Y(z));
      c.strokeStyle=line;c.lineWidth=width;c.stroke();
    }
    const spacing=scale>16?2:10;
    c.fillStyle='#132b38';c.fillRect(0,0,w,h);
    c.strokeStyle='#1d3b49';c.lineWidth=1;c.beginPath();
    for(let x=Math.ceil(xmin/spacing)*spacing;x<=xmax;x+=spacing){c.moveTo(X(x),0);c.lineTo(X(x),h)}
    for(let z=Math.ceil(zmin/spacing)*spacing;z<=zmax;z+=spacing){c.moveTo(0,Y(z));c.lineTo(w,Y(z))}
    c.stroke();
    text(c,'↑ 北',w-13,17,color.muted,'right');
    text(c,spacing+' LW',16,h-22,color.muted);
    c.fillStyle=color.muted;c.fillRect(16,h-13,spacing*scale,2);
    c.setLineDash([4,4]);disk(home,clearing*scale,'#ffcd7513','#ffcd7566');c.setLineDash([]);
    stroke(path,'#365363',1.5);
    stroke(path.slice(0,f.i+1),'#439e9f',1.5);
    stroke(path.slice(Math.max(0,f.i-85),f.i+1),color.current,2.4);
    for(const [sec,x,z] of marks) if(sec<=t) disk([x,z],3,'#d1f5ac','#233848');
    disk(home,6,color.actual,'#233848',2);
    const hx=X(house[0]),hy=Y(house[1]);
    c.fillStyle='#fff3d4';c.beginPath();c.moveTo(hx-5,hy-1);c.lineTo(hx,hy-6);c.lineTo(hx+5,hy-1);
    c.lineTo(hx+5,hy+5);c.lineTo(hx-5,hy+5);c.fill();
    const p=path[f.i],b=f.belief;
    if(b){
      const q=b.q,ink=b.active?color.estimate:color.muted;
      c.setLineDash([4,4]);stroke([p,q],ink,1.6);c.setLineDash([]);
      disk(q,8,null,ink,2);disk(q,2,ink);
    }
    disk(p,10,color.current,'#132b38',2);text(c,actor,X(p[0]),Y(p[1]),'#112c39','center',13);
  }

  // Cache the time-independent strokes for mobile scrubbing. No interpolation
  // across sleep or missing observations.
  let baseline;
  function timeline(){
    const {c,w,h}=canvas('times'),X=k=>k*(w-1)/(end-start);
    if(!baseline){
      drawBands(c,w,h,X);
      baseline=document.createElement('canvas');
      baseline.width=c.canvas.width;baseline.height=c.canvas.height;
      baseline.getContext('2d').drawImage(c.canvas,0,0);
    }else c.drawImage(baseline,0,0,w,h);
    const x=X(t-start);c.fillStyle='#ffffff';c.fillRect(x-1,0,2,h);
  }
  function drawBands(c,w,h,X){
    const max=frames.reduce((m,f)=>Math.max(m,f.distance,f.belief?.error??0),1);
    const top=Math.ceil(max/10)*10,Y=n=>h-9-n*(h-22)/top;
    for(let i=0;i<frames.length;i++){
      if((start+i)%period>=dusk){c.fillStyle='#19394b';c.fillRect(X(i),0,1,h)}
      if(frames[i].sleeping){c.fillStyle='#42596e';c.fillRect(X(i),0,1,h)}
    }
    for(const [field,col] of [['error',color.estimate],['distance',color.current]]){
      c.beginPath();c.strokeStyle=col;c.lineWidth=1.35;
      let pen=false;
      frames.forEach((f,i)=>{
        const v=field==='error'?(f.belief?.active?f.belief.error:null):f.distance;
        if(v==null){pen=false;return}
        if(pen) c.lineTo(X(i),Y(v)); else c.moveTo(X(i),Y(v));
        pen=true;
      });
      c.stroke();
    }
    for(let j=(Math.floor(start/period)+1)*period;j<end;j+=period){
      const x=X(j-start);
      c.fillStyle=color.muted;c.fillRect(x,0,1,h);
      text(c,(day+j/period)+'日目',x+5,11,'#e3f1f4','left',11);
    }
    text(c,top+' LW',6,10,color.muted,'left',11);
    for(const [sec] of marks){c.fillStyle='#d1f5ac';c.fillRect(X(sec-start),h-5,2,5)}
  }

  function scores(id,s,explain){
    const panel=$(id);panel.replaceChildren();
    if(!s){panel.textContent=explain;return}
    const table=document.createElement('table');
    const head=table.createTHead().insertRow();
    for(const label of ['候補','抽選確率','得点','適用H','減点'])head.insertCell().textContent=label;
    const body=table.createTBody();
    for(const [n,chosen,p,score,H,penalty,base,learn,prior] of s.rows){
      const row=body.insertRow();
      if(chosen) row.className='chosen';
      row.title=names[n]+'  基礎 '+num(base,3)+'  学習 '+num(learn,3)+'  観測 '+num(prior,3);
      for(const cell of [(chosen?'✓ ':'')+method(names[n]),pct(p),num(score),num(H),num(penalty)]){
        row.insertCell().textContent=cell;
      }
    }
    panel.append(table);
  }
  function update(sec){
    t=Math.min(end,Math.max(start,Math.round(sec)));
    const f=frames[t-start],b=f.belief,d=f.d;
    slider.value=t;
    select.value=titles.has(t)?String(t):'';
    put('stamp',stamp(t));put('abs','通算 '+number(t)+'秒');
    put('phase',t%period>=dusk?'夜':'昼');
    put('action',f.sleeping?'睡眠':labels[f.action]??f.action);
    put('event',titles.get(t)??(d?.method?method(d.method):''));
    put('distance',num(f.distance));
    put('error',b?.active?num(b.error):'—');
    put('travel',num(f.length,1));
    put('stock',d?.load==null?'—':d.load+'個');
    put('location',b?'#'+b.id+(b.active?'　有効':'　消灯'):'未観測');
    put('binding',num(b?.R,4));put('h',num(b?.H,4));
    put('delta',b?.miss>0?'+'+num(b.miss,4):'—');
    put('goal',d?(d.returning?'帰還':'帰還以外'):'—');
    put('homeH',num(d?.homeH,3));put('rank',f.ranked==null?'—':f.ranked+'件');
    put('count',d?.move?(family[d.family]??d.family)+'　'+d.move.n+'件':'抽選なし');
    put('context',f.sleeping?'睡眠中は観測なし':!b?'位置仮説なし':b.active?'実際と推定の広場の距離を誤差として表示':'消灯した仮説を灰色で表示。誤差集計から除外');
    put('breakdown',d?.move?.mass?.map(([k,n,p])=>(methods[k]??k)+n+'件 '+pct(p)).join(' ／ ')??'');
    scores('choices',d?.move,f.sleeping?'睡眠中':'この秒の移動抽選はありません');
    $('body').hidden=!d?.body;
    if(d?.body){
      scores('limits',d.body,'');
      put('physical','消耗 '+num(d.wear,4)+'　疲労 '+num(d.fatigue,4)+
        (d.review?'　帰還見込み '+num(d.review.hours,3)+'時間':''));
      put('appraisal',d.review?'身体評価　現在 '+num(d.review.now,4)+' ／ 作業して帰還後の見込み '+num(d.review.forecast,4):'');
    }
    chart(f);timeline();
    $('previous').disabled=t===start;$('next').disabled=t===end;
  }
  select.onchange=()=>{if(select.value)update(+select.value)};
  slider.oninput=()=>update(+slider.value);
  $('previous').onclick=()=>update(t-1);
  $('next').onclick=()=>update(t+1);
  $('times').onclick=e=>{const r=e.currentTarget.getBoundingClientRect();update(start+(end-start)*(e.clientX-r.x)/r.width)};
  const quick=[['区間初め',start],['誤差拡大',events.find(e=>e.kind==='error')?.sec],
    ['最後の採取',events.filter(e=>e.kind==='pick').at(-1)?.sec],['仮説消灯',events.find(e=>e.kind==='dark')?.sec],
    ['睡眠判断',events.find(e=>e.kind==='rest')?.sec],['最終起床',events.filter(e=>e.kind==='wake').at(-1)?.sec],
    ['広場へ',events.filter(e=>e.kind==='home').at(-1)?.sec],['区間末',end]];
  for(const [caption,k] of quick) if(k!=null){
    const b=document.createElement('button');b.textContent=caption;b.onclick=()=>update(k);$('jumps').append(b);
  }
  window.addEventListener('resize',()=>{baseline=null;update(t)});update(t);
}
function page(data){
  return `<!doctype html>
<html lang="ja"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>四軒村　住人${data.actor}の帰り道</title>
<style>
*{box-sizing:border-box}
body{margin:0;background:#e8ede9;color:#173d42;font:14px/1.55 system-ui,"Yu Gothic",sans-serif;font-variant-numeric:tabular-nums}
main{max-width:1260px;padding:22px 28px 34px;margin:auto}
header,.spread,nav,.bar,.legend,.inline{display:flex;align-items:center;gap:10px}
header,.bar{justify-content:space-between}
header{margin-bottom:15px;gap:20px}
small,footer,.muted{color:#516a6a;font-size:12px}
h1,h2,h3,p{margin:0}
h1{font-size:clamp(21px,3vw,29px);line-height:1.35}
h2{font-size:17px}
h3{font-size:15px}
.kicker{font-size:11px;font-weight:bold;letter-spacing:.16em;color:#146d61}
.summary{display:flex;gap:24px}
.summary strong{display:block;font-size:18px}
.spread{align-items:flex-start;gap:16px}
.primary{flex:1.65;min-width:0}
aside{flex:1;min-width:354px}
.card{border:1px solid #ccd9d1;background:#fffffc;border-radius:16px;overflow:hidden}
.panel{padding:15px 17px}
.card+.card{margin-top:12px}
canvas{display:block;width:100%}
#route{aspect-ratio:1.66}
#times{height:81px;cursor:crosshair}
.chart{background:#132b38;color:#dcebec;border-radius:16px;overflow:hidden}
.legend{gap:14px;padding:11px 15px 0;font-size:12px;flex-wrap:wrap}
.legend span:before{display:inline-block;content:'';width:9px;height:9px;border-radius:50%;background:var(--tone);margin-right:5px}
.bar{gap:8px;flex-wrap:wrap}
.chip{font-size:12px;background:#ebf1ec;color:#245c55;padding:3px 8px;border-radius:7px;font-weight:600}
#stamp{font-size:19px;font-weight:700}
#event{font-size:13px;color:#1b6e64;text-align:right;overflow-wrap:anywhere}
#context,.chart .legend{color:#c1d7dc;font-size:12px}
#context{padding:5px 15px 12px}
#jumps{display:flex;flex-wrap:wrap;gap:5px}
nav{margin:8px 0}
button,select{cursor:pointer;background:#fff;border:1px solid #c7d9d2;color:#184b48;font:inherit;border-radius:8px;padding:6px 10px}
button:hover,button:focus-visible{background:#e6f6ef;border-color:#599f8d}
button:disabled{opacity:.45}
#jumps button{font-size:12px}
select{width:100%;margin:9px 0 0}
#seek{min-width:0;flex:1;cursor:grab;accent-color:#047565}
#range{margin-top:2px}
.grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:6px;font-size:12px;color:#546c6b;margin-top:11px}
.grid b{display:block;font-size:19px;color:#173d42;font-weight:650;white-space:nowrap}
hr{border:0;border-top:1px solid #dfe7e2;margin:14px 0}
#h,#error{color:#ad4c3a}
table{width:100%;border-collapse:collapse;font-size:12px;margin:10px 0}
tr{border-bottom:1px solid #e1e9e4}
td{padding:5px 3px;text-align:right}
td:first-child{text-align:left;max-width:144px;overflow-wrap:anywhere}
thead{color:#63807c;font-size:11px}
.chosen{background:#d9efe7;font-weight:bold;color:#14594a}
#breakdown{margin:8px 0;font-size:12px}
footer{margin-top:16px}
@media(max-width:900px){
 main{padding:14px;max-width:750px}.spread{display:block}aside{margin-top:14px;min-width:0}
 .summary{gap:12px}.summary strong{font-size:15px}#stamp{font-size:17px}
}
@media(max-width:540px){
 main{padding:10px}.summary{display:none}.panel{padding:11px 12px}
 .grid b{font-size:17px}.legend{font-size:11px;gap:8px}button{padding:7px 9px}
 #route{aspect-ratio:1.4}.grid{font-size:11px}td{font-size:11px;padding:5px 2px}
}
</style>
<main>
 <header>
  <div><p class="kicker">四軒村　/　行動の記録　　SEED ${data.seed}</p>
  <h1>住人${data.actor}の帰り道</h1><p class="muted" id="range"></p></div>
  <div class="summary"><div><small>区間の移動量</small><strong id="total"></strong></div><div><small>睡眠時間</small><strong id="sleep"></strong></div></div>
 </header>
 <div class="spread">
  <section class="primary">
   <div class="chart">
    <div class="legend"><span style="--tone:#63e3d2">本人と軌跡</span><span style="--tone:#ffce76">広場</span><span style="--tone:#ff8c78">推定した広場</span><span style="--tone:#d1f5ac">採取地点</span>　⌂ 自宅</div>
    <canvas id="route" aria-label="実際の経路と見込んだ広場の位置"></canvas>
    <p id="context"></p>
   </div>
   <article class="card panel" style="margin-top:12px">
    <div class="bar"><div class="inline"><span id="phase" class="chip"></span><span id="stamp"></span></div><small id="abs"></small></div>
    <div class="bar"><span id="action" class="chip"></span><b id="event"></b></div>
    <div class="chart" style="margin-top:10px">
      <div class="legend"><span style="--tone:#63e3d2">広場までの距離</span><span style="--tone:#ff8c78">位置誤差</span><span style="--tone:#647a90">睡眠</span></div>
      <canvas id="times" aria-label="区間全体の距離・位置誤差と睡眠"></canvas>
    </div>
    <nav><button id="previous" aria-label="1秒戻る">−1秒</button><input type="range" id="seek" aria-label="経過秒"><button id="next" aria-label="1秒進む">＋1秒</button></nav>
    <div id="jumps"></div>
    <select id="events" aria-label="発生した出来事"></select>
   </article>
  </section>
  <aside>
   <article class="card panel">
    <div class="bar"><h2>広場の見込み</h2><span class="chip" id="location"></span></div>
    <div class="grid">
      <div>実距離（LW）<b id="distance"></b></div><div>誤差（LW）<b id="error"></b></div><div>累積移動（LW）<b id="travel"></b></div>
      <div>拘束 R<b id="binding"></b></div><div>位置 H<b id="h"></b></div><div>目印不在の加算<b id="delta"></b></div>
    </div>
    <hr>
    <div class="bar"><h3>目的</h3><span class="chip" id="goal"></span></div>
    <div class="grid">
      <div>帰還 H<b id="homeH"></b></div><div>拠点由来の目印<b id="rank"></b></div><div>所持数（全品）<b id="stock"></b></div>
    </div>
   </article>
   <article class="card panel" id="body" hidden>
    <h2>身体の消耗による判断</h2>
    <div id="limits"></div><small id="physical"></small><p class="muted" id="appraisal"></p>
   </article>
   <article class="card panel">
    <div class="bar"><h2>移動候補</h2><span class="chip" id="count"></span></div>
    <p id="breakdown"></p>
    <div id="choices"></div>
    <p class="muted">✓ は抽選で選ばれた候補。方法別の確率は全候補の合計、表には上位5件と選択分を表示。適用Hは各候補の減点に使った値です。目印には、拠点の記憶との照合で順位を得なかった候補も含まれます。</p>
   </article>
  </aside>
 </div>
 <footer>時刻は行動前の観測時点。採取・帰還・入庫は完了時刻で表示します。地図の上が北。暗い線はこの先の経路、広場の破線は半径${data.clearing} LWの範囲。推定点は本人が感じた方向と距離を観察用に地図へ投影したものです。— は観測・判断の記録がない項目です。</footer>
</main>
<script>(${viewer.toString()})(${JSON.stringify(data).replaceAll('<','\\u003c')});</script>
</html>
`;
}

build().catch(error=>{console.error(error);process.exitCode=1});
