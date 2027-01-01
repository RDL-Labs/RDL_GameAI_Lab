// Provisional lower edge of branches and foliage in village drawing units.
// 1.5 = 0.75 LW, just above the resident head and the 0.70 LW walking band.
const VILLAGE_CROWN_BASE=1.5;

// Detailed village overlay on the day 435 district. The local shore and
// resource positions now use the same coordinates as the recorded walkers.
function buildIsland(T, kit, homes, onFlower) {
  const {scene, rand, group, mesh, ball, beam} = kit;
  const range=(a,b)=>a+(b-a)*rand();
  const pick=arr=>arr[Math.floor(rand()*arr.length)];
  const circle=Math.PI*2;
  const coast=shoreAt;
  const n=2048, scale=n/36;
  const paint=document.createElement('canvas');
  paint.width=paint.height=n;
  const brush=paint.getContext('2d',{willReadFrequently:true});
  brush.translate(n/2,n/2); brush.scale(scale,scale);
  const oval=(x,z,w,h,angle,color)=>{
    brush.fillStyle=color;
    brush.beginPath(); brush.ellipse(x,z,w,h,angle,0,circle); brush.fill();
  };
  function patch(x,z,r,color,aspect=1) {
    brush.save();
    brush.translate(x,z);
    brush.scale(1,aspect);
    const grad=brush.createRadialGradient(0,0,0,0,0,r);
    grad.addColorStop(0,color);grad.addColorStop(1,'rgba(0,0,0,0)');
    brush.fillStyle=grad;
    brush.fillRect(-r,-r,r*2,r*2);brush.restore();
  }
  brush.fillStyle='#92bd56';brush.fillRect(-18,-18,36,36);
  for(let i=0;i<430;i++) patch(range(-17,17),range(-15,17),range(.5,4),
    pick(['#eaf76857','#ffeb6a52','#17845463','#48884377','#7bcf7d55']));
  for(let i=0;i<36000;i++)
    oval(range(-16,16),range(-12,16),range(.035,.135),range(.012,.065),range(0,circle),
      pick(['#e1ed9d52','#eef68e39','#71a6484a','#60884035','#47793631']));
  const paths=[
    [[0,-11],[0,-7.2],[-2,-4.8],[-2.2,-2.4],[-1.6,-.8],[-1.2,1.2],[1.2,2.4],[3.2,3.4],[4.8,4.8]],
    [[0,-7.2],[3.2,-5.6],[4.2,-3.2],[4.6,-1.6],[5.2,.8],[4.8,2.8],[4.8,4.8]],
    [[-15,-2],[-9,-.8],[-6,.85],[-3.4,1],[0,.7],[4.9,.1],[8.5,.65],[15,3.6]],
    [[-5.9,-2.2],[-4.7,-1.9],[-2.1,-2.6]], [[4.4,-2],[5.2,-1.1],[6.5,-1.6]],
    [[-.6,1.1],[-3.3,2.5],[-4.4,4.2],[-3.95,6.55],[-2.9,7.8],[-.5,8.2],[3.5,7.7],[4.4,7.15],[4.8,4.8]],
    [[-8.4,1.8],[-7,1.4],[-5,2.4],[-4.4,4.2]], [[-.5,8.2],[0,10.5],[2.3,15]]
  ];
  const sand=['#d5a564','#edbf7d','#f6cd89','#dcaf70','#ffe09d'];
  function trail(points,width) {
    for(let p=1;p<points.length;p++){
      const [x,z]=points[p-1], [u,v]=points[p];
      const length=Math.hypot(u-x,v-z);
      for(let s=0;s<length;s+=.045) {
        const t=s/length, px=x+t*(u-x), pz=z+t*(v-z);
        const r=width*(.96+.11*Math.sin(3*px+2*pz)+range(0,.13));
        oval(px,pz,r,r,0,'#e7b977');
        for(let i=0;i<4;i++) {
          const a=range(0,circle), dis=range(.25,1.25)*r;
          oval(px+dis*Math.cos(a),pz+dis*Math.sin(a),range(.04,.17),range(.02,.1),a,pick(sand)+'90');
        }
      }
    }
  }
  for(let i=0;i<85;i++){
    const a=i*circle/85;
    oval(Math.sin(a)*1.5,Math.cos(a)*1.3,range(.91,1.27),range(.9,1.36),a,'#e6b779');
  }
  paths.forEach((pts,i)=>trail(pts,[.67,.57,.59,.46,.44,.53,.38,.55][i]));
  for(let i=0;i<700;i++) {
    const a=range(0,circle),d=range(.88,2.75);
    oval(Math.cos(a)*d,Math.sin(a)*d*.93,range(.03,.16),range(.02,.078),a,pick(sand)+'99');
  }
  for(let i=0;i<200000;i++) {
    brush.fillStyle=i%2?'#fff8c934':'#76370915';
    brush.fillRect(range(-15,15),range(-12,14),range(.01,.048),range(.01,.04));
  }
  for(const h of homes)patch(h.x,h.z,2.85,'#482c0dcf');
  patch(...kit.sites.workshop,2.15,'#5e371381',.68);patch(...kit.sites.statue,1,'#352211b0');
  patch(...kit.sites.tower,1.36,'#5c331978');patch(0,0,1.46,'#522808da');
  patch(...kit.sites.seat1,1.1,'#3a231997',.48);patch(...kit.sites.seat2,1.1,'#4525109b',.55);
  const foliage=group(scene);
  const stone=new T.DodecahedronGeometry(1,0);
  const leaf=new T.IcosahedronGeometry(1,0);
  const tuft=new T.IcosahedronGeometry(1,1);
  function bud(parent,geo,color,x,y,z,w,h=w,d=w) {
    const m=mesh(parent,geo,color,x,y,z);
    m.scale.set(w,h,d);return m;
  }
  const trees=[];
  function tree(x,z,s,pine=false,fruit=false) {
    const tree=group(scene,x,0,z);
    tree.scale.setScalar(s); tree.rotation.y=rand()*circle;
    if(Math.abs(x)<17&&Math.abs(z)<17)patch(x,z,s*2,'#1d3919bd');
    const trunk=mesh(tree,new T.CylinderGeometry(.16,.305,2.2,9),0x955631,0,1.1,0);
    trunk.rotation.z=.04;
    for(let i=0;i<4;i++) {
      const a=i*1.57;beam(tree,0x844427,[0,.34,0],[Math.sin(a)*.46,.01,Math.cos(a)*.46],.115);
    }
    // Measure in tree-local coordinates before applying the individual size.
    // Keeping the trunk and roots separate preserves the collision cylinder.
    const crown=new T.Group();
    if(pine) {
      for(let i=0;i<4;i++){
        const r=1.5-i*.27;
        const g=new T.CylinderGeometry(.12,r,1.52,10,3);
        const p=g.attributes.position;
        for(let k=0;k<p.count;k++){
          const a=Math.atan2(p.getX(k),p.getZ(k));
          const bottom=p.getY(k)<-.7;
          p.setY(k,p.getY(k)+(bottom?.12*Math.sin(5*a):0));
          if(!bottom){p.setX(k,p.getX(k)*.87);p.setZ(k,p.getZ(k)*.87);}
        }
        g.computeVertexNormals();
        const m=mesh(crown,g,[0x296c57,0x30815c,0x439658,0x78af54][i],0,1.65+i*.78,0);
        m.rotation.y=i*.42;
      }
    }else{
      const pal=pick([[0x4d9038,0x7eb837,0x97ca42],[0x447f44,0x6bb550,0xa6d94b],[0x548a33,0x88b33a,0xa6c745]]);
      for(let i=0;i<7;i++) {
        const a=i*1.047;
        const tx=Math.cos(a), tz=Math.sin(a);
        const y=range(2.12,2.48);
        if(i%2===0)beam(crown,0x8f5339,[0,1,0],[tx,y,tz],.145);
        bud(crown,tuft,pal[0],tx*.83,y,tz*.83,1.04,.88,1);
        bud(crown,tuft,pal[1],tx*.88,y+.44,tz*.88,range(.8,1.13),.86,1);
        if(fruit&&i<6&&!kit.stockDriven){
          bud(crown,tuft,i%2?0xe34221:0xff7232,tx*1.77,y-.04,tz*1.77,.205,.23,.205);
          bud(crown,leaf,0x538831,tx*1.77+.06,y+.2,tz*1.77,.21,.08,.12).rotation.z=.4;
        }
      }
      bud(crown,tuft,pal[2],0,3.17,0,1.4,1.02,1.39);
    }
    // Fit only the vertical extent, anchored at the existing tip. The trunk
    // must still reach the crown even on the smallest tree.
    const floor=(kit.crownBase ?? VILLAGE_CROWN_BASE)/s;
    const {min,max}=new T.Box3().setFromObject(crown,true);
    if(min.y<floor){
      if(floor>=max.y || floor>trunk.geometry.parameters.height)
        throw Error('Tree is too small for the village crown clearance');
      crown.scale.y=(max.y-floor)/(max.y-min.y);
      crown.position.y=max.y*(1-crown.scale.y);
    }
    tree.add(crown);
    // Keep separate bounds for culling and for looking through a canopy
    // that would otherwise cover the current subject in a recording.
    const meshTree=bakeVillage(T,tree);
    meshTree.userData.trunkRadius=trunk.geometry.parameters.radiusBottom;
    meshTree.material.side=T.FrontSide;
    trees.push({x,z,s,meshTree});
  }
  for(const p of [[-10.4,-4,1.04,0,1],[10.3,-4.5,1.08,0,1],[-10.8,-.7,1.1,1],[10.85,-1,.93,1],
    [-10.35,4,.88,0,1],[10.35,4.5,1,0,1],[-9.2,8.55,.97,1],[9.4,8.6,.93,1],
    [-7.5,-7,1.1,1],[7.4,-7.1,1.12,1],[-4.2,-7.3,1.04],[4.4,-7.5,1.12,0,1],
    [-3.2,11.4,.8],[3.6,11.2,.7,1]]) tree(...p);
  const updateField=buildOutskirts(T,kit,tree,trees);
  function clump(x,z,s) {
    patch(x,z,s*1.35,'#2f48187f');
    for(let i=0;i<5;i++) {
      const a=circle*i/5;
      bud(foliage,tuft,pick([0x79af3e,0x65a64b,0x518735,0x9db841]),x+Math.cos(a)*s*.6,
        s*.36,z+Math.sin(a)*s*.6,s*.54,s*range(.47,.86),s*.57);
      if(i%2)bud(foliage,leaf,0xea565e,x+Math.cos(a)*s*.7,s*.96,z+Math.sin(a)*s*.7,.09);
    }
  }
  for(const p of [[-8.4,-2,.72],[9,-.3,.6],[-6,2.2,.65],[7,2.9,.57],[-9.6,2.4,.79],
    [9.5,2.25,.74],[-3.7,-5.5,.8],[3.2,-5.8,.67],[-2.6,-7,.6],[2.2,-7.25,.54],
    [-8.2,6.3,1.07],[8.1,7,.8],[-7.2,8.9,.84],[7.45,9.3,.96],[2.6,8.8,.58],
    [-4.3,8.8,.59],[-.8,-3.5,.34]])clump(...p);
  const detail=group(scene);
  // Flat polygon petals and blades, grouped into one mesh below.
  const pixels=brush.getImageData(0,0,n,n).data;
  for(let i=0;i<2250;i++){
    const x=range(-12,12),z=range(-7.5,10);
    const pixel=4*(Math.floor(n/2+z*scale)*n+Math.floor(n/2+x*scale));
    if(pixels[pixel]>pixels[pixel+1]||homes.some(h=>Math.hypot(x-h.x,z-h.z)<1.78)) continue;
    const r=rand();
    if(r<.054) {
      const petals=pick([0xffee8c,0xfffcdd,0xfffcec,0xffbf2f,0xff9c55]);
      const size=range(.75,1.25);
      for(let j=0;j<3;j++){
        const u=x+range(-.2,.2),v=z+range(-.23,.23),h=range(.14,.35);
        for(let k=0;k<5;k++) {
          const a=k*circle/5;
          bud(detail,leaf,petals,u+.076*size*Math.cos(a),h,v+.076*size*Math.sin(a),.068*size,.048*size,.068*size);
        }
        bud(detail,leaf,0xfb911c,u,h+.03,v,.065);
        bud(detail,leaf,0x48862d,u,h/2,v,.032,h/2,.028);
        // Optional local verification of stems before the geometry is merged.
        onFlower?.({x:u,z:v,height:h,radius:.032});
      }
    }else if(r<.088){
      const s=range(.05,.23);
      bud(detail,stone,0xa49778,x,.02,z,s,s*.69,s*.9);
    }else{
      for(let k=-1;k<2;k++){
        const h=range(.044,.108);
        bud(detail,leaf,pick([0x619332,0x91b842,0xaac54c,0xc7d85d]),x+k*.053,h*.74,z,.038,h,.027).rotation.z=-k*.48;
      }
    }
  }
  bakeVillage(T,detail,false);
  bakeVillage(T,foliage);
  // Fade the local ground into the field across all four edges.
  brush.globalCompositeOperation='destination-out';
  for(let i=0;i<4;i++){
    const edge=brush.createLinearGradient(10,0,16,0);
    edge.addColorStop(0,'#00000000');edge.addColorStop(1,'#000000');
    brush.fillStyle=edge;brush.fillRect(10,-18,8,36);
    brush.rotate(Math.PI/2);
  }
  const tex=new T.CanvasTexture(paint);
  tex.colorSpace=T.SRGBColorSpace;
  tex.anisotropy=4;
  const floor=mesh(scene,new T.PlaneGeometry(36,36),new T.MeshStandardMaterial({map:tex,roughness:1,transparent:true,depthWrite:false}),0,0,0);
  floor.rotation.x=-Math.PI/2; floor.castShadow=false;
  floor.renderOrder=-1;
  // The extended district can have several islands in a single column.
  // Its own terrain already renders the sea, beaches and other shores.
  if(updateField.gridCoast)return animateVillageField(trees,updateField);
  const waves=group(scene);
  function band(base,width,color,y,variation=0) {
    const p=[],idx=[];
    for(let j=0;j<=900;j++) {
      const x=-110+j*220/900,z=coast(x)+base+variation*Math.cos(x*3);
      p.push(x,y,z,x,y,z-width);
      if(j>0)idx.push(j*2-2,j*2-1,j*2,j*2,j*2-1,j*2+1);
    }
    const g=new T.BufferGeometry();
    g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setIndex(idx);
    return mesh(scene,g,new T.MeshBasicMaterial({color,side:T.DoubleSide}));
  }
  const ocean=band(0,110,0x39bdd0,.03);
  const surf=band(0,1.7,0x73dfd2,.04);
  const foam=band(.1,.21,0xf7ffec,.045,.11);
  for(let i=0;i<680;i++) {
    const x=range(-87,50);const s=range(.035,.4);
    bud(waves,leaf,0xb4f8eb,x,.07,coast(x)-range(.38,14),s,.012,.025);
  }
  bakeVillage(T,waves,false);
  return animateVillageField(trees,(t,night)=>{
    updateField(t,night);
    foam.position.z=.165*Math.sin(t*1.6);waves.position.x=.19*Math.cos(t*1.2);
    ocean.material.color.set(night?0x1d4367:0x39bdd0);
    surf.material.color.set(night?0x296477:0x73dfd2);
    foam.material.color.set(night?0x87abb4:0xf7ffec);
  });
}

function animateVillageField(trees,updateField){
  let replaying=false;
  const animate=(t,night,subjects,tilt,orbit=0)=>{
    updateField(t,night);
    if(!subjects && !replaying)return;
    replaying=!!subjects;
    const offset=1/Math.tan(tilt),sin=Math.sin(orbit),cos=Math.cos(orbit);
    for(const {x,z,s,meshTree} of trees){
      // Close-ups orbit the actor. Test intervening trees in camera axes.
      const fade=replaying && subjects.some(({root:{position:p}})=>{
        const dx=x-p.x,dz=z-p.z,along=dx*sin+dz*cos;
        return Math.abs(dx*cos-dz*sin)<s*1.68+.17 && along>-.35 && along<offset*s*3.5+.65;
      });
      const mat=meshTree.material;
      if(fade)mat.opacity=orbit ? .025 : .12;
      if(mat.transparent!==fade){
        mat.transparent=fade;
        if(!fade)mat.opacity=1;
        mat.depthWrite=!fade;mat.needsUpdate=true;
      }
    }
  };
  animate.trees=trees;
  return animate;
}
