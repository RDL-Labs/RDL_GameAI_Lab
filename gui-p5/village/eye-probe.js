// Local visual measurements. Never a source of actions or labels for LW.
const villageEyeProbe=(()=>{
  // Provisional dimensions in the illustrated village, not anatomical metres.
  // One pixel centre per sample, same camera for all four renders.
  const optics={
    widths:[32,64,128,512], aspect:2, horizontalDegrees:100, downDegrees:10,
    near:.05, far:100, // avoid clipping the village or losing close-up depth precision
    // The gaps are sampled in the central 72° to leave a margin at the frame edges.
    angles:Array.from({length:13},(_,i)=>(i-6)*6),
    // Test a 5-unit straight walk with half-width .34 (approximately torso radius).
    // Ignore grass near the ground and branches above the head for this comparison.
    reach:5, radius:.34, lower:.32, upper:1.6,
    // A second test starts at half of the illustrated height. It can also miss logs.
    torso:.8,
    step:.05, // interval of the separate visitor collision check, including the end
    // An orange colour probe, not a fire detector. RGB8 in sRGB, inclusive.
    orange:{red:240, green:[90,200], blue:65}
  };
  const radians=deg=>deg*Math.PI/180;
  const down=radians(optics.downDegrees), cs=Math.cos(down), sn=Math.sin(down);
  const halfWidth=Math.tan(radians(optics.horizontalDegrees)/2);
  const verticalDegrees=2*Math.atan(halfWidth/optics.aspect)*180/Math.PI;
  const lanes=optics.angles.map(d=>[Math.sin(radians(d)),Math.cos(radians(d))]);

  // Rays are expressed relative to the horizontal body direction: +x right, +z ahead.
  // The camera is at the eye midpoint, slightly forward of the body's centre.
  function project(u,v,axial,eye){
    const horizontal=(2*u-1)*halfWidth, up=(1-2*v)*halfWidth/optics.aspect;
    return [eye.right+axial*horizontal,eye.y+axial*(up*cs-sn),eye.forward+axial*(cs+up*sn)];
  }

  // Use visible pixels only. No object IDs, pose of another resident, class masks,
  // collision geometry or reference depth are available to this calculation.
  function measure({width,height,axial,rgba},eye){
    const first=lanes.map(()=>optics.reach),tall=first.slice();
    let orange=0;
    const tint=optics.orange;
    for(let i=0;i<axial.length;i++){
      const p=i*4;
      if(rgba[p]>=tint.red && rgba[p+1]>=tint.green[0] && rgba[p+1]<=tint.green[1] && rgba[p+2]<=tint.blue)orange++;
      if(!(axial[i]>0))continue;
      const [x,y,z]=project((i%width+.5)/width,(Math.floor(i/width)+.5)/height,axial[i],eye);
      if(y<optics.lower||y>optics.upper||z>optics.reach+optics.radius)continue;
      for(let j=0;j<lanes.length;j++){
        const [s,c]=lanes[j], along=x*s+z*c, across=x*c-z*s;
        if(along<=0||Math.abs(across)>optics.radius)continue;
        const contact=along-Math.sqrt(Math.max(0,optics.radius**2-across**2));
        first[j]=Math.min(first[j],Math.max(0,contact));
        if(y>=optics.torso)tall[j]=Math.min(tall[j],Math.max(0,contact));
      }
    }
    return {first,tall,orange,orangePct:100*orange/axial.length};
  }

  // Independent diagnostic only: would a straight visitor path hit the viewer's
  // circular barriers? No sliding, no LW physics. Exclude starts already inside.
  function visitorCheck(blocked,pose){
    const {x,z,angle}=pose;
    if(blocked(x,z))return null;
    return optics.angles.map(deg=>{
      const yaw=angle-radians(deg);
      for(let step=1;step<=Math.ceil(optics.reach/optics.step);step++){
        const d=Math.min(optics.reach,step*optics.step);
        if(blocked(x+d*Math.sin(yaw),z+d*Math.cos(yaw)))return true;
      }
      return false;
    });
  }
  function score(samples,level,band='first'){
    const counts=()=>({hit:0,clear:0,miss:0,extra:0});
    const dense=counts(),visitor=counts();
    let error=0,paired=0,cappedError=0;
    function compare(count,detected,expected){
      if(expected)count[detected?'hit':'miss']++;
      else count[detected?'extra':'clear']++;
    }
    for(const sample of samples){
      const ref=sample.images.at(-1)[band];
      sample.images[level][band].forEach((d,i)=>{
        const detected=d<optics.reach,expected=ref[i]<optics.reach;
        compare(dense,detected,expected);
        cappedError+=Math.abs(d-ref[i]);
        if(detected&&expected){error+=Math.abs(d-ref[i]);paired++;}
        if(sample.visitor)compare(visitor,detected,sample.visitor[i]);
      });
    }
    return {dense,visitor,paired,cappedMae:cappedError/(lanes.length*samples.length),mae:paired?error/paired:null};
  }
  return {optics,verticalDegrees,project,measure,visitorCheck,score};
})();
