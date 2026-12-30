// Local, frozen replay. The actual village meshes and lights are shared with
// the overhead viewer. No labels, transparency aid, or second drawing pass.
function villageEyeCamera(T,onFlower){
  const probe=villageEyeProbe, lens=probe.optics;
  const renderer=new T.WebGLRenderer({antialias:false});
  if(!renderer.capabilities.isWebGL2&&!renderer.extensions.has('WEBGL_depth_texture'))
    throw Error('このブラウザは深度テクスチャを取得できません。');
  const {scene,people,kit,homes,shade,landscape,updateProps,ember}=createVillageStage(T,renderer,onFlower);
  const visitor=visitorState(T,kit,homes,shade,landscape.trees);
  const tracks={doors:villageTrack(villageRecording),return:villageTrack(villageReturnRecording)};
  const camera=new T.PerspectiveCamera(probe.verticalDegrees,lens.aspect,lens.near,lens.far);
  const downward=Math.tan(T.MathUtils.degToRad(lens.downDegrees));

  // Read the actual depth attachment of the RGB pass. Pack into 24 bits in a
  // separate pass on a 2D quad; transparent sprites with depthWrite=false stay
  // out of the measurements. Targets have no multisampling or colour blending.
  const filters={minFilter:T.NearestFilter,magFilter:T.NearestFilter};
  const targets=lens.widths.map(width=>{
    const height=width/lens.aspect;
    const color=new T.WebGLRenderTarget(width,height,{...filters,colorSpace:T.SRGBColorSpace});
    color.depthTexture=new T.DepthTexture(width,height,T.UnsignedIntType);
    const depth=new T.WebGLRenderTarget(width,height,{...filters,depthBuffer:false});
    return {width,height,color,depth};
  });
  const screen=new T.Scene(),flat=new T.OrthographicCamera(-1,1,1,-1,0,1);
  const encode=new T.ShaderMaterial({
    uniforms:{source:{value:null}},depthTest:false,depthWrite:false,
    vertexShader:'varying vec2 sampleUV; void main(){sampleUV=uv; gl_Position=vec4(position.xy,0.,1.);}',
    fragmentShader:`
      varying vec2 sampleUV;
      uniform highp sampler2D source;
      void main() {
        float raw = texture2D(source,sampleUV).x;
        float value = min(floor(raw * 16777216.0),16777215.0);
        gl_FragColor=vec4(floor(value/65536.0),mod(floor(value/256.0),256.0),mod(value,256.0),255.0)/255.0;
      }`
  });
  screen.add(new T.Mesh(new T.PlaneGeometry(2,2),encode));

  function capture({width,height,color,depth},eye){
    const pixels=width*height;
    renderer.setRenderTarget(color);
    renderer.render(scene,camera);
    renderer.setRenderTarget(depth);
    encode.uniforms.source.value=color.depthTexture;
    renderer.render(screen,flat);
    const rgbBottom=new Uint8Array(pixels*4),raw=new Uint8Array(pixels*4);
    renderer.readRenderTargetPixels(color,0,0,width,height,rgbBottom);
    renderer.readRenderTargetPixels(depth,0,0,width,height,raw);
    renderer.setRenderTarget(null);
    const rgba=new Uint8ClampedArray(pixels*4),axial=new Float32Array(pixels);
    let clippedNear=0;
    for(let y=0;y<height;y++){
      const row=(height-y-1)*width;
      rgba.set(rgbBottom.subarray(row*4,(row+width)*4),y*width*4);
      for(let x=0;x<width;x++){
        const p=4*(row+x),word=raw[p]*65536+raw[p+1]*256+raw[p+2];
        if(word===0xffffff)continue; // sky is unobserved, not a wall at the far plane
        // An exactly saturated near sample cannot supply a reliable distance.
        // Keep it unknown, including on real geometry at the clipping plane.
        if(word===0){clippedNear++;continue;}
        const z=word/0x1000000;
        axial[y*width+x]=lens.near*lens.far/(lens.far-z*(lens.far-lens.near));
      }
    }
    const image={width,height,rgba,axial,clippedNear};
    return {...image,...probe.measure(image,eye)};
  }
  function sample({trial,sec,actor},backstep=0){
    const track=tracks[trial],index='ABCD'.indexOf(actor),recorded=track[sec][index];
    const prev=track[sec-1][index];
    // Local viewpoint probe only. Keep the scene and gait phase at sec,
    // including gaze and eye offsets. Do not fetch an earlier or later scene.
    if(!Number.isFinite(backstep)||backstep<0)throw Error('invalid backstep');
    const s=Math.sin(prev.angle),c=Math.cos(prev.angle);
    const pose=backstep===0?recorded:{...recorded,x:recorded.x-backstep*s,z:recorded.z-backstep*c};
    if(!prev.speed||!pose.speed||Math.abs(prev.angle-pose.angle)>1e-5)
      throw Error('直進中の場面を指定してください '+actor+' '+sec);
    people.forEach((p,i)=>{
      const state=i===index?pose:track[sec][i];
      p.root.visible=p.shadow.visible=i!==index;
      p.root.position.set(state.x,0,state.z);
      p.root.rotation.y=state.angle;
      p.shadow.position.set(state.x+.06,.016,state.z+.02);
      p.animate(sec,state.speed,state.action,false);
    });
    // The clock and all animations are frozen for every resolution.
    landscape(sec,false,null,0);
    updateProps(sec);
    ember.intensity=2.9*(1+.12*Math.sin(9*sec)+.1*Math.cos(14*sec));
    const origin=people[index].eyePoint();
    camera.position.copy(origin);
    camera.lookAt(origin.x+s,origin.y-downward,origin.z+c);
    const dx=origin.x-pose.x,dz=origin.z-pose.z;
    const eye={y:origin.y,right:-dx*c+dz*s,forward:dx*s+dz*c};
    const images=targets.map(target=>capture(target,eye));
    return {actor,sec,trial,eye,origin:origin.toArray(),yaw:prev.angle,images,
      visitor:probe.visitorCheck(visitor.blocked,pose)};
  }
  return sample;
}
