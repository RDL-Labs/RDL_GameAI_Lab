// The foraging view illustrates a resource site. Counts and harvests come from LW.
function buildForage(T, kit, kind, x, z, seed) {
  const root = kit.group(kit.scene, x, 0, z);
  // A private stream keeps a new patch from changing the rest of the artwork.
  const {rand} = villageKit(T, root, seed);
  const {mesh, beam, cyl} = kit;
  const range = (a,b) => a+(b-a)*rand();
  const pick = colors => colors[Math.floor(rand()*colors.length)];
  const turn = 2*Math.PI;
  const at = (r,y,a) => [r*Math.sin(a),y,r*Math.cos(a)];
  const small = new T.IcosahedronGeometry(1,0), round = new T.IcosahedronGeometry(1,1);
  function bud(geo,color,p,w,h=w,d=w) {
    const m = mesh(root,geo,color,...p);
    m.scale.set(w,h,d);
    m.rotation.y = turn*rand();
    return m;
  }
  const phase = turn*rand();
  const oak = kind === "acorn";

  // Fold a saw-toothed outline over a raised midrib. Local +z is the tip.
  const blade = new T.BufferGeometry(), vertices = [];
  const widths = oak ? [.18,.43,.22,.4,.24,.36,.22] : [.28,.4,.28,.39,.23,.27,.12];
  for (const sign of [-1,1]) {
    let last = [0,0,0];
    for (let i=0; i<=widths.length; i++) {
      const t=(i+1)/(widths.length+1);
      const next=[sign*(widths[i]||0), .10*Math.sin(t*Math.PI)-.19*t*t, t];
      const rib=[0,.13,.42];
      vertices.push(...rib,...(sign>0 ? next : last),...(sign>0 ? last : next));
      last=next;
    }
  }
  blade.setAttribute("position",new T.Float32BufferAttribute(vertices,3));
  blade.computeVertexNormals();
  function leaf(p,a,size,color,tilt=0) {
    const m=mesh(root,blade,color,...p);
    m.scale.setScalar(size);
    m.rotation.set(tilt,a,range(-.35,.35),"YXZ");
  }
  function apple([u,y,v]) {
    const r=range(.158,.199);
    bud(round,pick([0xdb2a24,0xff5421,0xed3424,0xf44a2e]),[u,y,v],r,r*1.05,r);
    bud(small,0xffb578,[u-r*.54,y+r*.59,v+r*.55],r*.22,r*.15,r*.18);
    beam(root,0x6a3624,[u,y+r*.82,v],[u+.045,y+r*1.44,v],.021,5);
    leaf([u+.03,y+r*1.21,v],range(.55,2.15),.247,0x87ae31,-.19);
  }
  function acorn(p) {
    const nut=kit.group(root,...p);
    nut.rotation.set(.95,turn*rand(),.38,"YXZ");
    mesh(nut,round,0xd38230).scale.set(.125,.184,.125);
    mesh(nut,round,0x6e3926,0,.109,0).scale.set(.148,.104,.148);
    cyl(nut,0x955326,0,.076,0,.15,.145,.038,10);
    beam(nut,0x663727,[0,.162,0],[.052,.266,0],.027,5);
  }
  function bramble() {
    bud(round,0x307c42,[0,.59,0],.78,.61,.72);
    for(let i=0; i<10; i++) {
      const a=phase+i*turn/10, y=range(.34,.63);
      const p=at(.72,y,a);
      beam(root,0x785525,at(.18,0,a),p,.044,5);
      bud(round,pick([0x377d37,0x579934,0x42983c,0x338153]),p,.54,.49,.56);
      for(let j=-1;j<=1;j++)
        leaf(at(.8,y+.409,a),a+j*.74,range(.36,.56),pick([0x8fbe3e,0x6daa2d,0xb6d651]),.34);
      // One raspberry has a tapered tip and a ring of bright drupelets.
      for(let j=0; j<(i%2 ? 1 : 2); j++) {
        const [u,h,v]=at(j ? .48 : 1.16,j ? 1.047 : y+.246,a+j*.29);
        for(let k=0;k<6;k++) {
          const [dx,,dz]=at(.084,0,k*turn/6);
          bud(small,pick([0xc2163d,0xe92133,0xf94842,0xff665a]),[u+dx,h,v+dz],.082,.092,.082);
        }
        bud(small,0xb51536,[u,h-.104,v],.095);
        bud(small,0xfe5050,[u,h+.054,v],.1,.08,.1);
        leaf([u,h+.115,v],a+.7,.175,0x539129);
      }
      if(i%2===0) {
        const [u,h,v]=at(1.333,range(.16,.35),a);
        beam(root,0x438139,[u,0,v],[u,h,v],.022,4);
        for(let k=0;k<5;k++) {
          const [dx,,dz]=at(.075,0,k*turn/5);
          bud(small,0xfff5dc,[u+dx,h,v+dz],.068,.037,.068);
        }
        bud(small,0xffad27,[u,h+.02,v],.064);
      }
    }
  }
  function tree() {
    const bark=oak ? 0x754632 : 0x955130;
    const trunk=oak ? .47 : .272;
    root.userData.trunkRadius=trunk;
    const colors=oak ? [0x416631,0x5e8231,0x86a32d,0xb2be3c] : [0x427f38,0x62aa31,0x88be36,0xbad94a];
    const lean=range(-.15,.15);
    cyl(root,bark,lean/2,1,0,trunk*.59,trunk,2,10).rotation.z=-lean/2;
    const branches=oak ? 8 : 6;
    const apples=[];
    for(let i=0; i<branches; i++) {
      const a=phase+i*turn/branches;
      const y=range(2.15,2.52), r=oak ? 1.14 : .92;
      const elbow=at(.74,y-.64,a-.21), limb=at(r,y,a);
      beam(root,bark,[lean,.95,0],elbow,trunk*.51,7);
      beam(root,bark,elbow,limb,trunk*.36,7);
      beam(root,bark,at(.13,.54,a),at(trunk*2,-.04,a+.18),trunk*.37,6);
      beam(root,0x613427,at(trunk*.975,.15,a),at(trunk*.79+lean*Math.sin(a)*.42,.94,a),.023,4);
      bud(round,colors[0],limb,1.02,.74,.96);
      bud(round,colors[1],at(r,y+.448,a),.947,.75,.974);
      bud(round,colors[2],at(r*.89,y+.79,a+.23),.72,.52,.74);
      for(let k=0;k<4;k++)
        leaf(at(r+.35,y+.93,a),a+k*.59-.8,.46,colors[3],.17);
      if(kind==="fruit") {
        apples.push(at(r+.96,y+.14,a-.14),at(r+.79,y+.77,a+.24));
        if(i%2===0) apples.push(at(r*.89,y+1.28,a+.28));
      }
    }
    bud(round,colors[2],[lean,3.18,0],1.22,.94,1.25);
    for(let i=0;i<6;i++) {
      const a=phase+i*turn/6;
      bud(round,colors[3],at(.65,3.67,a),.545,.385,.51);
    }
    if(oak) {
      // A hollow and tufts of moss at the foot of the older tree.
      bud(round,0x533221,[lean/2,.84,.365],.173,.251,.061).rotation.y=0;
      for(let i=0;i<8;i++) {
        const a=phase+i*turn/8;
        bud(small,colors[1],at(.54,.084,a),.32,.165,.187);
        acorn(at(range(1.13,2.03),.158,a));
        leaf(at(1.2,.092,a+.11),a+.93,.48,pick([0xb56c2f,0xd99a36,0x97a934]));
      }
    } else if(kind==="fruit") {
      // Adding fruit never changes the shape of the same tree out of season.
      apples.forEach(apple);
      for(let i=0;i<3;i++) apple(at(range(.96,1.58),.167,range(-1.55,1.55)));
    }
  }
  if(kind==="berry") bramble();
  else tree();
  const plant=bakeVillage(T,root);
  plant.userData.trunkRadius=root.userData.trunkRadius;
  plant.userData.forage=true;
  // Drop empty construction groups; one drawable per resource.
  root.clear();
  root.add(plant);
  return plant;
}
