// Offline only. Elapsed seconds index pre-action poses. Outcomes use the
// end of the recorded step. No replay control is an input to the simulation.
(async function farReplay(){
  'use strict';
  const $=id=>document.getElementById(id);
  const {timings,field,runs,states}=await unpack();
  async function unpack(){
    const bytes=Uint8Array.from(atob($('data').textContent),c=>c.charCodeAt(0));
    $('data').remove();
    const stream=new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
    return new Response(stream).json();
  }
  const T=window.THREE, canvas=$('scene');
  const renderer=new T.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});
  const detour=window.createDetourReplay?.(runs,$);
  const updateStock=installFarField(field,detour?.dynamicSites);
  const stage=createVillageStage(T,renderer,null,null,runs[0].layout,true);
  const {scene,sun,landscape,people,homes,cabins,updateProps}=stage;
  const eyes=villageFirstPerson(T,cabins);
  const camera=new T.OrthographicCamera(-1,1,1,-1,.1,1200);
  const vector=new T.Vector3(), clamp=(v,lo,hi)=>Math.max(lo,Math.min(hi,v));
  const end=runs[0].frames.length, same=runs.length===1;
  const labels={walk:'歩く',rest:'休息',scan:'見回す',pickup:'採取',eat:'食事',deposit:'入庫',
    retrieve:'取り出す',process_food:'加工',climb:'乗り越える',run:'走る',inactive:'活動なし'};
  const fmt=t=>[Math.floor(t/3600),Math.floor(t/60)%60,Math.floor(t%60)].slice(detour?1:0)
    .map(n=>String(n).padStart(2,'0')).join(':');
  const shown=people.map(()=>true);
  const colors=homes.map(h=>h.accent);
  let mode='pair', seconds=0, follow=-1, view='home', pov=false, zoom=1, panX=0, panZ=0;
  let playing=false, last=0, dirty=true;
  $('time').max=end;
  $('duration').textContent='/ '+fmt(end);
  if(!detour)$('subtitle').textContent=end.toLocaleString('ja-JP')+' 秒　'+(same?'行動・経路一致':'行動記録に差あり');
  const button=(parent,cls,title,click)=>{
    const b=document.createElement('button');
    b.className=cls;b.title=title;b.setAttribute('aria-label',title);b.onclick=click;parent.append(b);
    return b;
  };
  function press(b,value){b.setAttribute('aria-pressed',String(value));}
  function watch(i){
    follow=i;shown[i]=true;view='track';zoom=1;dirty=true;
  }
  function reset(target){
    view=target;follow=-1;pov=false;panX=panZ=0;zoom=1;dirty=true;
  }
  const buttons=people.map((p,i)=>{
    p.root.traverse(n=>n.layers.set(1));
    const id=homes[i].id,group=document.createElement('div');
    group.className='actor';group.style.setProperty('--dye',colors[i]);$('people').append(group);
    const track=button(group,'track',id+' を追跡',()=>watch(i));track.textContent=id;
    const show=button(group,'show',id+' の表示を切替',()=>{
      shown[i]=!shown[i];
      if(follow===i&&!shown[i])reset('home');
      dirty=true;
    });
    show.innerHTML='<svg viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true"><path d="M1 10 Q10 -2 19 10 Q10 22 1 10Z"/><circle cx="10" cy="10" r="2.9"/><path class="hide" d="M2 2L18 18"/></svg>';
    return {track,show};
  });
  function trail(track,i){
    const points=[];
    // Include recorded intermediate collisions as well as integer poses.
    const counts=track.map(row=>{
      const parts=row[i].segments||[row[i]];
      const count=points.length;
      for(const part of parts)points.push(new T.Vector3(part.x,.14,part.z));
      return count;
    });
    const line=new T.Line(new T.BufferGeometry().setFromPoints(points),
      new T.LineBasicMaterial({color:colors[i],transparent:true,opacity:.92,depthTest:false,depthWrite:false}));
    line.renderOrder=5;scene.add(line);
    return {line,counts};
  }
  const sources=runs.map(record=>{
    const track=villageTrack(record.frames,record.finalPositions);
    return {record,track,events:villageOutcomes(record.people),lines:people.map((_,i)=>trail(track,i))};
  });
  const panels=timings.map((time,index)=>{
    const src=sources[index]||sources[0];
    const root=$('panel').content.firstElementChild.cloneNode(true);
    $('panels').append(root);
    const get=selector=>root.querySelector(selector);
    get('strong').textContent=detour?detour.names[index]:'目印MB '+(index?'あり':'なし');
    get('.tag span').textContent=(detour?'平均処理 ':'処理 ')+time.toFixed(detour?2:1)+' 秒';
    if(detour)detour.decorate(src,index,root);
    const pins=people.map((_,i)=>{
      const pin=button(get('.pins'),'pin',homes[i].id+' を追跡',()=>watch(i));
      pin.style.setProperty('--dye',colors[i]);pin.textContent=homes[i].id;
      return pin;
    });
    const finds=src.record.people.flatMap((person,i)=>person.pickups.map(p=>{
      const title=fmt(p.t)+'　'+homes[i].id+'　'+p.kind;
      const pin=button(get('.pins'),'find',title,()=>jump({i,sec:p.t,kind:'pickup'}));
      return {pin,i,at:p.t,pos:villagePoint([p.x,p.z])};
    }));
    return {...src,root,pins,finds,read:get('.reading'),count:get('.count'),missing:get('.missing'),
      activities:villageActivities({...src.record,cognition:states[index]})};
  });
  // Compare both clocks together even when only one run has an event.
  function pickMode(value){
    mode=value;
    for(const button of $('modes').children)press(button,button.dataset.mode===mode);
    panels.forEach(({root},i)=>root.hidden=mode===(i?'off':'on'));
    rebuildEvents();resize();
  }
  for(const b of $('modes').children)b.onclick=()=>pickMode(b.dataset.mode);
  let events=[];
  const preview=e=>e.sec-(['pickup','deposit'].includes(e.kind)?.45:0);
  function jump(e){
    if(!e)return;
    watch(e.i);seek(preview(e));
    if(['pickup','deposit'].includes(e.kind)){
      $('rate').value='1';zoom=1.65;
    }
  }
  function rebuildEvents(){
    events=panels.flatMap((p,k)=>p.root.hidden||(same&&mode==='pair'&&k)?[]:
      p.events.filter(e=>e.kind===$('kind').value).map(e=>({...e,side:k})))
      .sort((a,b)=>a.sec-b.sec||a.i-b.i);
    const options=events.map((e,j)=>new Option((!same&&mode==='pair'?(detour?detour.short[e.side]+' ':(e.side?'あり ':'なし ')):'')+
      fmt(e.sec)+'　'+homes[e.i].id+'　'+e.text,j));
    $('event').replaceChildren(new Option(events.length?'場面を選ぶ（'+events.length+'）':'記録なし',''),...options);
    $('event').disabled=!events.length;
    $('ticks').replaceChildren(...events.map(e=>{
      const m=document.createElement('i');m.style.left=e.sec/end*100+'%';return m;
    }));
    dirty=true;
  }
  $('kind').onchange=rebuildEvents;
  $('event').onchange=()=>{if($('event').value!=='')jump(events[+$('event').value]);};
  $('next').onclick=()=>jump(events.find(e=>preview(e)>seconds+.001));
  $('prev').onclick=()=>jump(events.findLast(e=>preview(e)<seconds-.001));
  $('map').onclick=()=>reset('map');
  $('home').onclick=()=>reset('home');
  $('eyes').onclick=()=>{
    if(follow<0)watch(0);
    pov=!pov;dirty=true;
  };
  $('foot').onchange=$('trail').onchange=()=>dirty=true;
  function pause(){
    playing=false;$('play').textContent='▶';$('play').setAttribute('aria-label','再生');
  }
  function seek(t){seconds=clamp(t,0,end);pause();dirty=true;}
  $('time').oninput=e=>seek(+e.target.value);
  $('back').onclick=()=>seek(seconds-1);
  $('step').onclick=()=>seek(seconds+1);
  $('play').onclick=()=>{
    if(playing){pause();return;}
    if(seconds>=end)seconds=0;
    playing=true;last=performance.now();$('play').textContent='Ⅱ';$('play').setAttribute('aria-label','一時停止');
  };
  function magnify(factor){if(!pov){zoom=clamp(zoom*factor,.3,view==='map'?55:5);dirty=true;}}
  $('in').onclick=()=>magnify(1.4);
  $('out').onclick=()=>magnify(1/1.4);
  canvas.addEventListener('wheel',e=>{e.preventDefault();magnify(Math.exp(-.0015*e.deltaY));},{passive:false});
  let drag;
  canvas.onpointerdown=e=>{
    if(pov||e.button!==0)return;
    const p=panels.find(p=>!p.root.hidden&&p.root.getBoundingClientRect().left<=e.clientX &&
        p.root.getBoundingClientRect().right>=e.clientX&&p.root.getBoundingClientRect().top<=e.clientY &&
        p.root.getBoundingClientRect().bottom>=e.clientY);
    if(!p?.center)return;
    drag={id:e.pointerId,x:e.clientX,y:e.clientY,...p.center};
    canvas.setPointerCapture(e.pointerId);
  };
  canvas.onpointermove=e=>{
    if(e.pointerId!==drag?.id)return;
    if(follow>=0){view='free';follow=-1;}
    panX=clamp(drag.cx-(e.clientX-drag.x)*drag.unit,-fieldSide/2,fieldSide/2);
    panZ=clamp(drag.cz-(e.clientY-drag.y)*drag.unit/Math.sin(drag.tilt),-fieldSide/2,fieldSide/2);
    dirty=true;
  };
  canvas.onlostpointercapture=()=>drag=null;
  document.addEventListener('keydown',e=>{
    if(e.altKey||e.ctrlKey||e.metaKey||e.target.matches('input, select, summary'))return;
    const key=e.key.toLowerCase();
    if(key===' ' && !e.target.matches('button'))$('play').click();
    else if(key==='arrowleft')$('back').click();
    else if(key==='arrowright')$('step').click();
    else if(key==='v')$('eyes').click();
    else if(key==='r')reset('home');
    else if(/^[1-4]$/.test(key))watch(+key-1);
    else return;
    e.preventDefault();
  });

  let lightX=0,lightZ=0;
  function resize(){
    const {width,height}=canvas.getBoundingClientRect();
    renderer.setPixelRatio(Math.min(1.5,window.devicePixelRatio,2100/width));
    renderer.setSize(width,height,false);dirty=true;
  }
  new ResizeObserver(resize).observe(canvas);
  function pose(p,sec){
    const outdoors=[];
    const states=p.track[sec].map((row,i)=>{
      const actor=people[i], state=villagePose(row,seconds-sec);
      const {x,z,angle,speed,action}=state;
      const indoor=homes.some(h=>villageInterior(x,z,h));
      const activity=villageActivity(p.activities,i,seconds);
      actor.root.position.set(x,0,z);actor.root.rotation.y=angle;
      actor.shadow.position.set(x+.06,.016,z+.02);
      actor.root.visible=actor.shadow.visible=shown[i]&&!indoor;
      if(actor.root.visible){
        outdoors.push(actor);actor.animate(seconds,speed,action,follow===i,activity.gesture);
        const frame=p.record.frames[sec];
        if(frame?.gaze?.[i]?.pursuit)villageFollowHead(frame.gaze[i],frame.positions[i],actor);
      }
      const status=action==null?'記録終了':indoor?'屋内':activity.state==='sleeping'?'睡眠中':
        activity.gesture?.item?activity.gesture.item+'を'+labels[action]:labels[action]||action;
      return {x,z,angle,indoor,status};
    });
    return {states,outdoors};
  }
  function overhead(p,states,width,height){
    const aspect=width/height;
    const tilt=view==='map'?Math.PI/2-.001:follow>=0||view==='free'?.61:.79;
    const [cx,cz]=follow<0?[panX,panZ]:[states[follow].x,states[follow].z];
    const span=view==='map'?(fieldSide+24)*Math.max(1,aspect):
      follow>=0||view==='free'?Math.max(11,8.5*aspect):Math.max(37,31*aspect);
    const wide=clamp(span/zoom,4.5,(fieldSide+36)*Math.max(1,aspect));
    p.center={cx,cz,unit:wide/width,tilt};
    camera.left=-wide/2;camera.right=wide/2;
    camera.top=wide/(aspect*2);camera.bottom=-camera.top;
    const distance=400, heightAt=follow>=0?.7:1.2;
    camera.position.set(cx,heightAt+distance*Math.sin(tilt),cz+distance*Math.cos(tilt));
    camera.lookAt(cx,heightAt,cz);
    camera.updateProjectionMatrix();camera.updateMatrixWorld();
    return p.center;
  }
  function pin(node,show,w,h,x,y,z){
    node.hidden=!show;
    if(!show)return;
    vector.set(x,y,z).project(camera);
    node.hidden=Math.abs(vector.x)>1||Math.abs(vector.y)>1;
    node.style.left=(1+vector.x)*w/2+'px';node.style.top=(1-vector.y)*h/2+'px';
  }
  function drawSide(p,sec,bounds){
    const rect=p.root.getBoundingClientRect(),{width:w,height:h}=rect;
    const x=rect.left-bounds.left,y=bounds.bottom-rect.bottom;
    renderer.setViewport(x,y,w,h);renderer.setScissor(x,y,w,h);
    if(detour)updateStock(p.pickups,sec);
    const {states,outdoors}=pose(p,sec);
    const {cx,cz,tilt}=overhead(p,states,w,h);
    if(Math.hypot(cx-lightX,cz-lightZ)>5){
      lightX=cx;lightZ=cz;
      sun.position.set(cx-9,14,cz-5);sun.target.position.set(cx,0,cz);
      renderer.shadowMap.needsUpdate=true;
    }
    landscape(seconds,false,pov?null:outdoors,tilt);updateProps(seconds);
    for(const src of sources)src.lines.forEach(({line,counts},i)=>{
      line.visible=!pov&&$('trail').checked&&shown[i]&&src.track===p.track;
      // Full-day trails obscure the village at close range. This window
      // affects the overlay only, never the playback or the recorded events.
      const start=view==='map'?0:counts[Math.max(0,sec-60)];
      if(line.visible)line.geometry.setDrawRange(start,counts[sec]+1-start);
    });
    const resident=states[follow];
    p.missing.hidden=true;
    renderer.localClippingEnabled=pov;
    let note='';
    if(pov){
      const eye=villageViewpoint(p.record.frames,follow,seconds,resident.angle,$('foot').checked,people[follow].root.position);
      if(eye&&!resident.indoor){
        eyes(renderer,scene,people[follow],eye,false,w/h);
        note=eye.foot?'足元':eye.pursuit?'追視':'正面';
      }else{
        renderer.clear();
        p.missing.hidden=false;
        p.missing.textContent=resident.indoor?'屋内の描画は省略しています':
          sec===end?'記録終了':'この秒の視線記録はありません';
      }
    }else{
      renderer.render(scene,camera);
      // Same foreground actor pass as the village viewer, even behind a crown.
      const background=scene.background;
      scene.background=null;renderer.autoClear=false;renderer.clearDepth();
      camera.layers.set(1);renderer.render(scene,camera);
      camera.layers.set(0);renderer.autoClear=true;scene.background=background;
    }
    p.pins.forEach((el,i)=>{
      const s=states[i];
      const cue=!s.indoor && view!=='map' && villageCue(p.record.people[i],seconds);
      el.textContent=homes[i].id+(cue?'　'+cue.icon:'');
      el.classList.toggle('found',!!cue);
      el.classList.toggle('indoor',s.indoor);
      pin(el,!pov&&shown[i],w,h,s.x,view==='map'?.5:s.indoor?3.4:1.73,s.z);
      el.title=homes[i].id+'　'+s.status;
    });
    for(const f of p.finds){
      const occupied=detour&&view!=='map'&&Math.hypot(states[f.i].x-f.pos[0],states[f.i].z-f.pos[1])<.65;
      pin(f.pin,!occupied&&!pov&&shown[f.i]&&seconds>=f.at,w,h,f.pos[0],.23,f.pos[1]);
    }
    const {latest,picked,unloaded}=villageProgress(p.events,sec,-1);
    if(detour){
      detour.reading(p,sec,follow,resident,note,latest,picked,unloaded,fmt);
      return;
    }
    const returned=p.events.filter(e=>e.kind==='return'&&e.sec<=sec).length;
    p.count.textContent='採取 '+picked+'　帰還 '+returned+'　入庫 '+unloaded;
    if(follow>=0){
      p.read.textContent=homes[follow].id+'　'+resident.status+'　村から '+
        (Math.hypot(resident.x,resident.z)/2).toFixed(1)+' LW'+(note?'　'+note:'');
    }else{
      p.read.textContent=latest?fmt(latest.sec)+'　'+homes[latest.i].id+'　'+latest.text:'玄関から出発';
    }
  }
  function render(){
    const sec=Math.floor(seconds);
    const bounds=canvas.getBoundingClientRect();
    renderer.setScissorTest(true);
    for(const p of panels)if(!p.root.hidden)drawSide(p,sec,bounds);
    renderer.setScissorTest(false);
    $('time').value=seconds;$('clock').textContent=fmt(seconds);
    $('clock').title=seconds.toFixed(2)+' 秒';
    $('prev').disabled=!events.some(e=>preview(e)<seconds-.001);
    $('next').disabled=!events.some(e=>preview(e)>seconds+.001);
    const selected=events.findIndex(e=>Math.abs(preview(e)-seconds)<.001&&e.i===follow);
    $('event').value=selected<0?'':String(selected);
    $('in').disabled=$('out').disabled=$('trail').disabled=pov;
    $('footControl').hidden=!pov;
    $('trailLabel').textContent=view==='map'?'全経路':'経路 60秒';
    press($('home'),view==='home');press($('map'),view==='map');press($('eyes'),pov);
    buttons.forEach(({track,show},i)=>{press(track,i===follow);press(show,shown[i]);});
    $('memo').textContent='経過 '+sec.toLocaleString('ja-JP')+' 秒　'+
      (pov?'記録した視線を3Dで再現':view==='map'?'◆ 採取位置　色線は住人の経路':'住人を選んで追跡　ドラッグで移動');
    detour?.update(mode,follow,sec,seconds,end);
    dirty=false;
  }
  function frame(now){
    if(playing){
      seconds=Math.min(end,seconds+Math.max(0,now-last)/1000*+$('rate').value);
      if(seconds>=end)pause();
      dirty=true;
    }
    last=now;
    if(dirty)render();
    requestAnimationFrame(frame);
  }
  document.addEventListener('visibilitychange',()=>{if(document.hidden)pause();});
  detour?.shortcuts(fmt,colors,({i,sec,side})=>{
    if(mode!=='pair')pickMode(side?'on':'off');
    watch(i);seek(sec);zoom=1.25;$('rate').value='1';
  });
  pickMode(detour?'on':'pair');render();
  $('loading').hidden=true;
  requestAnimationFrame(frame);
})().catch(error=>{
  console.error(error);
  document.getElementById('loading').textContent='表示できません。WebGL 対応の新しいブラウザで開いてください。 '+error.message;
});
