// Loaded in place of outskirts.js for recorded district replays.
// All geometry is for the observer. The exercise used the RGB-D renderer.
let villageDistrict,fieldSide,villageBounds,fieldSites,fieldCrops;
function installFarField(field,dynamicSites=null) {
  villageDistrict=field;
  fieldSide=field.cells.length*field.cell;
  villageBounds={west:-fieldSide/2,east:fieldSide/2,north:-fieldSide/2,south:fieldSide/2};
  fieldSites=field.sites.filter(s=>s[3]>0);
  const crops=new Map();
  for(const i of dynamicSites||[])crops.set(i,{stock:field.sites[i][3]});
  fieldCrops=crops;
  // Panels share one scene. Recompute from the recorded start on every
  // draw, including backward seeks and sites picked only in the other run.
  return function updateStock(pickups,sec) {
    for(const [i,crop] of crops) {
      let remaining=crop.stock;
      for(const {t,siteIndex} of pickups)if(siteIndex===i&&t<=sec)remaining--;
      if(crop.mesh)crop.mesh.visible=remaining>0;
    }
  };
}
const fieldPaths=[]; // No implied road to a distant harvest.
function fieldCell(x,z) {
  const {cells,cell}=villageDistrict;
  return cells[Math.floor((z-villageBounds.north)/cell)]?.[Math.floor((x-villageBounds.west)/cell)];
}
// Compatibility with the village visitor's north-shore probe. Rendering
// uses the full grid below, including inland water and the north-west cape.
function shoreAt(x) {
  const {cells,cell}=villageDistrict;
  const i=Math.floor((x-villageBounds.west)/cell);
  return villageBounds.north+cell*cells.findIndex(row=>row[i]!=='6');
}

function buildOutskirts(T,kit,tree,trees) {
  const {scene,group,mesh,beam,cyl}=kit;
  const {cells,cell,sites,solids}=villageDistrict;
  const n=cells.length;
  // Draw a single softly shaded surface. Interpolate *between* recorded
  // centres so that even single-cell islands and inlets keep their colour.
  const density=16, size=n*density, data=new Uint8ClampedArray(4*size*size);
  const {rand}=villageKit(T,scene,435);
  const sea=cells.map(row=>Array.from(row,c=>+(c==='6')));
  const wood=cells.map(row=>Array.from(row,c=>+(c==='3')));
  const samples=Array.from({length:size},(_,i)=>{
    const q=Math.max(0,Math.min(n-1,(i+.5)/density-.5)),a=Math.floor(q);
    return [a,Math.min(a+1,n-1),q-a];
  });
  const mix=(a,b,k)=>a+(b-a)*k;
  for(let j=0;j<size;j++) {
    const [a,b,v]=samples[j];
    for(let i=0;i<size;i++) {
      const [c,d,u]=samples[i];
      const blend=g=>mix(mix(g[a][c],g[a][d],u),mix(g[b][c],g[b][d],u),v);
      const water=blend(sea),forest=blend(wood);
      const ripple=Math.sin(.18*i+.6*Math.sin(.32*j));
      const texture=6*Math.sin(.035*i+.07*j)+5*Math.cos(.099*i-.037*j)+14*(rand()-.5);
      const k=4*((size-j-1)*size+i);
      let r,g,h;
      if(water>.5) {
        r=53+55*(1-water);g=180+72*(1-water);h=204+28*(1-water);
        if(water<.57+.043*ripple) {r=203;g=249;h=227;}
      } else {
        const beach=Math.min(1,water*7);
        r=mix(152-62*forest,235,beach);
        g=mix(191-49*forest,202,beach);
        h=mix(83-9*forest,133,beach);
      }
      data[k]=r+texture;data[k+1]=g+.85*texture;data[k+2]=h+.55*texture;data[k+3]=255;
    }
  }
  function shade(x,z,r) {
    const scale=density/cell, cx=size/2+x*scale, cy=size/2-z*scale, span=r*scale;
    for(let j=Math.max(0,Math.floor(cy-span));j<Math.min(size,cy+span);j++) {
      for(let i=Math.max(0,Math.floor(cx-span));i<Math.min(size,cx+span);i++) {
        const d=((i-cx)**2+(j-cy)**2)/span**2;
        if(d>1)continue;
        const k=4*(j*size+i),light=1-.63*(1-d)**2;
        data[k]*=light;data[k+1]*=light;data[k+2]*=light;
      }
    }
  }

  const crown=new T.IcosahedronGeometry(1,1), small=new T.IcosahedronGeometry(1,0);
  function bud(root,geo,color,x,y,z,w,h=w,d=w) {
    const piece=mesh(root,geo,color,x,y,z);
    piece.scale.set(w,h,d);
    return piece;
  }
  // Keep separate tree meshes so the normal overhead canopy fade can
  // reveal an actor. Scene art approximates silhouettes, not camera pixels.
  function plant(x,z,kind,radius,height,stock=0,crop=null) {
    const root=group(scene,x,0,z);
    if(crop)crop.position.copy(root.position);
    const oak=kind==='acorn', orchard=kind==='fruit', forest=!oak&&!orchard;
    const a=rand()*Math.PI*2, r=radius || (oak ? .45 : .272)*(.85+.3*rand());
    const h=height || (forest?4.65:4.35)+rand()*.42;
    const bark=oak?0x754632:0x955631;
    const canopy=forest?0x447f44:oak?0x658b33:0x529439;
    const rim=forest?0x76b65a:oak?0x9dbf40:0x92c946;
    cyl(root,bark,0,h*.25,0,r*.76,r,h*.5,8);
    if(forest && (!height||h>4.55)) {
      for(let i=0;i<3;i++){
        cyl(root,[0x296c57,0x398459,0x65a45c][i],0,h*(.51+i*.15),0,
            i===2 ? .02 : .24,Math.max(1.35,1.9*r)-.31*i,h*.38,9);
      }
    } else {
      for(let j=0;j<2;j++){
        const angle=a+j*Math.PI+(rand()-.5), reach=.48+rand()*.28;
        const u=Math.cos(angle)*reach,v=Math.sin(angle)*reach;
        beam(root,bark,[0,h*.38,0],[u,h*.67,v],r*.58,7);
        const y=h*(.69+rand()*.055);
        bud(root,crown,canopy,u,y,v,1.16,.98,1.18);
        bud(root,crown,rim,u*.84,y+.58,v*.84,.96,.65,.95);
        for(let i=0;i<3;i++) {
          const t=angle+i*1.03-1.03;
          bud(root,small,0xb5ce56,u+.76*Math.cos(t),y+.94,v+.76*Math.sin(t),.33,.18,.36);
        }
        if(orchard && stock)for(let i=-1;i<=1;i++){
          const t=angle+i*.96,dx=u+1.09*Math.cos(t),dz=v+1.09*Math.sin(t);
          bud(crop||root,crown,0xef4825,dx,y-.34,dz,.213,.23,.213);
          bud(crop||root,small,0xa4c342,dx+.08,y-.11,dz,.16,.055,.09);
        }
      }
    }
    if(oak && stock)for(let i=0;i<6;i++){
      const angle=i*Math.PI/3, dx=1.56*Math.sin(angle), dz=1.56*Math.cos(angle);
      bud(crop||root,crown,0xd38230,dx,.16,dz,.17,.185,.17);
      bud(crop||root,small,0x6e3926,dx,.29,dz,.17,.127,.17);
    }
    const meshTree=bakeVillage(T,root);
    meshTree.material.side=T.FrontSide;
    meshTree.userData.trunkRadius=r;
    meshTree.userData.forage=!forest;
    trees.push({x,z,s:h/4.35,meshTree});
    shade(x,z,2.85);
  }

  // The original village tree centres were rounded to 8 decimal places
  // during export. Reversing the Z axis may leave a floating-point tail.
  const key=(x,z)=>x.toFixed(8)+','+z.toFixed(8);
  const existing=new Set(trees.map(({x,z})=>key(x,z)));
  const details=group(scene);
  for(const [x,z,kind,r,h] of solids) {
    if(kind==='tree') {
      if(!existing.has(key(x,z)))plant(x,z,kind,r,h);
    } else {
      const y=h||r;
      bud(details,small,0x85889e,x,y*.36,z,r,y*.64,r);
      shade(x,z,r*1.5);
    }
  }
  // As in vision.jl, a crop is visible until the last unit is picked.
  // Bake only changing crops separately, leaving bare plants in place.
  for(const [siteIndex,[x,z,kind,stock]] of sites.entries()) {
    const changing=fieldCrops.get(siteIndex);
    const crop=changing&&stock ? group(scene) : null;
    if(kind==='fruit'||kind==='acorn')plant(x,z,kind,null,null,stock,crop);
    if(kind==='berry') {
      bud(details,crown,0x438339,x,.43,z,.78,.58,.77);
      shade(x,z,1.4);
      for(let i=0;i<6;i++){
        const a=i*Math.PI/3,u=Math.sin(a),v=Math.cos(a);
        bud(details,small,0x87b846,x+.51*u,.63,z+.51*v,.33,.31,.33);
        if(stock)bud(crop||details,crown,0xd32350,x+.78*u,.80,z+.78*v,.18);
      }
    }
    if(kind==='shell'&&stock) {
      if(!crop)shade(x,z,.93); // Avoid a permanent shadow after pickup.
      for(const [dx,dz] of [[-.2,-.16],[.14,-.04],[.04,.26]]) {
        bud(crop||details,crown,0xffe1d6,x+dx,.116,z+dz,.217,.12,.205);
        for(let j=-1;j<=1;j++)
          bud(crop||details,small,0xe99472,x+dx+.074*j,.217,z+dz,.021,.028,.13);
      }
    }
    if(crop)changing.mesh=bakeVillage(T,crop,false);
  }
  bakeVillage(T,details,false);
  // Sparse ground detail for close-ups. Keep it in tiles so a village
  // camera doesn't have to draw the grass at the opposite end of the map.
  const paint=new T.MeshStandardMaterial({vertexColors:true,side:T.DoubleSide});
  const greens=[0x517639,0x88af48,0x79a836,0xb9d75e,0xd8df6b].map(t=>new T.Color(t).toArray());
  const glint=new T.Color(0xb2e8e7).toArray();
  const tile=16;
  for(let a=0;a<n;a+=tile)for(let b=0;b<n;b+=tile) {
    const points=[],colors=[];
    function blade(rgb,...p) {
      points.push(...p);
      colors.push(...rgb,...rgb,...rgb);
    }
    for(let i=a;i<Math.min(n,a+tile);i++)for(let j=b;j<Math.min(n,b+tile);j++) {
      const wet=sea[j][i];
      for(let k=0;k<(wet ? 1 : 6);k++){
        const x=(i+rand())*cell-fieldSide/2,z=(j+rand())*cell-fieldSide/2;
        if(Math.abs(x)<13 && Math.abs(z)<13)continue;
        if(wet){
          if(rand()<.28)blade(glint,x-.34,0,z,x,0,z+.05,x+.22,0,z-.03);
          continue;
        }
        const h=.085+rand()*.155;
        for(let side=-1;side<=1;side++){
          const u=x+side*.065;
          const tint=greens[(wood[j][i]?0:2)+Math.floor(rand()*3)];
          blade(tint,u-.053,0,z,u+side*h*.7,h,z+.07,u+.047,0,z-.025);
        }
      }
    }
    if(!points.length)continue;
    const grass=new T.BufferGeometry();
    grass.setAttribute('position',new T.Float32BufferAttribute(points,3));
    grass.setAttribute('color',new T.Float32BufferAttribute(colors,3));
    grass.computeVertexNormals();
    mesh(scene,grass,paint).castShadow=false;
  }
  const tex=new T.DataTexture(new Uint8Array(data.buffer),size,size);
  tex.colorSpace=T.SRGBColorSpace;
  tex.generateMipmaps=true;
  tex.minFilter=T.LinearMipmapLinearFilter;tex.magFilter=T.LinearFilter;
  tex.anisotropy=4;tex.needsUpdate=true;
  const floor=mesh(scene,new T.PlaneGeometry(fieldSide,fieldSide),new T.MeshStandardMaterial({map:tex}),0,-.015,0);
  floor.rotation.x=-Math.PI/2;floor.castShadow=false;
  const update=()=>{};
  update.gridCoast=true;
  return update;
}
