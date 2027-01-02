// Observer-only analysis. The simulated resident never reads these positions.
// node night_position_report.cjs TRACE_DIR [ORIGINAL_NEW_1_JSON]
'use strict';
const fs=require('node:fs'), path=require('node:path'), assert=require('node:assert/strict');
const [dir,original]=process.argv.slice(2);
const read=name=>JSON.parse(fs.readFileSync(name,'utf8'));
const trial=read(path.join(dir,'new-1.json'));
const {rows,actor,mode,spread}=read(path.join(dir,'position-trace.json'));
const {actors,home,seconds}=trial.conditions, index=actors.indexOf(actor);
assert(index>=0 && rows.length===seconds && trial.conditions.day===1);
const checks=['conditions','training','trial','resolved','night','goal_steps','cognition','receipts','people','storage'];
if(original){
  const before=read(original);
  for(const key of checks) assert.deepEqual(trial[key],before[key],'Different replay: '+key);
}
const distance=(p,q)=>Math.hypot(p[0]-q[0],p[1]-q[1]);
const length=p=>Math.hypot(...p);
const rounded=x=>Number.isFinite(x)?+x.toFixed(4):null;

const anchors=rows[0].anchors;
const views=trial.night.filter(v=>v.actor===actor);
let previousOrigin=null;
const timeline=rows.map((r,t)=>{
  assert.equal(r.sec,t);
  const p=trial.trial[t].positions[index], actual=distance(home,p);
  assert.equal(views[t].sec,t);
  const frame={sec:t,actual,method:r.method,loop:r.loop_H,width:r.recall?.width,
    cue:r.cue_result?.method,child:r.cue_result ? r.result.H_after-r.result.H_before : null,
    scenes:r.parent?.scenes,stagnation:r.parent?.stagnation,delay:r.parent?.delay};
  const pic=r.picture;
  if(!pic)return {...frame,p};
  assert.equal(pic.heading,trial.trial[t].gaze[index].yaw);
  assert.deepEqual(pic.audit,views[t].recall);
  const yaw=pic.heading*Math.PI/180,s=Math.sin(yaw),c=Math.cos(yaw);
  const world=([right,forward])=>[p[0]+right*c+forward*s,p[1]+forward*c-right*s];
  const inferred=pic.estimate && world(pic.estimate);
  const pose=pic.pose && world(pic.pose.fit.origin);
  const estimate=pic.estimate && length(pic.estimate);
  // Transform into a common frame to cancel the resident's own motion.
  const prior=previousOrigin;
  const correction=prior&&inferred?distance(prior,inferred):null;
  const mismatch=prior&&pose?distance(prior,pose):null;
  const source=views[t].hearth?'hearth':!inferred?'unknown':!prior?'first':
    correction>1e-8?'replaced':'retained';
  if(source==='first'||source==='replaced') assert(pose && distance(pose,inferred)<1e-8);
  const error=inferred?distance(inferred,home):null;
  const cueOnly=!!(pose && inferred && distance(pose,inferred)>1e-8 &&
    pic.fit && distance(pic.fit.origin,pic.pose.fit.origin)<1e-8);
  const matched=(pic.pose?.fit.pairs??[]).map(([i,j,fit])=>{
    const part=pic.parts[i-1],a=anchors[j-1];
    assert.equal(a.rgb,part.rgb);
    return {rgb:part.rgb.toString(16),bearing:rounded(part.bearing),j,fit:rounded(fit),sample:world(part.point).map(rounded),
      remembered:a.point.map((x,k)=>rounded(x+home[k]))};
  });
  previousOrigin=inferred;
  return {...frame,p,inferred,estimate,error,source,uncertainty:inferred ? pic.width : null,pose,
    poseError:pose && distance(pose,home),poseWidth:pic.pose?.width,correction,mismatch,matched,cueOnly,
    near:pic.audit.near,ranked:pic.audit.ranked,selected:pic.audit.selected};
});

const updates=timeline.filter(f=>f.source==='replaced');
const comparisons=timeline.filter(f=>f.scenes!=null);
const viaAlternative=timeline.filter(f=>f.cueOnly && f.ranked);
const firstSec=test=>timeline.find(test)?.sec??null;
// 5 LW is a reporting bin only. The resident does not see this error.
const tally=list=>({updates:list.length,over5:list.filter(f=>f.error>5).length});
console.log({actor,mode,seconds,compared:original?checks:[],hearth:views.filter(v=>v.hearth).length,
  closest:rounded(Math.min(...timeline.map(f=>f.actual))),firstParentH:firstSec(f=>f.loop>0),
  parentRecords:comparisons.length,allStagnation:comparisons.every(f=>!f.scenes && f.stagnation===f.loop),
  cueOutcomes:timeline.filter(f=>f.cue).length,cueHRises:timeline.filter(f=>f.child>0).length,
  two:tally(updates.filter(f=>f.matched.length===2)),more:tally(updates.filter(f=>f.matched.length>2)),
  otherFitRanked:viaAlternative.length,otherFitSelected:viaAlternative.filter(f=>f.selected).length});

// Keep world coordinates in this standalone diagnostic, outside the decision path.
function display(frames,home,scale){
  const el=id=>document.getElementById(id), fmt=x=>Number.isFinite(x)?x.toFixed(3):'—';
  const end=frames.length-1, x=t=>40+930*t/end;
  const status={unknown:'位置不明',first:'最初の推定',retained:'前の推定を維持',replaced:'配置から更新',hearth:'焚き火を視認'};
  const colors=['#bd521d','#256887','#377754'];
  const y=(value,limit,top)=>top+78-value*78/limit;
  let svg='';
  for(const [i,key] of ['error','loop','child'].entries()){
    const top=20+112*i, limit=Math.max(0.001,...frames.map(f=>f[key]||0));
    svg+='<path stroke="#cad4d6" d="M40 '+(top+78)+'H970"/><text x="40" y="'+(top-4)+'">'+
        ['位置誤差（LW）','帰還の親H','目印を使った手段のH増分'][i]+'　最大 '+fmt(limit)+'</text>';
    let path='',pen=false;
    for(const f of frames){
      const value=f[key];
      if(value==null){pen=false;continue}
      const start=i===2?'M'+x(f.sec)+' '+(top+78)+'L':pen?'L':'M';
      path+=start+x(f.sec)+' '+y(value,limit,top);
      pen=true;
    }
    svg+='<path d="'+path+'" stroke="'+colors[i]+'" stroke-width="2" fill="none"/>';
  }
  for(let n=0;n<=6;n++){
    const t=Math.round(end*n/6);
    svg+='<text x="'+x(t)+'" y="350" text-anchor="middle">'+t+'秒</text>';
  }
  el('plot').innerHTML=svg+'<path id="marker" d="M0 0V325" stroke="#222" stroke-dasharray="4 3"/>';
  const slider=el('time');
  slider.max=end;
  function show(sec){
    slider.value=sec;
    const f=frames[sec];
    el('marker').setAttribute('transform','translate('+x(sec)+' 0)');
    el('when').textContent=sec+'秒　'+(status[f.source]||'観測なし');
    el('values').textContent=[
      '拠点までの実距離　'+fmt(f.actual)+'　 推定距離　'+fmt(f.estimate)+'　 位置誤差　'+fmt(f.error),
      '保持した推定の幅　'+fmt(f.uncertainty)+'　 新しい配置の幅　'+fmt(f.poseWidth)+'　 新しい配置の誤差　'+fmt(f.poseError),
      '移動後の見込みと新しい配置のずれ　'+fmt(f.mismatch)+(f.cueOnly && f.ranked?'　 別の配置を目印の順位に使用':''),
      '親H　'+fmt(f.loop)+'　 停滞　'+fmt(f.stagnation)+'　 遅れ　'+fmt(f.delay)+'　 想起の幅　'+(f.width??'—'),
      '前の手段に付いたH増分　'+fmt(f.child)+'　 '+(f.cue||'')+'　 今回の手段　'+(f.method||'—')
    ].join('\n');
    el('pairs').textContent=(f.matched||[]).map(m=>'#'+m.rgb+'　視角 '+m.bearing+'°　→　研修の断片 '+m.j+
      '　一致度 '+m.fit+'　 観測点 ['+m.sample.join(', ')+']　記憶点 ['+m.remembered.join(', ')+']').join('\n')||'独立した配置の推定なし';
  }
  slider.oninput=()=>show(+slider.value);
  el('plot').onclick=e=>{
    const box=el('plot').getBoundingClientRect();
    show(Math.max(0,Math.min(end,Math.round(((e.clientX-box.left)*1000/box.width-40)*end/930))));
  };
  const start=frames.find(f=>f.source==='replaced')?.sec??0;
  const jumps=[start,frames.find(f=>f.child>0)?.sec,frames.find(f=>f.source==='replaced'&&f.sec>start)?.sec,
    frames.find(f=>f.loop>0)?.sec,frames.reduce((a,b)=>a.error>b.error?a:b).sec,end];
  for(const t of new Set(jumps.filter(Number.isFinite))){
    const button=document.createElement('button');
    button.textContent=t+'秒';button.onclick=()=>show(t);el('jumps').append(button);
  }
  el('caption').textContent='位置誤差は推定した拠点中心と実際の中心 ['+home.join(', ')+'] の隔たり。照合の幅の基準は '+scale+
    ' LW。座標は記録後に換算したもので、本人の入力には含まれません。';
  show(start);
}
const html='<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">'+
  '<title>四軒村｜新月の帰還</title><style>body{margin:2em auto;padding:0 1em;max-width:1000px;background:#f8faf9;color:#183243;font:16px/1.65 system-ui}'+
  'svg,input{display:block;width:100%;margin:.6em 0}text{fill:#183243;font:14px system-ui}button{padding:.4em .9em;margin:.25em;border:1px solid #9ab6bd;background:white;border-radius:6px;cursor:pointer}'+
  'h1{font-size:1.5em}h2{font-size:1.1em}#values,#pairs{white-space:pre-line;font-variant-numeric:tabular-nums}#pairs,p{font-size:.88em;color:#405b66}</style>'+
  '<h1>四軒村　新月の帰還　'+actor+' ／ '+mode+'</h1><p id="caption"></p>'+
  '<svg id="plot" viewBox="0 0 1000 360" aria-label="位置誤差、親H、目印の手段のH増分"></svg>'+
  '<input id="time" type="range" min="0" aria-label="観測時刻"><div id="jumps"></div><h2 id="when"></h2>'+
  '<div id="values"></div><h2>この秒の観測から求めた配置</h2><div id="pairs"></div>'+
  '<script>('+display.toString()+')(...'+JSON.stringify([timeline,home,spread]).replaceAll('<','\\u003c')+')</script></html>';
fs.writeFileSync(path.join(dir,'position.html'),html);
