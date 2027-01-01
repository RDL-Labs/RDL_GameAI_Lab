// A view on the measured runs. Never derive a detour from proximity or an
// arrival from the common hearth. Both come from action and storage records.
window.createDetourReplay=function(runs,$){
  const names=['ドングリ限定','全食料'],short=['限定','全食料'];
  const dynamicSites=new Set(runs.flatMap(r=>r.people.flatMap(p=>p.pickups.map(k=>k.siteIndex))));
  const person=i=>'ABCD'[i];
  const sections=[];
  document.body.classList.add('detour');
  document.querySelector('h1').textContent='海辺の四軒村';
  $('subtitle').textContent='帰還中の寄り道　／　4人の行動記録';
  $('loading').textContent='村と住人の記録を読み込んでいます…';
  $('modes').setAttribute('aria-label','帰還中に寄り道できる食料');
  const tab=k=>$('modes').querySelector('[data-mode="'+k+'"]');
  const symbols=[
    '<path fill="#a06026" d="M4 10C3 15 7 19 12 22c5-3 9-7 8-12Z"/><path d="M3 11Q3 5 12 5T21 11Z" fill="#663b17"/><path d="M12 6Q12 2 15 2" stroke="#6b472b" stroke-width="2" fill="none"/><path d="M6.5 13l2 3" stroke="#ffda94" stroke-width="2" stroke-linecap="round"/>',
    '<path fill="#759f36" d="M10 9Q1 9 1 2Q11 2 10 9M12 9Q12 1 22 3Q19 10 12 9"/><g fill="#cd344a"><circle cx="7" cy="12" r="5"/><circle cx="16" cy="12" r="5"/><circle cx="12" cy="17" r="5"/></g><g fill="#ff8895"><circle cx="6" cy="11" r="1.6"/><circle cx="15" cy="11" r="1.6"/><circle cx="11" cy="16" r="1.6"/></g>',
    '<g stroke="currentColor" stroke-width="1.8" fill="none"><rect x="2" y="4" width="8" height="16" rx="2"/><rect x="14" y="4" width="8" height="16" rx="2"/></g>'
  ];
  ['off','on','pair'].forEach((key,i)=>{
    const b=tab(key);
    b.innerHTML='<svg aria-hidden="true" viewBox="0 0 24 24">'+symbols[i]+'</svg>'+(names[i]||'並べて比較');
    $('modes').append(b);
  });
  $('kind').querySelector('[value=return]').textContent='広場通過';
  $('kind').querySelector('[value=deposit]').textContent='自宅入庫';
  $('views').children[0].textContent='村全体';
  $('views').children[1].textContent='地図';
  $('rate').replaceChildren(...[.25,.5,1,2,4,8,16,32].map(x=>new Option(x+' 倍',x,x===1,x===1)));
  document.querySelector('details>div').innerHTML=
    '<p>寄り道をドングリに限った場合と、木苺・果実・貝も候補に入れた場合を比べます。条件を切り替えても時刻と視点は共通です。各条件の秒数は600秒を処理した実時間の平均です。</p>'+
    '<p>下の場面ボタンで寄り道の開始まで移動し、再生すると続きを見られます。並べているときは同じ住人を両画面で追跡します。採取・入庫は動作の終了時に加算されます。寄り道の数は帰還中に採取できた個数です。</p>'+
    '<p>◆ は採取時の住人の位置。色線は直近60秒、地図では全経路です。破線の住人は屋内です。広場通過と自宅への入庫は別の記録です。主観は視線から再描画した映像で、屋内や視線のない時間は省略します。</p>'+
    '<p>ドラッグで移動、ホイールで拡大縮小。左右キーで1秒ずつ、1〜4で住人を追跡、Vで主観、Rで村に戻ります。</p>';
  function decorate(src,side,root){
    src.pickups=src.record.people.flatMap(p=>p.pickups);
    for(const e of src.events){
      if(e.kind==='return')e.text='広場を通過';
      if(e.kind!=='pickup')continue;
      const pickup=src.record.people[e.i].pickups.find(p=>p.t===e.sec);
      if(pickup.detour)e.text='寄り道で'+e.text;
    }
    root.dataset.arm=side?'all':'nuts';
    const summary=document.createElement('div');
    summary.className='totals';
    summary.innerHTML='<span>採取<b></b></span><span>うち寄り道<b></b></span><span>入庫<b></b></span>';
    root.querySelector('.count').append(summary);
    src.counters=summary.querySelectorAll('b');
  }
  function reading(p,sec,i,state,note,latest,picked,unloaded,fmt){
    const extra=p.pickups.filter(e=>e.detour&&e.t<=sec).length;
    [picked,extra,unloaded].forEach((value,j)=>p.counters[j].textContent=value);
    const step=i<0?null:p.record.people[i].detours.find(e=>e.sec===sec);
    p.read.classList.toggle('activeDetour',!!step);
    const status=step?'寄り道　'+approachFoods.get(step.appearance)+(step.action==='walk'?'へ接近':'を採取'):state?.status;
    p.read.textContent=i>=0?person(i)+'　'+status+(note?'　'+note:''):
      latest?fmt(latest.sec)+'　'+person(latest.i)+'　'+latest.text:'記録開始';
  }
  function shortcuts(fmt,colors,jump){
    const tray=document.createElement('div');
    tray.className='highlights';
    tray.innerHTML='<strong>寄り道の場面</strong>';
    document.querySelector('.controls').prepend(tray);
    // Group continuous recorded steps (including successive shell pickups).
    runs.forEach((r,side)=>r.people.forEach((p,i)=>{
      let scene;
      for(const step of p.detours){
        if(!scene||step.sec!==scene.end||step.appearance!==scene.appearance){
          scene={i,side,sec:step.sec,appearance:step.appearance};
          sections.push(scene);
        }
        scene.end=step.sec+1;
      }
    }));
    sections.sort((a,b)=>a.sec-b.sec).forEach(s=>{
      const item=approachFoods.get(s.appearance);
      const b=document.createElement('button');
      b.title=names[s.side]+'　'+person(s.i)+'の寄り道を表示';
      b.innerHTML='<b>'+person(s.i)+'</b>'+item+'<time>'+fmt(s.sec)+'</time>';
      b.dataset.at=s.sec;
      b.style.setProperty('--actor',colors[s.i]);
      b.onclick=()=>jump(s);
      tray.append(b);
      s.btn=b;
    });
  }
  function update(mode,i,sec,seconds,end){
    for(const s of sections){
      const active=(mode==='pair'||mode===(s.side?'on':'off'))&&i===s.i&&s.sec<=sec&&sec<s.end;
      s.btn.setAttribute('aria-current',String(active));
    }
    $('time').style.setProperty('--progress',(seconds/end*100)+'%');
  }
  return {dynamicSites,names,short,decorate,reading,shortcuts,update};
};
