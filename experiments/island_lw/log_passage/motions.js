// Only draws a successful completion. The renderer never makes an LW choice.
// Coordinates are B's right and forward at the instant of the observation.
// Distances and seconds come from the stored candidate, not the camera.
function createPassageStage(canvas,model) {
  const T=THREE;
  const renderer=new T.WebGLRenderer({canvas,antialias:true,alpha:false});
  const stage=createVillageStage(T,renderer);
  const {people,scene,shade}=stage, actor=people[1];
  for(const p of people) p.root.visible=p.shadow.visible=p===actor;
  const {body,head,legs,arms,tail,sprout}=actor.rig;
  const camera=new T.OrthographicCamera(-1,1,1,-1,.1,32);
  const s=Math.sin(model.yaw),c=Math.cos(model.yaw);
  const x0=model.origin[0]+model.eye.right*c-model.eye.forward*s;
  const z0=model.origin[2]-model.eye.right*s-model.eye.forward*c;
  const xyz=(right,ahead,height=0)=>new T.Vector3(x0-right*c+ahead*s,height,z0+right*s+ahead*c);
  // The seat in props.js is used only to put paws on the illustrated log.
  const seatAhead=(-1.10-x0)*s+(2.40-z0)*c;
  const top=model.height+.012;
  const ease=(a,b,t)=>{const q=Math.max(0,Math.min(1,(t-a)/(b-a)));return q*q*(3-2*q);};
  const pulse=(a,b,c,d,t)=>ease(a,b,t)-ease(c,d,t);
  const interpolate=(a,b,x)=>a+(b-a)*x;
  // Ground guide. The markers are cosmetic, outside the B5 observation.
  const tracks=new T.Group();
  scene.add(tracks);
  const dot=new T.CircleGeometry(1,20),outer=new T.RingGeometry(.82,1,48);
  const inks=[0xfff3ce,0x136c64,0xffb74d].map(color=>
      new T.MeshBasicMaterial({color,side:T.DoubleSide}));
  function mark(geo,ink,r,x,z,y){
    const m=new T.Mesh(geo,inks[ink]);
    m.rotation.x=-Math.PI/2;
    m.scale.setScalar(r);m.position.copy(xyz(x,z,y));tracks.add(m);
  }
  const paths=model.options.map(o=>{
    let offset=0;
    return o.points.slice(1).map(([x,z],i)=>{
      const [ax,az]=o.points[i],dx=x-ax,dz=z-az;
      const length=Math.hypot(dx,dz);
      const seg={ax,az,dx,dz,length,start:offset,turn:Math.atan2(dx,dz)};
      offset+=length;
      return seg;
    });
  });
  function point(index,progress) {
    const path=paths[index];
    const piece=path.find(seg=>progress<seg.start+seg.length)||path[path.length-1];
    const u=Math.max(0,Math.min(1,(progress-piece.start)/piece.length));
    let turn=path[0].turn*ease(0,.24,progress);
    for(let i=1;i<path.length;i++){
      const pivot=path[i].start;
      turn+=(path[i].turn-path[i-1].turn)*ease(pivot-.19,pivot+.19,progress);
    }
    return {x:piece.ax+piece.dx*u,z:piece.az+piece.dz*u,turn};
  }
  let lastIndex=-1;
  function guide(index){
    if(lastIndex===index)return;
    lastIndex=index;
    tracks.clear();
    const length=model.options[index].distance;
    for(let d=.14;d<length-.23;d+=.165){
      const {x,z}=point(index,d);
      mark(dot,1,.047,x,z,.025);mark(dot,0,.032,x,z,.028);
    }
    mark(outer,1,.26,0,model.goal,.024);mark(outer,0,.24,0,model.goal,.027);
    mark(dot,2,.071,0,model.goal,.028);
  }
  // The short-legged villager uses a paw on the top for the step. Jumping
  // has a flight phase. Climbing plants both front paws before the body rises.
  // These keyframes are staging assumptions, not predictions of joint limits.
  function crossing(key,u,weight){
    const at=(a,b)=>ease(a,b,u);
    const hold=(a,b,c,d)=>pulse(a,b,c,d,u);
    let y=0,lean=0,spread=0,reach=0,crouch=0,tuck=0,tilt=0,tailUp=0;
    let phase='';
    if(key==='jump'){
      const f=Math.max(0,Math.min(1,(u-.22)/.55));
      const air=4*f*(1-f);
      y=(top+.31)*air;
      crouch=hold(.02,.17,.17,.24)*.11+hold(.72,.82,.82,.99)*.105;
      lean=.29*hold(0,.16,.16,.34)-.09*air+.26*hold(.68,.81,.81,1);
      spread=1.03*air;reach=-.92*hold(0,.14,.14,.31)+.71*air;
      tuck=.97*air;tilt=.07*air;tailUp=.9*air;
      phase=u<.22?'踏み切る':u<.77?'空中':'着地する';
    }else if(key==='step'){
      y=top*hold(.17,.46,.58,.87);
      lean=.18*hold(.05,.31,.31,.58)+.11*hold(.64,.84,.84,1);
      spread=.71*hold(.06,.34,.65,.98);
      tilt=.095*Math.sin(2*Math.PI*u)*weight;
      phase=u<.43?'片足を上げる':u<.64?'体重を移す':'足を下ろす';
    }else{
      y=top*hold(.25,.54,.68,.89);
      reach=1.34*hold(.04,.21,.33,.57)+.4*hold(.63,.8,.83,.97);
      crouch=.085*hold(.07,.18,.26,.43)+.075*hold(.46,.56,.64,.76)+.09*hold(.8,.9,.9,.99);
      spread=.12*hold(.04,.16,.41,.56)+.67*hold(.58,.67,.76,.96);
      lean=.56*hold(.02,.24,.33,.57)+.29*hold(.64,.74,.8,.97);
      tailUp=.7*hold(.18,.4,.52,.74);
      phase=u<.26?'両手を掛ける':u<.55?'身体を引き上げる':u<.71?'姿勢を戻す':'降りる';
    }
    // Rotate about the waist, not about the floor.
    body.position.y+=.31*(1-Math.cos(lean))-crouch;
    body.position.z=-.31*Math.sin(lean);
    body.rotation.x=lean;body.rotation.z+=tilt;
    head.rotation.x-=lean*.53;
    tail.rotation.x=tailUp;
    sprout.rotation.z+=tilt*2;
    for(let i=0;i<2;i++){
      const side=i?1:-1;
      const lead=i===0;
      const leg=legs[i],arm=arms[i];
      arm.rotation.z+=side*spread;
      arm.rotation.x-=reach;
      leg.rotation.x+=tuck*(lead?-.9:.72);
      leg.position.z=0;
      if(key==='step'||key==='climb'){
        const climb=key==='climb';
        const lift=lead?hold(.035,.22,.35,.53):hold(.46,.62,.79,.963);
        const stride=lead?hold(.06,.24,.34,.51): -hold(.27,.46,.55,.7);
        const footY=top*(lead?hold(climb?.21:.06,climb?.44:.31,.61,.84):
          hold(climb?.32:.24,climb?.57:.51,.68,.94));
        // Lift the trailing foot before its toe reaches the near face.
        leg.position.y+=Math.max(-.068,footY-y)*(1-crouch)+.068*lift;
        leg.position.z=.113*stride;
        leg.rotation.x-=.56*stride;
      }
    }
    return {y,phase};
  }
  let width=0,height=0,view='';
  function resize(w,h,angle){
    if(width===w&&height===h&&view===angle)return;
    width=w;height=h;view=angle;
    renderer.setSize(w,h,false);
    const [right,forward,up,halfW,halfH,aimY]={
      front:[8.0,4.1,4.5,3.52,1.98,.86],
      side:[9.0,.21,1.85,3.53,2.0,.94],
      above:[2.5,.05,10,3.54,2.35,.50]
    }[angle];
    const aspect=w/h,hw=Math.max(halfW,halfH*aspect);
    // Hide just the foreground house in the side view. Clipping the entire
    // foreground at the eaves would also cut through the floor on mobile.
    stage.cabins[stage.homes.findIndex(home=>home.id==='D')].visible=angle!=='side';
    Object.assign(camera,{left:-hw,right:hw,top:hw/aspect,bottom:-hw/aspect});
    const aim=model.goal*.52;
    camera.position.copy(xyz(right,aim+forward,aimY+up));
    camera.lookAt(xyz(0,aim,aimY));camera.updateProjectionMatrix();
  }
  function render(index,time,showGuide=true){
    const o=model.options[index],t=Math.min(o.seconds,Math.max(0,time));
    const around=o.span===0;
    const endFade=1-ease(o.seconds-.23,o.seconds,t);
    let progress=t,u=0,weight=0;
    if(!around){
      const extent=.77, from=seatAhead-extent, to=seatAhead+extent;
      const duration=o.seconds-o.distance+2*extent;
      u=Math.max(0,Math.min(1,(t-from)/duration));
      weight=pulse(0,.13,.89,1,u);
      // Change speed within the same total time, leaving approach and exit
      // at walking speed. Each pair is a time fraction and a forward offset.
      const offsets={
        jump:[[0,-extent],[.22,-.61],[.77,.61],[1,extent]],
        step:[[0,-extent],[.21,-.47],[.46,-.08],[.58,.065],[.87,.52],[1,extent]],
        climb:[[0,-extent],[.22,-.43],[.32,-.37],[.53,-.085],[.68,.115],[.89,.55],[1,extent]]
      }[o.key];
      if(t>from+duration)progress=t-o.seconds+o.distance;
      else if(t>=from) {
        const j=offsets.findIndex(([a],i)=>i>0&&a>=u);
        const [a,x]=offsets[j-1],[b,z]=offsets[j];
        progress=seatAhead+interpolate(x,z,(u-a)/(b-a));
      }
    }
    const pos=point(index,progress);
    const speed=(1-weight)*endFade;
    const clock=model.sec+t;
    stage.updateProps(clock);
    actor.animate(clock,speed,'walk',false);
    body.position.z=0;body.rotation.x=0;tail.rotation.x=0;
    head.rotation.x+=.23;
    for(const leg of legs)leg.position.z=0;
    const action=weight>0?crossing(o.key,u,weight):{y:0,phase:''};
    actor.root.position.copy(xyz(pos.x,pos.z,action.y));
    actor.root.rotation.y=model.yaw-pos.turn;
    actor.shadow.position.copy(xyz(pos.x+.025,pos.z,.016));
    actor.shadow.scale.setScalar(.78+.1*action.y);
    shade.opacity=.66-.39*action.y;
    guide(index);tracks.visible=showGuide;
    renderer.render(scene,camera);
    let phase=action.phase||'丸太へ向かう';
    if(around)phase=progress<paths[index][1].start?'脇へ向かう':progress<paths[index][2].start?'横を通る':'進路に戻る';
    else if(u>=1)phase='歩き出す';
    if(t>=o.seconds-.015)phase='到着';
    return {phase,x:pos.x,z:pos.z,y:action.y};
  }
  return {render,resize};
}
