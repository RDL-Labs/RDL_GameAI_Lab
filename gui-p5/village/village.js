function startVillage(villageOuting,live) {
  'use strict';
  const $=id=>document.getElementById(id);
  const T=window.THREE;
  const canvas=$('world');
  const clamp=(x,lo,hi)=>Math.min(hi,Math.max(lo,x));
  const labels={show_fish:'魚を見せる',cheer:'喜ぶ',pottery:'土いじり',basket:'籠を運ぶ',
    walk:'歩く',rest:'休む',scan:'見回す',pickup:'拾う',eat:'食べる',give:'渡す',deposit:'荷下ろし',
    retrieve:'取り出す',process_food:'加工する',climb:'乗り越える',run:'走る',inactive:'行動記録なし'};
  const records={outing:villageOuting.frames,doors:villageRecording,return:villageReturnRecording};
  const titles={outing:'食料探索',doors:'玄関から',return:'村の入口から'};
  if(villageOuting.geometry_sha){
    titles.outing='障害物あり';
    // The older trials use different door directions. Keep them in their
    // original viewer, separate from this standalone obstacle replay.
    $('trial').replaceChildren(new Option('食料探索・3D障害物あり','outing'));
    $('trial').disabled=true;
    document.title='海辺の四軒村 ｜ LW・3D障害物あり';
  }
  let outcomes=villageOutcomes(villageOuting.people);
  let activities=villageActivities(villageOuting);
  const listDiscoveries=()=>villageOuting.people.flatMap(({approaches=[]},i)=>
    approaches.map(row=>({...row,i}))).sort((a,b)=>a.sec-b.sec);
  let discoveries=listDiscoveries();
  const highlights=live?[]:villageHighlights(villageOuting,activities);
  let playingTrial=null;
  let track=villageTrack(villageRecording);
  let end=track.length-1;
  const fmt=sec=>(sec>=3600?Math.floor(sec/3600)+':':'')+
    [Math.floor(sec/60)%60,Math.floor(sec%60)].map(v=>String(v).padStart(2,'0')).join(':');
  let renderer;
  try {
    renderer=new T.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});
  } catch(err){
    $('startup').textContent='3D表示にはWebGLが必要です。ブラウザのグラフィック アクセラレータを有効にしてください。';
    return;
  }
  const {scene,homes,sky,sun,fill,ember,kit,landscape,cabins,updateProps,shade,people}=
    createVillageStage(T,renderer,null,null,villageOuting.layout);
  const lamps=makeHomeLights(T,kit,homes);
  const outdoors=[];
  const occupied=homes.map(()=>false),awake=homes.map(()=>false);
  const camera=new T.OrthographicCamera(-10,10,6,-6,.1,160);
  const renderEyes=villageFirstPerson(T,cabins);
  const hasPursuit=live||villageOuting.frames.some(f=>f.gaze?.some(g=>g?.pursuit));
  let firstPerson=false,preferFoot=false,pursuitView=true;
  // Fit the full plot once. Panning should not move the zoom level.
  const sites=kit.customLayout ? Object.values(kit.sites) : [];
  const extentX=Math.max(0,...sites.map(([x])=>Math.abs(x)));
  const extentZ=Math.max(0,...sites.map(([,z])=>Math.abs(z)));
  people.forEach(p=>{
    const name=document.createElement('span');
    name.className='marker';name.style.background=p.home.accent;
    $('markers').append(name);
    p.name=name;
    const cue=$('cue').content.firstElementChild.cloneNode(true);
    $('markers').append(cue);
    p.cue=cue;
  });
  const visitor=visitorState(T,kit,homes,shade,landscape.trees);
  visitor.actor.root.traverse(n=>n.layers.set(1));
  let trackVisitor=false;
  const travelParty=[visitor.actor];
  // Refresh sunlight only after the camera crosses a local shadow tile.
  let lightX=0,lightZ=0;

  let replay=false,paused=false,elapsed=0,cursor=0,rate=1;
  let follow=-1,panel='',night=false;
  let reelIndex=-1,shot=null,cover=false;
  const longDay=!!villageOuting.cognition;
  const nightStart=villageOuting.nightStart??Infinity;
  if(longDay)titles.outing='四軒村の一日';
  let focusedEncounter=null;
  let centerX=0,centerZ=0,zoom=1,tilt=.619;
  const v=new T.Vector3();
  function resize(){
    renderer.setPixelRatio(Math.min(1.65,window.devicePixelRatio,2200/innerWidth));
    renderer.setSize(innerWidth,innerHeight,false);
  }
  function frameCamera(){
    if(visitor.active&&trackVisitor){
      centerX=visitor.position.x;
      centerZ=visitor.position.z;
    } else if(shot?.view==='door'){
      centerX=homes[shot.i].x;centerZ=homes[shot.i].z;
    } else if(follow>=0){
      const p=people[follow].root.position;
      centerX=p.x;centerZ=p.z;
    }
    if(Math.abs(centerX-lightX)>5||Math.abs(centerZ-lightZ)>5){
      lightX=centerX;lightZ=centerZ;
      sun.position.set(lightX-9,14,lightZ-5);
      sun.target.position.set(lightX,0,lightZ);
      renderer.shadowMap.needsUpdate=true;
    }
    const aspect=innerWidth/innerHeight;
    let w=Math.min(25,Math.max(11.8,Math.min(20.6,aspect*17),aspect*11.7))/zoom;
    if(kit.customLayout && follow<0 && !visitor.active){
      w=Math.max(w,2*Math.max(extentX+2.7,aspect*(extentZ*Math.sin(tilt)+4))/zoom);
    }
    if(shot?.view==='reach')w=Math.max(3.4,aspect*(shot.discovery?4:3.55));
    if(shot?.view==='door')w=Math.max(8,aspect*7);
    if(shot?.i===-1)w=2*Math.max(extentX+3.1,aspect*(extentZ*Math.sin(tilt)+4.4));
    camera.right=w/2;camera.left=-w/2;
    camera.top=w/(2*aspect);camera.bottom=-camera.top;
    const height=shot?.view==='door'?1.25:shot?.discovery?1:.74;
    const orbit=shot?.view==='reach'?track[Math.floor(shot.cover)][shot.i].angle+shot.orbit:0;
    camera.position.set(centerX+50*Math.cos(tilt)*Math.sin(orbit),
      height+50*Math.sin(tilt),centerZ+50*Math.cos(tilt)*Math.cos(orbit));
    camera.lookAt(centerX,height,centerZ);
    camera.updateProjectionMatrix();camera.updateMatrixWorld();
    return orbit;
  }
  function pixel(x,y,z) {
    v.set(x,y,z).project(camera);
    return [(1+v.x)*innerWidth*.5,(1-v.y)*innerHeight*.5];
  }
  function pin(node,x,y,z){
    const [u,w]=pixel(x,y,z);
    node.style.left=u+'px';node.style.top=w+'px';
  }
  // Staged poses for the illustration. They never feed back into LW.
  function tableau(t) {
    const turn=Math.sin(t*.39-.72);
    return [
      {x:-1.96,z:.68,angle:.48,action:'show_fish',speed:0},
      {x:1.61,z:.64,angle:-.52,action:'cheer',speed:0},
      {x:-3.68,z:.41,angle:.16,action:'pottery',speed:0},
      {x:5.03+.2*turn,z:.12+1.6*turn,angle:.23+Math.PI*(.5-.5*Math.tanh(Math.cos(t*.39-.72)*8)),
        action:'basket',speed:Math.abs(Math.cos(t*.39-.72))*.67}
    ];
  }
  function poseActors() {
    const step=Math.floor(cursor);
    const poses=replay ? track[step] : tableau(elapsed);
    const outing=playingTrial==='outing';
    const inVillage=outing && !!villageOuting.layout;
    outdoors.length=0;
    occupied.fill(false);awake.fill(false);
    people.forEach((p,i)=>{
      const state=replay ? villagePose(poses[i],cursor-step) : poses[i];
      const activity=outing?villageActivity(activities,i,cursor):null;
      p.asleep=activity?.state==='sleeping';
      const {x,z}=state;
      p.root.position.set(x,0,z);
      const indoor=inVillage?homes.findIndex(home=>villageInterior(x,z,home)):-1;
      p.root.visible=p.shadow.visible=indoor<0;
      if(indoor>=0){
        occupied[indoor]=true;
        if(!p.asleep)awake[indoor]=true;
        p.action=p.asleep?'就寝中':indoor===i?'在宅中':homes[indoor].id+'宅に滞在中';
        return; // No pose, hand props, shadow or marker inside the house.
      }
      outdoors.push(p);
      p.root.rotation.y=state.angle;
      p.root.scale.setScalar(replay?1:1.29);
      p.shadow.position.set(x+.06,.016,z+.02);
      p.action=state.action==null?'記録終了':labels[state.action]||state.action;
      if(live && !live.done && state.action==null)p.action='次の記録を待っています';
      if(villageOuting.geometry_sha && replay && state.action==='walk' && state.speed===0)
        p.action='歩く（停止中）';
      if(p.asleep)p.action='睡眠中';
      if(state.action==='pickup'&&activity?.gesture?.item)p.action=activity.gesture.item+'を採取';
      p.animate(replay?cursor:elapsed,state.speed,state.action,follow===i,activity?.gesture);
      if(outing){
        const frame=villageOuting.frames[step];
        if(frame?.gaze?.[i]?.pursuit)villageFollowHead(frame.gaze[i],frame.positions[i],p);
      }
    });
    // Fade the illustration when the roof would cover a resident.
    cabins.forEach((hut,i)=>{
      const home=homes[i];
      lamps[i].visible=inVillage&&longDay?awake[i]:null;
      const fade=!firstPerson && shot?.view!=='door' && !occupied[i] && (replay?outdoors:visitor.active?travelParty:[]).some(({root:{position:p}})=>
        Math.abs(p.x-home.x)<2.22 && p.z-home.z<1.45 && p.z-home.z> -3.6);
      if(hut.material.transparent!==fade){
        hut.material.transparent=fade;hut.material.opacity=fade?.11:1;
        hut.parent.traverse(n=>{if(n.userData.keep)n.visible=!fade;});
        hut.material.depthWrite=!fade;hut.material.needsUpdate=true;
      }
    });
  }
  function overlays() {
    $('speech').hidden=replay||follow>=0;
    if(!$('speech').hidden)pin($('speech'),-1.37,2.29+Math.sin(elapsed*2.7)*.048,.67);
    people.forEach((p,i)=>{
      const pos=p.root.position;
      const cue=playingTrial==='outing' && p.root.visible && (!shot||shot.i===i) &&
        (!firstPerson || (follow===i && $('eyeRest').hidden)) &&
        villageCue(villageOuting.people[i],cursor);
      p.cue.hidden=!cue;
      if(cue){
        p.cue.classList.toggle('tracking',follow===i);
        if(p.cue.dataset.icon!==cue.icon){
          p.cue.dataset.icon=cue.icon;
          p.cue.querySelector('use').setAttribute('href','#cue-'+cue.icon);
        }
        const scale=1-.38*(1-cue.phase)+.17*Math.sin(Math.PI*cue.phase);
        const lift=cue.icon==='！'?0:5*cue.phase;
        p.cue.style.transform='translate(-50%,calc(-100% - '+lift+'px)) scale('+scale+')';
        p.cue.style.opacity=cue.opacity;
        if(firstPerson){
          p.cue.style.left='50%';p.cue.style.top='42%';
        }else pin(p.cue,pos.x,1.85+.4*Math.tan(tilt),pos.z);
      }
      p.name.hidden=!replay || firstPerson || !p.root.visible || !!shot || !!cue;
      if(!p.name.hidden){
        p.name.textContent=p.home.id;
        pin(p.name,pos.x,1.85+.4*Math.tan(tilt),pos.z);
      }
      if(panel==='people')$('action'+i).textContent=p.action;
    });
    if(focusedEncounter && Math.floor(cursor)!==focusedEncounter.sec)watch(-1);
    if(follow>=0){
      const action=people[follow].action;
      const choice=people[follow].root.visible && playingTrial==='outing' && track[Math.floor(cursor)][follow].active;
      $('watch').firstElementChild.textContent='住人 '+homes[follow].id+'　'+(choice?'選択・':'')+action;
    }
    if(playingTrial==='outing')showProgress();
    if(panel==='map')drawMap();
    if(visitor.active){
      const [area,hint,meters]=visitor.location();
      $('location').firstElementChild.textContent=area;
      $('location').lastElementChild.textContent='焚き火まで '+meters+' m　'+hint;
    }
    if(replay)syncClock();
  }
  function syncClock(){
    $('hour').textContent=fmt(cursor);
    $('seek').value=cursor;
  }
  // Rebuild from completed events when seeking backwards or changing residents.
  let progressKey='';
  function showProgress(){
    const sec=Math.floor(cursor), key=follow+'/'+sec;
    if(key===progressKey)return;
    progressKey=key;
    const {picked,unloaded,latest,prev,next}=villageProgress(outcomes,sec,follow);
    const scope=follow<0?'村全体':homes[follow].id;
    $('journal').firstElementChild.textContent=scope+'　採取 '+picked+'個　荷下ろし '+unloaded+'個';
    $('journal').lastElementChild.textContent=latest?
      fmt(latest.sec)+'　'+homes[latest.i].id+'　'+latest.text:
      (follow<0?'住人を選んで追跡':live?'まだ採取していません':'まだ出発していません');
    $('earlier').hidden=$('later').hidden=follow<0;
    $('earlier').disabled=!prev;
    $('later').disabled=!next;
  }
  function stepResult(key){
    const event=villageProgress(outcomes,Math.floor(cursor),follow)[key];
    if(event){cursor=event.sec;setPaused(true);syncClock();}
  }
  $('earlier').onclick=()=>stepResult('prev');
  $('later').onclick=()=>stepResult('next');
  $('journal').onclick=()=>{
    $('trial').value='outing';notebook('outcomes');setPanel('book');
  };
  function showEyes(){
    const person=people[follow];
    const frames=records[playingTrial];
    const pose=villageViewpoint(frames,follow,cursor,person.root.rotation.y,preferFoot,
      pursuitView?person.root.position:null);
    const indoor=!person.root.visible;
    const visible=pose&&!indoor&&!person.asleep;
    $('eyeRest').hidden=!!visible;
    $('footView').hidden=!frames[0]?.gaze;
    $('pursuitView').hidden=!hasPursuit||!frames[0]?.gaze;
    $('eyesInfo').firstElementChild.textContent=person.action;
    $('eyesInfo').lastElementChild.textContent=!visible?'視界なし':pose.estimated?'向き推定':
      pose.foot?'足元を注視':pose.pursuit?'対象を追視':pose.hasFoot?'正面と足元':'正面';
    if(visible)renderEyes(renderer,scene,person,pose,night);
    else{
      $('eyeRest').firstElementChild.textContent='住人 '+homes[follow].id+'　'+person.action;
      $('eyeRest').lastElementChild.textContent=indoor?'屋内は表示を省略しています':
        cursor===end?(live&&!live.done?'次の記録を待っています':'記録終了'):'この時刻の視覚記録はありません';
    }
  }
  function render(){
    if(playingTrial==='outing' && longDay){
      const dark=cursor>=nightStart;
      if(night!==dark)lighting(dark);
    }
    poseActors();
    const orbit=frameCamera();
    landscape(elapsed,night,firstPerson?null:replay?outdoors:visitor.active?travelParty:null,tilt,orbit);updateProps(elapsed);
    ember.intensity=(night?8:2.9)*(1+.12*Math.sin(9*elapsed)+.1*Math.cos(14*elapsed));
    if(firstPerson){
      showEyes();
      overlays();
      return;
    }
    renderer.render(scene,camera);
    // Only LW controls the path. In the recording, render figures over
    // decorative trees and props so observers never lose a tracked resident.
    if((replay&&outdoors.length)||visitor.active){
      const bg=scene.background;
      scene.background=null;
      renderer.autoClear=false;
      renderer.clearDepth();
      camera.layers.set(1);
      renderer.render(scene,camera);
      camera.layers.set(0);
      renderer.autoClear=true;
      scene.background=bg;
    }
    overlays();
  }
  let last=0,dirty=true;
  function loop(now){
    const delta=last?Math.min(.5,(now-last)/1000):0;
    last=now;
    if(!paused){
      elapsed+=delta;
      if(replay) {
        cursor=Math.min(end,cursor+(shot?shot.speed:rate)*delta);
        if(shot&&cursor>=shot.end){
          if(reelIndex+1<highlights.length)openScene(reelIndex+1,true);
          else {cursor=shot.end;setPaused(true);}
        }else if(cursor===end && (!live||live.done))setPaused(true);
      }
    }
    if(!paused||dirty){
      visitor.update(elapsed,paused?0:delta);
      render();dirty=false;
    }
    $('startup').hidden=true;
    requestAnimationFrame(loop);
  }


  function sceneCaption(){
    if(!shot)return;
    const label=paused?(cursor>=shot.end?'もう一度':'再生'):'一時停止';
    $('playScene').firstElementChild.textContent=(reelIndex+1)+' / '+highlights.length+
      '　'+shot.speed+'×　'+(paused?'▶ ':'Ⅱ ')+label;
    $('playScene').lastElementChild.textContent=shot.title;
  }
  function openScene(i,play=false){
    setEyes(false);
    reelIndex=(i+highlights.length)%highlights.length;
    shot=highlights[reelIndex];
    document.body.classList.add('scenes');
    $('reel').hidden=false;
    setPanel('');
    watch(shot.i);
    centerX=centerZ=0;
    tilt=shot.view==='reach'?(shot.discovery?.51:.39):shot.view==='door'?.55:.65;
    cover=!play;
    cursor=cover?shot.cover:shot.start;
    last=0;
    setPaused(!play);
  }
  function closeScene(){
    if(!shot)return;
    shot=null;reelIndex=-1;cover=false;
    $('reel').hidden=true;
    document.body.classList.remove('scenes');
    reset();setPaused(true);
  }
  function togglePlayback(){
    if(shot&&paused){
      if(cursor>=shot.end){openScene(0,true);return;}
      if(cover){cursor=shot.start;cover=false;}
    }
    setPaused(!paused);
  }
  $('highlights').onclick=()=>openScene(0,true);
  $('backScene').onclick=()=>openScene(reelIndex-1,true);
  $('nextScene').onclick=()=>openScene(reelIndex+1,true);
  $('closeScene').onclick=closeScene;
  $('playScene').onclick=togglePlayback;

  function setPaused(value) {
    if(!value && replay && cursor===end) cursor=0;
    paused=value;
    $('pause').classList.toggle('paused',paused);
    const title=paused?'再生':'一時停止';
    $('pause').title=title+'（スペース）';
    $('pause').setAttribute('aria-label',title);
    sceneCaption();
    dirty=true;
  }
  function setPanel(tab) {
    panel=tab;
    $('panel').hidden=!tab;
    $('panel').scrollTop=0;
    for(const btn of document.querySelectorAll('[data-tab]')){
      const open=tab===btn.dataset.tab;
      btn.setAttribute('aria-pressed',String(open));
      $(btn.dataset.tab).hidden=!open;
    }
    dirty=true;
  }
  function watch(i) {
    if(i>=0&&visitor.active)leaveField();
    follow=i;
    if(i<0)setEyes(false);
    for(const [index,button] of eyeButtons.entries())
      button.setAttribute('aria-pressed',String(i===index));
    focusedEncounter=null;
    $('watch').hidden=i<0;
    if(i>=0){zoom=innerWidth<700?1.65:2.28;setPanel('');}
    dirty=true;
  }
  const eyeButtons=homes.map((home,i)=>{
    const button=document.createElement('button');
    button.textContent=home.id;
    button.setAttribute('aria-label','住人'+home.id+'の目線');
    button.style.setProperty('--resident',home.accent);
    button.onclick=()=>watch(i);
    $('eyesPeople').append(button);
    return button;
  });
  function setEyes(value){
    if(value&&(!replay||shot))return;
    if(value&&follow<0)watch(0);
    firstPerson=value;
    renderer.localClippingEnabled=value;
    document.body.classList.toggle('inEyes',value);
    $('eyes').setAttribute('aria-pressed',String(value));
    $('eyes').querySelector('span').textContent=value?'俯瞰':'主観';
    $('eyes').title=value?'上から追う（V）':'住人の主観に切り替える（V）';
    $('eyesBar').hidden=!value;
    $('eyeRest').hidden=true;
    canvas.setAttribute('aria-label',value?'住人の目線。数字キー1〜4で切替、Vで俯瞰。':
      'ドラッグで移動、ホイールで拡大。住人や家を選択できます。');
    dirty=true;
  }
  $('eyes').onclick=()=>setEyes(!firstPerson);
  $('pursuitView').onclick=()=>{
    pursuitView=!pursuitView;
    $('pursuitView').setAttribute('aria-pressed',String(pursuitView));
    dirty=true;
  };
  $('footView').onclick=()=>{
    preferFoot=!preferFoot;
    $('footView').setAttribute('aria-pressed',String(preferFoot));
    dirty=true;
  };
  function reset() {
    if(visitor.active)leaveField();
    watch(-1);setPanel('');
    zoom=1;centerX=0;centerZ=0;tilt=.619;
  }
  function lighting(value) {
    night=value;
    $('clock').classList.toggle('night',night);
    if(!replay)$('hour').textContent=visitor.active?(night?'夜':'夕方'):(night?'20:00':'16:30');
    sky.color.set(night?0x8f9dff:0xfff5df);sky.intensity=night?.77:1.86;
    sun.color.set(night?0xa7c9ff:0xffebbf);sun.intensity=night?.52:2.3;
    fill.intensity=night?.19:.58;
    dirty=true;
  }
  function switchMode(value){
    closeScene();
    if(visitor.active)leaveField();
    replay=value;
    $('eyes').hidden=!replay;
    playingTrial=replay?$('trial').value:null;
    const outing=playingTrial==='outing';
    $('harvest').hidden=!outing;
    $('highlights').hidden=!outing||!highlights.length;
    progressKey='';
    track=live?live.track:villageTrack(records[$('trial').value],outing?villageOuting.finalPositions:null);
    end=track.length-1;
    $('seek').max=end;
    $('timeline').querySelector('time').textContent=fmt(end);
    for(const p of people)p.root.traverse(n=>n.layers.set(replay?1:0));
    document.body.classList.toggle('replay',replay);
    if(!live){
      $('feedStatus').textContent=replay?'風景に戻る':'LWの記録を見る';
      $('day').textContent=replay?titles[playingTrial]:'夏　8日目';
    }
    $('timeline').hidden=!replay;
    $('clock').title=replay?'記録の先頭に戻る':'風景の時間帯を切り替える';
    $('clock').querySelector('svg').style.display=replay?'none':'';
    lighting(false);
    cursor=0;
    if(replay)syncClock();
    reset();setPaused(false);
  }
  $('mode').onclick=()=>{
    if(!live){switchMode(!replay);return;}
    if(live.done){
      const event=discoveries.find(d=>d.sec>cursor)??discoveries[0];
      if(!event)return;
      watch(event.i);
      cursor=event.sec;
    }else cursor=Math.max(0,end-1);
    last=0;setPaused(false);
  };
  function leaveField(){
    visitor.activate(false);
    $('day').textContent='夏　8日目';
    lighting(night);
    document.body.classList.remove('walking');
    $('outside').querySelector('span').textContent='散策';
    $('outside').title='旅人として村の外を歩く';
    $('location').hidden=$('steps').hidden=true;
    trackVisitor=false;
  }
  function visit(i){
    if(live)return;
    if(replay)switchMode(false);
    watch(-1);setPanel('');
    visitor.arrive(i);
    $('day').textContent='島 435日目';
    lighting(night);
    document.body.classList.add('walking');
    $('outside').querySelector('span').textContent='村へ';
    $('outside').title='村の風景に戻る';
    $('location').hidden=$('steps').hidden=false;
    $('places').querySelectorAll('button').forEach((b,k)=>b.setAttribute('aria-pressed',String(k===visitor.stop)));
    trackVisitor=true;tilt=.7;
    zoom=innerWidth<700?1.27:1.42;
    // A tap immediately after a jump must project from the new camera.
    frameCamera();
    setPaused(false);
    canvas.focus();
  }
  $('outside').onclick=()=>visitor.active?reset():visit(0);
  $('previous').onclick=()=>visit(visitor.stop-1);
  $('next').onclick=()=>visit(visitor.stop+1);
  $('regions').onclick=()=>setPanel(panel==='map'?'':'map');
  villageStops.forEach((p,i)=>{
    const btn=document.createElement('button');
    btn.textContent=p.name;
    btn.onclick=()=>visit(i);
    $('places').append(btn);
  });
  $('clock').onclick=()=>{if(replay){closeScene();cursor=0;dirty=true;}else lighting(!night);};
  $('pause').onclick=togglePlayback;
  $('reset').onclick=$('center').onclick=reset;
  $('watch').querySelector('button').onclick=reset;
  $('close').onclick=()=>setPanel('');
  $('seek').oninput=()=>{cursor=Number($('seek').value);setPaused(true);};
  $('speed').onclick=()=>{
    rate=rate===4?.5:rate*2;
    $('speed').textContent=rate+'×';
  };
  for(const button of document.querySelectorAll('[data-tab]')){
    button.onclick=()=>{
      if(live && button.dataset.tab==='book' && panel!=='book')notebook('outcomes');
      setPanel(button.dataset.tab===panel?'':button.dataset.tab);
    };
  }
  homes.forEach((h,i)=>{
    const btn=document.createElement('button');
    btn.innerHTML='<b style="background:'+h.accent+'">'+h.id+'</b>'+h.fur+'<small id="action'+i+'"></small>';
    btn.onclick=()=>watch(i);
    $('cards').append(btn);
  });
  function notebook(tab) {
    const frames=records[$('trial').value];
    const outing=frames===villageOuting.frames;
    $('period').textContent='島の435日目・最初の'+frames.length+'秒間';
    $('outcomes').hidden=!outing;
    $('discover').hidden=!outing||!discoveries.length;
    for(const id of ['meet','work','outcomes','discover'])$(id).setAttribute('aria-pressed',String(tab===id));
    $('events').replaceChildren();
    $('definition').textContent=tab==='outcomes'?
      live?'受信済みの採取・荷下ろしです。時刻を押すとその場面へ移ります。':
        '出発・採取・帰還・荷下ろしの実績です。荷下ろしには、持ち帰った品を採った時刻を添えています。':
      tab==='discover'?
      '住人が食料を見つけて近づき始めた場面です。絵は本人の見立てです。時刻を押すと再生します。':
      tab==='meet'?
      '村内で12.5m以内に近づき、互いが視界に入った場面。会話や人物の特定は未確認です。':
      villageOuting.geometry_sha?
      '食料に関わる行動の選択と、歩行を選んでも位置が変わらなかった区間です。時刻を押すとその場面へ移ります。':
      '拾う・食べる・荷下ろし・渡すを選んだ時刻です。実際に完了したかは選択だけでは分かりません。';
    function entry(sec,i,description,j,note,preview=false){
      const btn=document.createElement('button');
      const time=document.createElement('time');
      time.textContent=fmt(sec);
      const label=document.createElement('span');
      label.textContent=description;
      if(note){
        const detail=document.createElement('small');
        detail.textContent=note;label.append(detail);
      }
      btn.append(time,label);
      btn.onclick=()=>{
        const wasFirstPerson=firstPerson;
        switchMode(true);
        cursor=preview && tab!=='discover'?sec-1:sec;syncClock();setPaused(true);setPanel('');
        watch(i);
        if(wasFirstPerson&&j==null)setEyes(true);
        if(preview){
          rate=.5;$('speed').textContent='0.5×';
          zoom=innerWidth<700?2.45:4;
          tilt=.47;setPaused(false);
        }
        if(j!=null){
          watch(-1);
          focusedEncounter={sec};
          $('watch').hidden=false;
          $('watch').firstElementChild.textContent=homes[i].id+' と '+homes[j].id+'　相互視認';
          centerX=(track[sec][i].x+track[sec][j].x)*.5;
          centerZ=(track[sec][i].z+track[sec][j].z)*.5;
          tilt=.92;
        }
      };
      $('events').append(btn);
    }
    if(tab==='outcomes'){
      for(const {sec,i,text,sources,kind} of outcomes)
        entry(sec,i,homes[i].id+'　'+text,null,sources&&'採取 '+sources.map(p=>fmt(p.t)).join('・'),
          kind==='pickup'||kind==='deposit');
    } else if(tab==='discover'){
      for(const {sec,i,appearance} of discoveries)
        entry(sec,i,homes[i].id+'　'+(approachFoods.get(appearance)||'食料')+'に接近',null,null,true);
    } else if(tab==='meet') {
      for(const {sec,i,j} of villageEncounters(frames))
        entry(sec,i,homes[i].id+' と '+homes[j].id+' が互いに視認',j);
    } else {
      function still(sec,i){
        const frame=frames[sec];
        if(frame?.actions[i]!=='walk')return false;
        const [x,z]=frame.positions[i];
        const points=frame.motion?.paths[i] || [(frames[sec+1]?.positions || villageOuting.finalPositions)[i]];
        return points.every(([u,v])=>x===u&&z===v);
      }
      frames.forEach(({actions},sec)=>actions.forEach((action,i)=>{
        if(['pickup','eat','deposit','give','retrieve','process_food'].includes(action) && frames[sec-1]?.actions[i]!==action)
          entry(sec,i,'住人 '+homes[i].id+'　'+labels[action]);
        if(villageOuting.geometry_sha && still(sec,i) && !still(sec-1,i)){
          let end=sec+1;
          while(still(end,i))end++;
          entry(sec,i,'住人 '+homes[i].id+'　歩行を選択',null,'移動なし '+(end-sec)+'秒');
        }
      }));
    }
  }
  for(const id of ['meet','work','outcomes','discover'])$(id).onclick=()=>notebook(id);
  $('trial').onchange=()=>notebook($('trial').value==='outing'?'outcomes':'meet');
  $('begin').onclick=()=>switchMode(true);
  $('trial').onchange();
  // The map shows the recorded path up to the playback cursor only.
  const map=$('chart'), brush=map.getContext('2d');
  const pins=[];
  const terrainMap=document.createElement('canvas');
  terrainMap.width=terrainMap.height=64;
  const ink=terrainMap.getContext('2d');
  villageDistrict.cells.forEach((row,j)=>[...row].forEach((c,i)=>{
    ink.fillStyle=({'3':'#689959','5':'#b6ca78','6':'#63bacc'})[c];
    ink.fillRect(i,j,1,1);
  }));
  function drawMap(){
    const positions=people.map(p=>p.root.position);
    $('mapHint').textContent=visitor.active?'白い点が旅人です。地図の地点名を選ぶと移動します。':
      '丸印で住人を追跡。下の地名を選ぶと旅人になって散策できます。';
    const points=replay?track.slice(0,Math.floor(cursor)+1).flat().concat(positions):positions;
    if(kit.customLayout)for(const [x,z] of Object.values(kit.sites))points.push({x,z});
    const left=visitor.active?-76:Math.min(-11,...points.map(p=>p.x-4));
    const right=visitor.active?36:Math.max(11,...points.map(p=>p.x+4));
    const unit=visitor.active?4.4:Math.min(560/(right-left),420/Math.max(18,Math.max(...points.map(p=>Math.abs(p.z)))*2+5));
    const u=x=>280+(x-(left+right)/2)*unit,w=z=>210+(z+(visitor.active?10:0))*unit;
    brush.drawImage(terrainMap,u(-128),w(-128),256*unit,256*unit);
    function dot(x,y,r,c) {
      brush.fillStyle=c;brush.beginPath();brush.arc(x,y,r,0,2*Math.PI);brush.fill();
    }
    dot(u(0),w(0),unit*3.35,'#e1bc80');
    dot(u(0),w(0),10,'#e47633');
    for(const h of homes){
      dot(u(h.x),w(h.z),unit*1.57,'#f6d991');
      dot(u(h.x),w(h.z),unit*1.12,'#'+h.color.toString(16));
    }
    for(const [x,z,kind,stock] of fieldSites){
      if(stock>0)dot(u(x),w(z),5,siteColors[kind]);
    }
    if(visitor.active){
      brush.lineCap='round';brush.lineWidth=4;brush.strokeStyle='#efda94';
      for(const line of fieldPaths){
        brush.beginPath();for(const [x,z] of line)brush.lineTo(u(x),w(z));
        brush.stroke();
      }
      pins.length=0;
      brush.font='bold 18px "Yu Gothic UI",sans-serif';brush.textAlign='center';
      villageStops.forEach(({x,z,name},i)=>{
        const a=u(x),b=w(z),y=b+([1,2,4].includes(i)?28:-28);
        pins[i]=[a,y];
        dot(a,b,9,'#8d5028');
        brush.lineWidth=5;brush.strokeStyle='#fff0cd';brush.strokeText(name,a,y+5);
        brush.fillStyle='#553821';brush.fillText(name,a,y+5);
      });
      dot(u(visitor.position.x),w(visitor.position.z),12,'#764228');
      dot(u(visitor.position.x),w(visitor.position.z),9,'#fff');
      return;
    }
    pins.length=0;
    if(replay)homes.forEach((home,i)=>{
      brush.strokeStyle=home.accent;brush.lineWidth=3;brush.beginPath();
      for(let k=0;k<=Math.floor(cursor);k++){
        const pose=track[k][i];
        brush.lineTo(u(pose.x),w(pose.z));
        if(pose.segments)for(const part of pose.segments){
          if(part.start>0 && k+part.start<=cursor)brush.lineTo(u(part.x),w(part.z));
        }
      }
      brush.stroke();
    });
    brush.font='bold 23px sans-serif';brush.textAlign='center';
    positions.forEach((p,i)=>{
      const x=u(p.x),z=w(p.z);pins[i]=[x,z];
      dot(x,z,20,'#fff4d7');dot(x,z,17,homes[i].accent);
      brush.fillStyle='white';brush.fillText(homes[i].id,x,z+8);
    });
    brush.fillStyle='#524632';brush.fillText('↑ 北',509,39);
  }
  map.onclick=e=>{
    const scale=Math.min(map.clientWidth/560,map.clientHeight/420);
    const x=(e.offsetX-map.clientWidth/2)/scale+280,y=(e.offsetY-map.clientHeight/2)/scale+210;
    const dist=pins.map(([u,v])=>Math.hypot(x-u,y-v));
    const j=dist.indexOf(Math.min(...dist));
    if(visitor.active){if(dist[j]<52)visit(j);}
    else if(j>=0&&dist[j]<35)watch(j);
  };
  function pick(x,y){
    if(panel){setPanel('');return;}
    if(firstPerson)return;
    frameCamera();
    const unit=innerWidth/(2*camera.right);
    if(visitor.active){
      const [cx,cy]=pixel(0,0,0);
      visitor.moveTo((x-cx)/unit,(y-cy)/(unit*Math.sin(tilt)));
      trackVisitor=true;setPaused(false);
      return;
    }
    let best=Infinity, who=-1;
    people.forEach(({root},i)=>{
      const [u,w]=pixel(root.position.x,.87,root.position.z);
      const d=Math.hypot(x-u,(y-w)*.76);
      if(d<Math.max(22,unit*.88)&&d<best){best=d;who=i;}
    });
    if(who<0)homes.forEach((h,i)=>{
      const [u,w]=pixel(h.x,1.3,h.z);
      if(Math.hypot(x-u,y-w)<1.8*unit)who=i;
    });
    if(who>=0)watch(who);
  }
  const touches=new Map();
  let moved=false;
  const gap=()=>{
    const [a,b]=touches.values();return Math.hypot(a.x-b.x,a.y-b.y);
  };
  const magnify=factor=>{if(!firstPerson)zoom=clamp(zoom*factor,.61,4);dirty=true;};
  canvas.onpointerdown=e=>{
    if(shot||firstPerson)return;
    canvas.setPointerCapture(e.pointerId);
    touches.set(e.pointerId,{x:e.clientX,y:e.clientY});
    moved=touches.size>1;
  };
  canvas.onpointermove=e=>{
    if(firstPerson)return;
    const prev=touches.get(e.pointerId);
    if(!prev)return;
    const dx=e.clientX-prev.x, dy=e.clientY-prev.y;
    if(!moved && Math.hypot(dx,dy)<4)return;
    moved=true;
    const distance=touches.size===2?gap():0;
    touches.set(e.pointerId,{x:e.clientX,y:e.clientY});
    if(distance>0){magnify(gap()/distance);return;}
    if(e.shiftKey)tilt=clamp(tilt+dy*.006,.42,1.36);
    else {
      watch(-1);
      trackVisitor=false;
      const unit=2*camera.right/innerWidth;
      centerX=clamp(centerX-dx*unit,villageBounds.west,villageBounds.east);
      centerZ=clamp(centerZ-dy*unit/Math.sin(tilt),villageBounds.north,villageBounds.south);
    }
    dirty=true;
  };
  canvas.onpointerup=e=>{
    if(shot)return;
    touches.delete(e.pointerId);
    if(!moved)pick(e.clientX,e.clientY);
  };
  canvas.onpointercancel=e=>touches.delete(e.pointerId);
  canvas.onwheel=e=>{e.preventDefault();if(!shot)magnify(Math.exp(-e.deltaY*.0013));};
  addEventListener('blur',()=>visitor.clear());
  addEventListener('keyup',e=>visitor.release(e.code));
  addEventListener('keydown',e=>{
    if(shot){
      if(e.key==='Escape')closeScene();
      if(e.key==='ArrowLeft')openScene(reelIndex-1,true);
      if(e.key==='ArrowRight')openScene(reelIndex+1,true);
      if(e.code==='Space'){e.preventDefault();togglePlayback();}
      return;
    }
    if(e.key==='Escape'){if(panel)setPanel('');else reset();}
    if(e.target.tagName==='SELECT')return;
    if(e.code==='KeyV'&&!e.repeat&&!e.ctrlKey&&!e.metaKey&&!e.altKey){
      setEyes(!firstPerson);return;
    }
    if(/^[1-4]$/.test(e.key)){watch(Number(e.key)-1);return;}
    if(e.target.tagName==='INPUT')return;
    if(!panel && !e.ctrlKey && !e.altKey && !e.metaKey && visitor.press(e.code)){
      trackVisitor=true;e.preventDefault();setPaused(false);return;
    }
    if(e.code==='Space'&&e.target.tagName!=='BUTTON'){e.preventDefault();togglePlayback();}
    if(e.code==='KeyR')reset();
    if(e.key==='+'||e.key==='=')magnify(1.2);
    if(e.key==='-')magnify(1/1.2);
  });
  addEventListener('resize',()=>{resize();dirty=true;});
  document.addEventListener('visibilitychange',()=>last=0);
  resize();
  if(live){
    document.body.classList.add('live');
    document.title='四軒村 ｜ LWライブ観察';
    $('trial').value='outing';
    $('outcomes').textContent='採取と入庫';
    switchMode(true);
    function refresh(events){
      end=track.length-1;
      $('seek').max=end;
      $('timeline').querySelector('time').textContent=fmt(end);
      if(events){
        activities=villageActivities(villageOuting);
        outcomes=villageOutcomes(villageOuting.people);
        discoveries=listDiscoveries();
        progressKey='';
        if(panel==='book'){
          $('discover').hidden=!discoveries.length;
          const tab=$('filters').querySelector('[aria-pressed="true"]')?.id;
          if(tab==='discover'||tab==='outcomes')notebook(tab);
        }
      }
      $('day').textContent=live.done?'計算完了':'受信中';
      $('feedStatus').textContent=live.done?'次の発見':'最新へ';
      $('mode').title=live.done?'次の発見を追跡':'最後に受信した1秒へ移動';
      $('mode').disabled=live.done&&!discoveries.length;
      dirty=true;
    }
    refresh(false);
    requestAnimationFrame(loop);
    return refresh;
  }
  const startReel=location.hash==='#highlights'||(document.body.dataset.start==='highlights'&&!location.hash);
  if(location.hash==='#outing' || document.body.dataset.start==='outing'||startReel){
    $('trial').value='outing';notebook('outcomes');
    switchMode(true);
    if(!kit.customLayout)watch(1);
    setPaused(true);
    if(startReel&&highlights.length)openScene(0);
    else if(document.body.dataset.pov){
      watch('ABCD'.indexOf(document.body.dataset.pov));setEyes(true);
      cursor=document.body.dataset.at===undefined?discoveries.find(entry=>entry.i===follow)?.sec??0:
        Number(document.body.dataset.at);
    }
  }
  requestAnimationFrame(loop);
}
if(typeof watchLiveVillage==='function')watchLiveVillage(startVillage);
else startVillage(villageOuting);
