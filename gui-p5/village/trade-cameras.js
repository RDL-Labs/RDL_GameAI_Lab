// A local replay of sampled LW poses. No aiming at a known partner position:
// both cameras and the faces use the heading and neck angle in the record.
function createTradeCameras(T,canvas,layout){
  const renderer=new T.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});
  const {scene,people,landscape,updateProps,ember}=createVillageStage(T,renderer,null,null,layout);
  const pair=new T.OrthographicCamera(-1,1,1,-1,6.8,24);
  const eye=new T.PerspectiveCamera(68,1,.05,96);
  const sky=new T.Color(0x99dafa),haze=new T.Fog(0xffefce,25,96);
  const rad=Math.PI/180,tilt=26*rad;
  const subjects=people.slice(0,2);
  let width=0,height=0,ratio=0;

  function place(actor,state,time){
    const {root,rig:{head,arms},shadow}=actor;
    root.visible=shadow.visible=!!state;
    if(!state)return;
    const [x,z]=villagePoint(state.pos);
    const {action,phase=0,neck=0,down=0}=state;
    root.position.set(x,0,z);
    root.rotation.y=Math.PI-state.yaw*rad;
    shadow.position.set(x+.06,.016,z+.02);
    actor.animate(time,action==='walk'?1:0,action,false);
    head.rotation.set(down*rad,-neck*rad,head.rotation.z,'YXZ');

    // Gestures describe an action already in the trace. A raised paw
    // does not assert that anything was delivered or even accepted.
    const lift=Math.sin(Math.PI*phase);
    if(action==='call'||action==='answer'){
      const hand=arms[1];
      hand.rotation.z+=lift*(1.68+.2*Math.sin(phase*Math.PI*4));
      hand.rotation.x-=.4*lift;
    }else if(action==='offer'||action==='counter'||action==='accept'){
      for(const hand of arms)hand.rotation.x-=lift*1.18;
    }
  }

  function draw(frame,mode='pair'){
    const dpr=Math.min(window.devicePixelRatio||1,1.5);
    if(!canvas.clientWidth||!canvas.clientHeight)return;
    if(width!==canvas.clientWidth||height!==canvas.clientHeight||ratio!==dpr){
      width=canvas.clientWidth;height=canvas.clientHeight;ratio=dpr;
      renderer.setDrawingBufferSize(width,height,ratio);
      eye.aspect=width/height;
      eye.updateProjectionMatrix();
      // Keep the whole meeting area in view, even on a narrow phone.
      pair.top=Math.max(1.83,3.04/eye.aspect);
      pair.bottom=-pair.top;
      pair.right=pair.top*eye.aspect;
      pair.left=-pair.right;
      pair.updateProjectionMatrix();
    }
    const {t,center}=frame;
    people.forEach((actor,i)=>place(actor,frame.people[i],t));
    updateProps(t);
    ember.intensity=2.9*(1+.12*Math.sin(9*t)+.1*Math.cos(14*t));
    if(mode==='pair'){
      // One camera pose per starting layout. The foreground clip removes
      // distant scenery on the camera side of the hearth, e.g. the tower.
      const [x,z]=villagePoint(center);
      const orbit=Math.atan2(x,z)+.12;
      const distance=10*Math.cos(tilt);
      pair.position.set(x+distance*Math.sin(orbit),.88+10*Math.sin(tilt),z+distance*Math.cos(orbit));
      pair.lookAt(x,.88,z);
      landscape(t,false,subjects,tilt,orbit);
      renderer.render(scene,pair);
      return subjects.map(({root})=>{
        const mark=root.position.clone();
        mark.y=2.12;
        mark.project(pair);
        return [(mark.x+1)*50,(1-mark.y)*50];
      });
    }else{
      landscape(t,false,null,tilt);
      const i=mode==='A'?0:1;
      const {root,shadow}=people[i],{x,z}=root.position;
      const {yaw,neck=0,down=0}=frame.people[i];
      eye.position.set(x,1.28,z);
      eye.rotation.set(-down*rad,-(yaw+neck)*rad,0,'YXZ');
      const {background,fog}=scene;
      scene.background=sky;scene.fog=haze;
      root.visible=shadow.visible=false;
      try{renderer.render(scene,eye);}
      finally{
        root.visible=shadow.visible=true;
        scene.background=background;scene.fog=fog;
      }
    }
  }
  return {draw};
}
