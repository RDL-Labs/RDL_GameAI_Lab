// Observer-only reconstruction. The RGB-D camera is a pair of overlapping
// panels. Show their common axis at LW eye height in a single game viewport.
// LW +z points north. Three.js looks down -z, with two scene units per LW.
const villageEyeLens={
  height:2*.64,near:2*.025,far:2*48,down:17,
  // Perspective display only. Fit the central view at 16:9, retaining
  // vertical coverage on phones rather than stretching the landscape.
  vertical:68,turnSeconds:.35
};

// Reconstruct a fixation from this observer's measurement at tick start.
// Use the rendered pose, including contact stops, for the distance walked.
// A new exposure can replace or lose the target on the next tick.
function villageFixation({east,north,down},origin,position){
  const range=Math.hypot(east,north);
  if(!(range>0) || !Number.isFinite(down))return null;
  const [x,z]=villagePoint(origin);
  const dx=east-(position.x-x)/2,dz=north+(position.z-z)/2;
  const distance=Math.hypot(dx,dz);
  const drop=range*Math.tan(down*Math.PI/180);
  // Directly under the eye, azimuth is undefined. Keep the measured
  // heading inside the camera's near plane instead of spinning in place.
  const yaw=distance*2<villageEyeLens.near?Math.atan2(east,north):Math.atan2(dx,dz);
  return {yaw:yaw*180/Math.PI,down:Math.atan2(drop,distance)*180/Math.PI};
}

// The replay body's +Z follows the actual displacement. Its facing can
// differ from the two sensor panels' axis, especially after a turn or stop.
// Rotate the head (eyes included) in that local frame. Never steer the root.
function villageFollowHead(gaze,origin,person){
  const target=gaze?.pursuit;
  if(!target)return;
  const {root,rig:{head,body}}=person;
  const aim=villageFixation(target,origin,root.position);
  if(!aim)return;
  const rad=Math.PI/180;
  let heading=aim.yaw*rad;
  if(Number.isFinite(target.neck)){
    // Keep the measured neck turn at tick start, then compensate only
    // for the bearing change caused by movement since that exposure.
    heading+=(gaze.yaw+target.neck)*rad-Math.atan2(target.east,target.north);
  }
  const relative=Math.PI-heading-root.rotation.y;
  const turn=Math.atan2(Math.sin(relative),Math.cos(relative));
  const limit=(value,bound)=>Math.max(-bound,Math.min(bound,value));
  // The forward field extends to either side. Keep the chin clear of
  // the torso, including the crouch in the pickup animation.
  const pitch=limit(aim.down*rad-body.rotation.x,Math.PI/4);
  head.rotation.set(pitch,limit(turn,Math.PI/2),head.rotation.z,'YXZ');
}

function villageViewpoint(frames,index,cursor,bodyAngle,preferFoot,followPosition){
  const sec=Math.floor(cursor),row=frames[sec];
  if(!row)return null;
  if(!row.gaze){
    // Legacy traces have displacement only. Explicitly label this estimate.
    return {yaw:180-bodyAngle*180/Math.PI,down:villageEyeLens.down,estimated:true};
  }
  const gaze=row.gaze[index];
  if(!gaze)return null;
  if(followPosition && gaze.pursuit && !(preferFoot&&gaze.foot)){
    const aim=villageFixation(gaze.pursuit,row.positions[index],followPosition);
    if(aim)return {...aim,pursuit:true,hasFoot:!!gaze.foot,width:gaze.width};
  }
  const pick=g=>preferFoot&&g?.foot?g.foot:g;
  const now=pick(gaze),next=pick(frames[sec+1]?.gaze?.[index])??now;
  // Recorded axes at integer seconds. Blend only near the end of a tick,
  // across the shorter arc. A missing observation never invents a turn.
  const phase=Math.max(0,1-(sec+1-cursor)/villageEyeLens.turnSeconds);
  const blend=phase*phase*(3-2*phase);
  const delta=(next.yaw-now.yaw)%360;
  const turn=delta>180?delta-360:delta< -180?delta+360:delta;
  return {yaw:now.yaw+turn*blend,down:now.down+(next.down-now.down)*blend,
    foot:now===gaze.foot,hasFoot:!!gaze.foot,width:now.width};
}

function villageFirstPerson(T,cabins){
  // The decorative houses include a solid wall behind each door. Clip
  // just the opening in the eye pass. Three discards the negative side.
  for(const cabin of cabins){
    const house=cabin.parent;
    house.updateWorldMatrix(true,false);
    cabin.material.clippingPlanes=villageDoorPlanes(T,house.userData.halfDoor)
      .map(plane=>plane.negate().applyMatrix4(house.matrixWorld));
    cabin.material.clipIntersection=true;
  }
  const lens=villageEyeLens;
  const camera=new T.PerspectiveCamera(lens.vertical,1,lens.near,lens.far);
  camera.layers.enable(1); // other residents share the scenery depth buffer
  const sky=new T.Color(0x99dafa),dark=new T.Color(0x243854);
  const haze=new T.Fog(0xffefce,lens.far*.26,lens.far);
  return function draw(renderer,scene,person,pose,night,aspect=innerWidth/innerHeight){
    const {x,z}=person.root.position;
    const yaw=T.MathUtils.degToRad(pose.yaw);
    camera.position.set(x,lens.height,z);
    camera.lookAt(x+Math.sin(yaw),lens.height-Math.tan(T.MathUtils.degToRad(pose.down)),z-Math.cos(yaw));
    camera.aspect=aspect;
    camera.updateProjectionMatrix();
    const {background,fog}=scene;
    scene.background=night?dark:sky;
    haze.color.copy(scene.background);
    scene.fog=haze;
    const body=person.root.visible,shadow=person.shadow.visible;
    person.root.visible=person.shadow.visible=false;
    try{
      renderer.render(scene,camera);
    }finally{
      person.root.visible=body;
      person.shadow.visible=shadow;
      scene.background=background;
      scene.fog=fog;
    }
  };
}
