// Observer-only reconstruction. The RGB-D camera is a pair of overlapping
// panels. Show their common axis at LW eye height in a single game viewport.
// LW +z points north. Three.js looks down -z, with two scene units per LW.
const villageEyeLens={
  height:2*.64,near:2*.025,far:2*48,down:17,
  // Perspective display only. Fit the central view at 16:9, retaining
  // vertical coverage on phones rather than stretching the landscape.
  vertical:68,turnSeconds:.35
};

function villageViewpoint(frames,index,cursor,bodyAngle,preferFoot){
  const sec=Math.floor(cursor),row=frames[sec];
  if(!row)return null;
  if(!row.gaze){
    // Legacy traces have displacement only. Explicitly label this estimate.
    return {yaw:180-bodyAngle*180/Math.PI,down:villageEyeLens.down,estimated:true};
  }
  const gaze=row.gaze[index];
  if(!gaze)return null;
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
  return function draw(renderer,scene,person,pose,night){
    const {x,z}=person.root.position;
    const yaw=T.MathUtils.degToRad(pose.yaw);
    camera.position.set(x,lens.height,z);
    camera.lookAt(x+Math.sin(yaw),lens.height-Math.tan(T.MathUtils.degToRad(pose.down)),z-Math.cos(yaw));
    camera.aspect=innerWidth/innerHeight;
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
