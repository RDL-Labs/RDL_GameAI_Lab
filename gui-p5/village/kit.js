// Mesh construction helpers. Local artwork only, no state from the simulation.
function villageKit(T, scene, seed) {
  let state = seed >>> 0;
  const rand = () => (state = Math.imul(state, 1664525) + 1013904223 >>> 0) / 4294967296;
  const paints = new Map();
  function paint(color) {
    if (color.isMaterial) return color;
    if (!paints.has(color)) paints.set(color, new T.MeshStandardMaterial({color, roughness: .95}));
    return paints.get(color);
  }
  function group(parent, x=0,y=0,z=0) {
    const g=new T.Group();
    g.position.set(x,y,z);
    parent.add(g);
    return g;
  }
  function mesh(parent, geometry, color, x=0,y=0,z=0) {
    const m=new T.Mesh(geometry, paint(color));
    m.position.set(x,y,z);
    m.receiveShadow=true;
    m.castShadow=true;
    parent.add(m);
    return m;
  }
  const sphere=new T.SphereGeometry(1,14,10), cube=new T.BoxGeometry();
  const rods = new Map();
  function box(parent, color, x,y,z,w,h,d) {
    const m=mesh(parent,cube,color,x,y,z);
    m.scale.set(w,h,d);
    return m;
  }
  function ball(parent, color, x,y,z,rx,ry=rx,rz=rx) {
    const m=mesh(parent,sphere,color,x,y,z);
    m.scale.set(rx,ry,rz);
    return m;
  }
  function cyl(parent, color, x,y,z,top,base,height,sides=12) {
    if (top!==base) return mesh(parent,new T.CylinderGeometry(top,base,height,sides),color,x,y,z);
    if (!rods.has(sides)) rods.set(sides,new T.CylinderGeometry(1,1,1,sides));
    const m=mesh(parent,rods.get(sides),color,x,y,z);
    m.scale.set(top,height,base);
    return m;
  }
  const up=new T.Vector3(0,1,0);
  function beam(parent, color, a,b,radius,sides=8) {
    const d = new T.Vector3(...b).sub(new T.Vector3(...a));
    const m=cyl(parent,color,(a[0]+b[0])/2,(a[1]+b[1])/2,(a[2]+b[2])/2,radius,radius,d.length(),sides);
    m.quaternion.setFromUnitVectors(up,d.normalize());
    return m;
  }
  return {scene,rand,mesh,group,ball,box,cyl,beam};
}

// Bake a collection of opaque painted shapes into one indexed mesh. Retain
// local/world transforms on animated subtrees and their parent hierarchy.
function bakeVillage(T, root, cast=true) {
  const sources=[];
  let size=0, indices=0;
  function visit(n) {
    if (n.userData.keep || !n.visible) return;
    if (n.isMesh && n.material.color && !n.material.map && !n.material.transparent) {
      sources.push(n);
      const g=n.geometry;
      size+=g.attributes.position.count;
      indices+=g.index ? g.index.count : g.attributes.position.count;
    }
    n.children.forEach(visit);
  }
  root.updateWorldMatrix(true,true);
  visit(root);
  if (!size) return null;
  const out=new T.BufferGeometry(), pos=new Float32Array(3*size), norms=new Float32Array(3*size);
  const colors=new Float32Array(3*size), ix=size>65535?new Uint32Array(indices):new Uint16Array(indices);
  const local=root.matrixWorld.clone().invert();
  const transform=new T.Matrix4(), rotation=new T.Matrix3(), v=new T.Vector3();
  let first=0, next=0;
  for (const shape of sources) {
    const g=shape.geometry, p=g.attributes.position, rgb=shape.material.color;
    if (!g.attributes.normal) g.computeVertexNormals();
    transform.multiplyMatrices(local,shape.matrixWorld);
    rotation.getNormalMatrix(transform);
    for (let i=0;i<p.count;i++) {
      const j=3*(first+i);
      v.fromBufferAttribute(p,i).applyMatrix4(transform).toArray(pos,j);
      v.fromBufferAttribute(g.attributes.normal,i).applyNormalMatrix(rotation).toArray(norms,j);
      rgb.toArray(colors,j);
    }
    if (g.index) for (const i of g.index.array) ix[next++]=first+i;
    else for (let i=0;i<p.count;i++) ix[next++]=first+i;
    first+=p.count;
    shape.removeFromParent();
  }
  for(const [key,data] of Object.entries({position:pos,normal:norms,color:colors}))
    out.setAttribute(key,new T.BufferAttribute(data,3));
  out.setIndex(new T.BufferAttribute(ix,1));
  const m=new T.Mesh(out,new T.MeshStandardMaterial({vertexColors:true,roughness:.96,side:T.DoubleSide}));
  m.castShadow=cast;
  m.receiveShadow=true;
  root.add(m);
  return m;
}
