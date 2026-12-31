// Rendering coordinates, +Z south. Include C's southern outing and the
// acorn sites on the next row of the same day-435 district.
const villageBounds={west:-72,east:32,north:-54,south:34};
const fieldSites=villageDistrict.sites.filter(([x,z,kind,stock])=>
  x>=villageBounds.west && x<=villageBounds.east && z>=villageBounds.north &&
  z<=villageBounds.south && (stock>0 || kind==='fruit'));
function fieldCell(x,z) {
  return villageDistrict.cells[Math.floor((128+z)/4)]?.[Math.floor((128+x)/4)];
}
// First land cell of the north coast in each column. Round off the corners
// between centres for waves. The original grid remains available on the map.
const shoreLine=Array.from({length:64},(_,i)=>4*villageDistrict.cells.findIndex(row=>row[i]!=='6')-128);
function shoreAt(x) {
  const u=Math.min(62.999,Math.max(0,(126+x)/4)), i=Math.floor(u);
  return shoreLine[i]+(u-i)*(shoreLine[i+1]-shoreLine[i])+.28*Math.sin(x*1.26)+.15*Math.sin(x*2.17);
}
const fieldPaths=[
  [[-12,-1.7],[-15,-2],[-16,2],[-20,7],[-22,8],[-26,8],[-29,4],[-33,1],[-38,0],[-40,-3],
   [-46,-5],[-51,-2],[-56,-3],[-60,-8],[-60,-13],[-57,-19],[-54,-22],[-54,-30],[-51,-32]],
  [[0,-9],[0,-11],[1,-15],[4,-19],[4.5,-23],[3,-28],[5,-32],[3,-37],[5,-40],[6,-44],[6,-46]],
  [[-29,4],[-31,8],[-36,11],[-36,17],[-33,20],[-29,22],[-27,27]],
  [[0,10],[2.3,15],[.5,18],[1,24],[-4,33]],
  [[12,2.4],[15,3.6],[19,3],[23,-1],[22,-5],[18,-9],[16,-16],[10,-18],[4,-19]]
];
function pathDistance(x,z) {
  let min=Infinity;
  for(const line of fieldPaths)for(let i=1;i<line.length;i++){
    const [a,b]=line[i-1],dx=line[i][0]-a,dz=line[i][1]-b;
    const u=Math.max(0,Math.min(1,((x-a)*dx+(z-b)*dz)/(dx*dx+dz*dz)));
    min=Math.min(min,(a+u*dx-x)**2+(b+u*dz-z)**2);
  }
  return Math.sqrt(min);
}

function buildOutskirts(T,kit,tree,trees){
  const {scene,group,mesh,rand}=kit;
  const tau=Math.PI*2;
  const between=(a,b)=>a+(b-a)*rand();
  const choose=a=>a[Math.floor(rand()*a.length)];
  const shoreUpdates=[];
  const decorations=group(scene);
  const occupied=trees.map(({x,z})=>[x,z]);
  // Medium-frequency markings cover the landscape, while the small village
  // has a separate high-resolution layer. Only one terrain texture upload.
  const ground=document.createElement('canvas');
  const width=160, resolution=3072;
  ground.width=ground.height=resolution;
  const g=ground.getContext('2d',{willReadFrequently:true});
  g.scale(resolution/width,resolution/width);
  g.translate(100,90);
  const spot=(x,z,r,color)=>{
    const a=g.createRadialGradient(x,z,0,x,z,r);
    a.addColorStop(0,color);a.addColorStop(1,color.slice(0,7)+'00');
    g.fillStyle=a;g.fillRect(x-r,z-r,r*2,r*2);
  };
  const disc=(x,z,w,h,color)=>{
    g.fillStyle=color;
    g.beginPath();g.ellipse(x,z,w,h,0,0,tau);g.fill();
  };
  g.fillStyle='#9abc56';g.fillRect(-100,-90,width,width);
  for(let z=-86;z<70;z+=4)for(let x=-98;x<61;x+=4){
    if(fieldCell(x,z)==='3')spot(x,z,8,'#356740e0');
    else spot(x,z,6,choose(['#9ee06580','#ecd66185','#579f6896','#dce56f8b']));
  }
  for(let i=0;i<5400;i++) {
    const x=between(-93,55),z=between(-65,57);
    spot(x,z,between(.56,3.4),choose(['#34825d5a','#27563130','#f6e45958','#c0e9554d']));
  }
  // Sand and foam follow the same continuous shoreline.
  for(let i=0;i<12;i++){
    g.beginPath();g.moveTo(-101,-91);
    for(let x=-101;x<62;x+=.14)
      g.lineTo(x,shoreAt(x)+6.1-.24*i+.8*Math.cos(.52*x)+between(-.35,.35));
    g.lineTo(62,-91);g.closePath();
    g.fillStyle='#ffd79555';g.fill();
  }
  for(const line of fieldPaths)for(let i=1;i<line.length;i++){
    const [x,z]=line[i-1], dx=line[i][0]-x,dz=line[i][1]-z;
    for(let j=0;j<=1;j+=.10/Math.hypot(dx,dz)){
      const px=x+j*dx,pz=z+j*dz;
      const w=.83+Math.sin(px*1.2+pz)*.1;
      disc(px,pz,w,w,'#d9ae70a6');
      for(let k=0;k<8;k++){
        const a=rand()*tau,d=rand()*1.18;
        disc(px+Math.cos(a)*d,pz+Math.sin(a)*d,between(.05,.19),between(.04,.1),
          choose(['#ffebaf91','#a8804a66','#eeca85a8']));
      }
    }
  }
  for(let i=0;i<97000;i++){
    const x=between(-86,48),z=between(-60,48);
    disc(x,z,between(.04,.19),between(.028,.08),choose(['#fffbb84d','#fbe68633','#463c212e','#40523527']));
  }
  function plant(x,z,pine){
    const s=between(.77,1.12);
    tree(x,z,s,pine,false);occupied.push([x,z]);
    spot(x,z,s*2.2,'#263612de');
  }
  function room(x,z,r) {
    return !occupied.some(([a,b])=>Math.abs(x-a)<r&&Math.abs(z-b)<r&&(x-a)**2+(z-b)**2<r*r);
  }
  // Keep the original scenery seed and rejection order. Reserving the new
  // southern sites up front would move trees in the old eye experiments.
  const originalSouth=30;
  const extension=fieldSites.filter(([,z])=>z>originalSouth);
  for(const [x,z,kind,stock] of fieldSites){
    if(kind==='shell'){
      shoreUpdates.push(buildShore(T,kit,x,z));
      continue;
    }
    const meshTree=buildForage(T,kit,kind==='fruit'&&!stock?'orchard':kind,x,z,Math.abs(417*x+53*z)+337);
    const s=kind==='berry'?.44:1;
    if(kind!=='berry')trees.push({x,z,s,meshTree});
    if(z<=originalSouth)occupied.push([x,z]);
    spot(x,z,2.65*s,'#19351fcb');
  }
  const backgroundStart=trees.length;
  for(const [x,z] of villageDistrict.trees)if(x>=-85 && z<=42 && x<42 && z>-60 && room(x,z,2))plant(x,z,false);
  // Additional background trees and wildflowers are illustrations. None are
  // added to LW's collision grid, stocks or speaker/observer lists.
  for(let z=-55;z<44;z+=3.75)for(let x=-86;x<=46;x+=3.8){
    const u=x+rand()*2,v=z+rand()*2;
    if((Math.abs(u)<12&&Math.abs(v)<13)||v<shoreAt(u)+6)continue;
    const forest=fieldCell(u,v)==='3';
    const chance=forest?.68:.195+.12*Math.sin(.47*u)*Math.cos(v*.6);
    if(rand()>chance||!room(u,v,2.8)||pathDistance(u,v)<1.95)continue;
    plant(u,v,rand()<(forest?.36:.27));
  }
  for(const [x,z,pine] of [[-17,4,1],[-19,10,0],[-24,4,0],[-27,12,1],[10,-41,1],[-1,-40,0],
    [7.5,-14,1],[-5,-14,0],[18,-2,1],[25,-7,0],[-34,-4,1]]){
    if(room(x,z,2.3))plant(x,z,pine);
  }
  // Replace only overlapping background trees, including visitor barriers.
  for(let i=trees.length-1;i>=backgroundStart;i--){
    const {x,z,meshTree}=trees[i];
    if(extension.some(([u,v])=>Math.hypot(x-u,z-v)<2.8)){
      meshTree.parent.removeFromParent();
      trees.splice(i,1);
    }
  }
  // Low cost patches of petals, stones, ferns and grass blades. Draw only
  // the nearby tiles, without allocating a JS object per blade.
  const palette=new Map();
  const pasture=[0xfffcce,0xffce35,0xffaf24,0xfffaf3,0xff905e];
  const wood=[0xffefd6,0xe9c8ec,0xd5d9ff,0xfffca2];
  const blades=[0x80ad36,0x85b847,0xacc84b,0xcad654,0x72a341];
  for(let a=-88;a<40;a+=16)for(let b=-56;b<40;b+=16){
    const pts=[],rgb=[];
    function triangle(tint,...coords){
      if(!palette.has(tint))palette.set(tint,new T.Color(tint).toArray());
      const c=palette.get(tint);
      pts.push(...coords);rgb.push(...c,...c,...c);
    }
    for(let i=0;i<510;i++){
      const x=a+16*rand(),z=b+16*rand(),d=z-shoreAt(x);
      if(d<.4||(Math.abs(x)<11.4&&Math.abs(z)<10)||pathDistance(x,z)<.96)continue;
      const inWood=fieldCell(x,z)==='3';
      if(d<4.7){
        if(rand()>.18)continue;
        const w=between(.05,.23);
        triangle(0xe8b084,x-w,0,z,x,w*.46,z-w*.43,x+w,0,z);
        triangle(0xf9d193,x-w,0,z,x+w,0,z,x-w*.36,0,z+w*.4);
        triangle(0xf2c593,x+w,0,z,x,w*.46,z-w*.43,x+w*.4,0,z-w*.66);
        continue;
      }
      const h=between(.08,.25);
      for(let j=-1;j<=1;j++){
        const u=x+j*.06;
        triangle(inWood?choose([0x629840,0x729943,0x4d8e4f]):choose(blades),
          u-.045,0,z,u+j*h,h*(1-.2*Math.abs(j)),z+.052,u+.045,0,z);
      }
      if(rand()<(inWood?.074:.12)){
        const color=choose(inWood?wood:pasture);
        for(let j=0;j<3;j++){
          const u=x+between(-.27,.27),v=z+between(-.26,.26),y=between(.18,.38);
          triangle(0x4f8936,u-.02,0,v,u,y,v,u+.02,0,v);
          for(let k=0;k<5;k++){
            const r=.135,f=k*tau/5;
            triangle(color,u,y,v,u+Math.cos(f)*r,y+.05,v+Math.sin(f)*r,
              u+Math.cos(f+.93)*r,y+.045,v+Math.sin(f+.93)*r);
          }
          triangle(0xfca720,u-.046,y+.04,v,u,y+.05,v-.057,u+.05,y+.05,v+.05);
        }
      }
    }
    if(!pts.length)continue;
    const geometry=new T.BufferGeometry();
    geometry.setAttribute('position',new T.Float32BufferAttribute(pts,3));
    geometry.setAttribute('color',new T.Float32BufferAttribute(rgb,3));
    geometry.computeVertexNormals();
    const patch=mesh(decorations,geometry,new T.MeshStandardMaterial({vertexColors:true,side:T.DoubleSide}));
    patch.castShadow=false;
  }
  const texture=new T.CanvasTexture(ground);
  texture.colorSpace=T.SRGBColorSpace;texture.anisotropy=4;
  const terrain=mesh(scene,new T.PlaneGeometry(width,width),new T.MeshStandardMaterial({map:texture}),-20,-.015,-10);
  terrain.rotation.x=-Math.PI/2;terrain.castShadow=false;
  // The fluttering wings are decorative, just like the gulls at the cove.
  const moths=[[18,2,0xffa42c],[22,1,0x83e1fe],[21,-1,0xffef8f],[17,-1,0xffbf42],
    [-25,11,0xffc520],[-21,8,0xffffca]].map(([x,z,dye],i)=>{
    const moth=group(scene,x,.65,z);
    const wings=[-1,1].map(side=>{
      const hinge=group(moth);
      for(const [dx,dz,w,h] of [[.14,-.045,.14,.115],[.083,.066,.082,.095]]){
        const geo=new T.SphereGeometry(1,9,5);
        mesh(hinge,geo,0x5c3a35,dx*side,0,dz).scale.set(w,.022,h);
        mesh(hinge,geo,dye,dx*.94*side,.012,dz).scale.set(.84*w,.017,.85*h);
      }
      bakeVillage(T,hinge,false);
      return hinge;
    });
    return time=>{
      const t=time*.85+i*2;
      moth.position.set(x+.88*Math.sin(t),.92+.3*Math.sin(1.8*t),z+.67*Math.cos(t));
      moth.rotation.y=-t;
      const lift=.46+.80*Math.cos(t*18);
      wings[0].rotation.z=-lift;wings[1].rotation.z=lift;
    };
  });
  return (time,night)=>{
    for(const update of shoreUpdates)update(time,night);
    for(const update of moths)update(time);
  };
}
