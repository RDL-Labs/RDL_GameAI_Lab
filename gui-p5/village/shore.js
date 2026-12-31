// A little rocky cove. The stranded shells, tide pools and gulls are scenery
// only. The harvestable site and its stock belong to the LW world.
function buildShore(T, kit, x, z) {
  const {scene, group, mesh, beam, rand} = kit;
  const root = group(scene,x,0,z);
  // Local +X faces out to sea, which is north (-Z) on the map.
  root.rotation.y=Math.PI/2;
  const rocks = group(root), flats = group(root), glints = group(root);
  const tau = Math.PI*2;
  const pick = a => a[Math.floor(rand()*a.length)];
  const stone = new T.IcosahedronGeometry(1,0);
  const oval = new T.SphereGeometry(1,8,5);
  function shape(parent, geo, color, x,y,z, w,h=w,d=w) {
    const m=mesh(parent,geo,color,x,y,z);
    m.scale.set(w,h,d);
    return m;
  }
  function surface(parent, color, vertices, indices) {
    const geo=new T.BufferGeometry();
    geo.setAttribute('position',new T.Float32BufferAttribute(vertices,3));
    geo.setIndex(indices);
    return mesh(parent,geo,color);
  }
  function strip(parent, color, lower, upper) {
    const vertices=[], indices=[];
    for(let j=0; j<lower.length; j++) {
      vertices.push(...lower[j],...upper[j]);
      const k=2*j;
      if(j) indices.push(k-2,k-1,k, k-1,k+1,k);
    }
    surface(parent,color,vertices,indices);
  }

  // Each stone has a smoothly bevelled crown above thin bands of sediment.
  const sandstone=[0x98644c,0xc68761,0xe8b27d,0xd69b73,0xf0bf8e];
  const slate=[0x52536a,0x73758b,0xa0a2af,0x7f8696,0x979ba7];
  function ledge(x,z,w,d,h,palette,tilt) {
    const base=group(rocks,x,0,z);
    base.rotation.y=tilt;
    const ring=Array.from({length:10},(_,j)=>{
      const a=tau*j/10, r=.91+rand()*.15;
      return [r*Math.cos(a),r*Math.sin(a),.065*Math.cos(a+.8)];
    });
    ring.push(ring[0]);
    const layers=[[-.08,.93],[.19,1],[.54,.97],[.61,.946],[.89,.89],[1,.67]];
    let last;
    for(let i=0;i<layers.length;i++) {
      const [height,r]=layers[i];
      const row=ring.map(([u,v,slope])=>[u*w*r+.08*height*w,h*(height+slope*r),v*d*r]);
      if(last) strip(base,palette[i-1],last,row);
      last=row;
    }
    strip(base,palette[4],last,last.map(()=>[.08*w,h*1.025,0]));
    kit.onObstacle?.('rock',base);
  }
  ledge(1.96,-2.84,1.1,.87,1.21,sandstone,.3);
  ledge(.8,-2.92,.73,.63,.77,slate,-.22);
  ledge(2.6,-2.05,.78,.36,.51,slate,.2);
  ledge(1.3,-2.28,.71,.39,.48,sandstone,-.42);
  ledge(3.6,-3.72,.82,.65,.64,slate,.5);
  ledge(2.35,2.5,.96,.64,.74,slate,-.2);
  ledge(1.48,2.89,.66,.41,.42,sandstone,.32);
  ledge(2.38,3.32,.53,.37,.36,slate,.13);
  ledge(-3.8,3.12,.61,.51,.52,sandstone,.34);
  ledge(-3.3,3.39,.38,.32,.29,slate,.01);
  const pebbleTints=[0xbd805e,0xf1bc7b,0x877c79,0x91919e,0xe4a685,0xffdfb0];
  function scatter(x,z,r,n) {
    for(let i=0;i<n;i++) {
      const a=rand()*tau, s=.045+rand()**2*.22, dist=r*Math.sqrt(rand());
      shape(rocks,stone,pick(pebbleTints),x+Math.cos(a)*dist,s*.32,z+Math.sin(a)*dist,
        s*1.12,s*.72,s*.98).rotation.y=a;
    }
  }
  for(const p of [[.28,-2.93,.98,13],[2.36,-1.91,.66,11],[1.63,2.63,.98,18],
    [-3.71,3.2,1.1,21],[-2.7,-2.76,.77,12],[-1.4,1.94,.72,11]]) scatter(...p);

  function pool(x,z,w,d,angle) {
    const basin=group(flats,x,0,z);
    basin.rotation.y=angle;
    const rim=[];
    for(let i=0;i<32;i++) {
      const a=i*tau/32, r=1+.095*Math.sin(3*a)+.046*Math.cos(7*a)+.035*rand();
      rim.push([Math.cos(a)*w*r,Math.sin(a)*d*r]);
    }
    rim.push(rim[0]);
    // Wet sand, a broken ivory waterline, a turquoise shelf and a deeper bowl.
    for(const [level,r,color] of [[.01,1.14,0xd6a164],[.019,1.045,0xfff3ca],
      [.026,1,0x8ce2ce],[.033,.84,0x56cabb],[.04,.65,0x36afa9]]) {
      const vertices=[0,level,0], indices=[];
      rim.forEach(([u,v],i)=>{
        vertices.push(r*u,level,r*v);
        if(i) indices.push(0,i+1,i);
      });
      surface(basin,color,vertices,indices);
    }
    for(let i=0;i<18;i++) {
      const [u,v]=pick(rim), s=.035+rand()**2*.145;
      shape(rocks,stone,pick(pebbleTints),x+u*Math.cos(angle)+v*Math.sin(angle),s*.4+.018,
        z+v*Math.cos(angle)-u*Math.sin(angle),s*1.3,s*.79,s);
    }
    for(let i=0;i<7;i++) {
      const u=(rand()-.5)*w, v=(rand()-.5)*d;
      shape(glints,stone,i%2 ? 0xdfffe9 : 0x92f4eb,x+u,.055,z+v,.04+rand()*.15,.008,.026);
    }
  }
  pool(1.25,-.96,.88,.69,-.46);
  pool(.61,2.05,.85,.53,.34);

  // Curving ribbons for eelgrass. The shorter, stiffer tufts grow up the dune.
  function tuft(x,z,s,marine) {
    const palette=marine ? [0x12857b,0x318e66,0x58b684,0x239786] :
      [0x6d9e3b,0xa3b943,0x87ad40,0xc9ce68];
    const clump=group(rocks,x,marine ? .034 : 0,z);
    for(let j=0;j<9;j++) {
      const a=j*2.4, h=s*(.54+rand()*.55), reach=(.17+rand()*.49)*s;
      const leaf=group(clump);
      leaf.rotation.y=a;
      const edge=side=>Array.from({length:6},(_,i)=>{
        const u=i/5, width=s*(marine ? .122 : .062)*Math.sin(.35+2.79*u);
        const wave=marine ? Math.sin(7*u+j)*.092 : 0;
        return [side*width+wave*s,h*(u-.31*u*u*u),reach*(.15+u*u)+side*width*.34];
      });
      strip(leaf,pick(palette),edge(-1),edge(1));
    }
  }
  for(const [u,v,s] of [[-4.3,3.42,.9],[-3.84,2.72,.61],[-3.04,3.65,.78],
    [-2.34,-3.34,1.21],[-2.96,-3.29,.66],[-1.77,-3.14,.75],[-.09,-3.52,.76],
    [-4.66,-1.43,.82],[-4.15,-1.63,.64],[-1.39,3.76,.53]]) tuft(u,v,s,false);
  for(const p of [[1.9,-1.86,.72],[.49,-1.38,.45],[1.39,1.98,.62],
    [.05,2.4,.39],[3.07,2.32,.78],[3.21,-2.87,.59]]) tuft(...p,true);

  const branch=group(rocks,-2.55,0,-2.1);
  branch.rotation.y=-.45;
  for(const [a,b,r] of [[[-1.2,.14,0],[-.24,.145,.04],.125],[[-.24,.145,.04],[1,.094,-.14],.104],
    [[-.38,.145,.04],[-.21,.19,.32],.082],[[-.21,.19,.32],[.13,.23,.53],.055],
    [[.46,.1,-.05],[.76,.34,-.19],.068],[[.76,.34,-.19],[.86,.43,-.34],.042]]) {
    beam(branch,0xbc8562,a,b,r);
    beam(branch,0xe7b885,[a[0],a[1]+r*.94,a[2]],[b[0],b[1]+r*.94,b[2]],r*.18,5);
  }
  beam(branch,0xf8ce91,[-1.21,.14,0],[-1.2,.14,0],.096);

  function shell(x,z,s,angle,fan) {
    const p=group(rocks,x,.032,z);
    p.rotation.y=angle;
    p.scale.setScalar(s);
    if(fan) {
      for(let i=-4;i<=4;i++) {
        const a=i*.255;
        const rib=shape(p,oval,i%2 ? 0xffc997 : 0xffead0,
          .163*Math.sin(a),.025-.001*i*i,-.163*Math.cos(a),.057,.044,.173);
        rib.rotation.y=-a;
      }
      shape(p,stone,0xfa997c,0,.035,0,.101,.044,.065);
    } else {
      for(let i=0;i<5;i++) {
        const r=.15-i*.024;
        shape(p,oval,i%2 ? 0xf4c28a : 0xffefd3,.073*i-.1,.039,0,r*.83,r*.88,r);
      }
      const curl=u=>[-.1+Math.cos(10*u)*.118*u,.17-.074*u*u,Math.sin(10*u)*.124*u];
      for(let i=0;i<18;i++)beam(p,0xbf7355,curl(i/18),curl((i+1)/18),.011,4);
    }
  }
  [[-.97,.93,1.65,.79],[.94,.37,1.35,.4],[-.48,-1.25,1.27,-.69],[-1.31,1.07,.91,-.18],
   [.52,.92,1.1,-.5],[1.68,.7,1.12,.65],[-.63,2.71,.96,-.22],[-1.12,-1.43,.92,.12],
   [-2,1.85,.87,.8]].forEach((p,i)=>shell(...p,i%2===0));
  function starfish(x,z,s) {
    const star=group(rocks,x,.07,z);
    star.scale.setScalar(s);
    shape(star,oval,0xe45739,0,.015,0,.139,.072,.139);
    for(let i=0;i<5;i++) {
      const ray=group(star);
      ray.rotation.y=i*tau/5+.46;
      shape(ray,oval,0xf17242,0,0,.194,.072,.055,.165).rotation.x=.12;
      for(let j=0;j<3;j++)shape(ray,stone,0xffcd81,0,.061-.012*j,.102+j*.07,.019);
    }
  }
  starfish(.8,1.64,.89);
  starfish(-2.53,2.66,1.11);
  starfish(1.51,-.57,.72);
  starfish(.2,-1.88,.8);

  // Bake all stationary details once. Only the two birds and caustic strokes
  // need independent transforms. Group-level culling keeps the cove local.
  for(const layer of [rocks,flats,glints]) {
    const baked=bakeVillage(T,layer,layer===rocks);
    layer.clear().add(baked); // discard empty construction groups
  }
  function gull(x,y,z,facing,onStone) {
    const bird=group(root,x,y,z);
    bird.rotation.y=facing;
    const body=group(bird,0,onStone ? .313 : 0,0);
    shape(body,oval,0xfff9e9,0,0,0,.225,.195,.34);
    for(const k of [-1,1]) {
      shape(body,oval,0x96a8b6,k*.152,.046,-.071,.101,.134,.292).rotation.x=-.17;
      shape(body,oval,0x364457,k*.16,-.003,-.296,.071,.047,.168);
      if(onStone) {
        beam(body,0xd88a2d,[k*.088,-.165,0],[k*.088,-.296,.012],.026,6);
        shape(body,oval,0xffae3b,k*.088,-.29,.062,.063,.031,.103);
      }
    }
    const head=group(bird,0,body.position.y+.176,.211);
    shape(head,oval,0xfffcf5,0,0,0,.203,.194,.192);
    shape(head,oval,0xffb528,0,-.034,.205,.098,.052,.117);
    for(const k of [-1,1]) {
      shape(head,oval,0x25232e,k*.116,.026,.154,.028,.039,.023);
      shape(head,oval,0xffffff,k*.116,.04,.172,.009);
    }
    bakeVillage(T,body);
    bakeVillage(T,head);
    return {bird,head};
  }
  const sentry=gull(1.94,1.212,-2.84,-.69,true);
  const swimmer=gull(4.3,.104,.3,-.85,false);
  root.userData.keep=true;
  return function updateShore(t,night) {
    glints.position.x=.044*Math.sin(2.1*t);
    glints.visible=!night;
    sentry.head.rotation.y=.67*Math.sin(t*.94)*Math.cos(.51*t);
    sentry.head.rotation.x=.14+.56*Math.max(0,Math.sin(t*1.68))**8;
    swimmer.bird.position.set(4.3+.23*Math.cos(.63*t),.11+.036*Math.sin(2*t),.3+.54*Math.sin(.57*t));
    swimmer.bird.rotation.y=-.84+.45*Math.cos(t*.57);
    swimmer.bird.rotation.z=.09*Math.cos(t*1.57);
    swimmer.head.rotation.y=.34*Math.sin(1.22*t);
  };
}
