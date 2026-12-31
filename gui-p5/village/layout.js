// Four-house district authoring. All pairs are LW offsets from the hearth,
// east then north. Keep old recordings on the original arrangement.
function villageLayout(value={
  schema:1,
  houses:{A:[-3.4,2],B:[-2.8,-2.8],C:[3.4,1.8],D:[2.8,-2.8]},
  tower:[0,2],workshop:[-2.2,0],statue:[-4.2,-.6],
  seat1:[-.55,-1.2],seat2:[1.15,.375]
}){
  function keys(obj,expected,name){
    if(!obj || typeof obj!=='object' || Array.isArray(obj) ||
       Object.keys(obj).length!==expected.length || expected.some(k=>!Object.hasOwn(obj,k)))
      throw Error(name+' の項目が一致しません。必要な項目は '+expected.join(', '));
  }
  function pair(p,name){
    if(!Array.isArray(p) || p.length!==2 || !Number.isFinite(p[0]) || !Number.isFinite(p[1]))
      throw Error(name+' の座標には東西・南北の数値が必要です');
    return [p[0],p[1]];
  }
  const owners=['A','B','C','D'], props=['tower','workshop','statue','seat1','seat2'];
  keys(value,['schema','houses',...props],'配置');
  if(value.schema!==1)throw Error('未対応の配置形式です');
  keys(value.houses,owners,'家');
  const plan={schema:1,houses:{}};
  for(const id of owners)plan.houses[id]=pair(value.houses[id],id);
  for(const id of props)plan[id]=pair(value[id],id);
  return plan;
}

// Relative coordinates use the same axes and units as villagePoint.
// Only positions change. Mesh scale, camera and resident size are independent.
function villageSites(layout){
  const {schema,houses,...props}=villageLayout(layout);
  return Object.fromEntries(Object.entries({...houses,...props}).map(([key,[x,z]])=>[key,[2*x,-2*z]]));
}

// The render export uses absolute LW coordinates. Attached items have the
// same parent as in huts.js and move with the house, including its rotation.
function villageGroup({kind,id}){
  if(kind==='house')return id.split(':')[1];
  if(kind==='log')return 'seat'+id.split(':')[1];
  return ({jar:'A',woodpile:'B',stump:'B',laundry:'C',basket:'D',
    workshop:'workshop',table:'workshop',tower:'tower',statue:'statue'})[kind];
}

// Quick preview from the original cylinders. The exporter independently
// builds the actual meshes and checks them again before writing.
function relocateVillage(layout,originals){
  const base=villageLayout();
  const transforms={};
  const {schema,houses,...props}=layout;
  for(const [key,[x,z]] of Object.entries({...houses,...props})){
    const [u,v]=base.houses[key]??base[key];
    const angle=layout.houses[key]?Math.atan2(z,x)-Math.atan2(v,u):0;
    transforms[key]={x,z,u,v,c:Math.cos(angle),s:Math.sin(angle)};
  }
  return originals.map(o=>{
    const t=transforms[villageGroup(o)];
    if(!t)return o;
    const dx=o.x-t.u,dz=o.z-6-t.v;
    return {...o,x:t.x+t.c*dx-t.s*dz,z:6+t.z+t.s*dx+t.c*dz};
  });
}

// Placement checks only. The live LW still checks land, starting positions,
// actual passage and collisions. No layout information goes into an MB.
function villageConflict(plan,obstacles,sites){
  const {houses,workshop:[wx,wz]}=plan;
  const fixtures=[[...plan.workshop,.7],[...plan.statue,.3],[...plan.tower,.3],
    [wx+1.4,wz,.5],[.8,0,.4]]; // existing workstation offset and disposal
  const moving=[],fixed=[];
  for(const o of obstacles){
    const group=villageGroup(o);
    const piece={x:o.x,z:o.z-6,r:o.radius,group,name:group??o.kind};
    (group?moving:fixed).push(piece);
  }
  for(const [key,[x,z]] of Object.entries(houses)){
    const d=Math.hypot(x,z);
    if(d<3)return key+'宅が広場に近すぎます';
    if(fixtures.some(([u,v,r])=>Math.hypot(x-u,z-v)<1+r) ||
       sites.some(([u,v])=>Math.hypot(x-u,z-v)<1))return key+'宅が設備か採取場所に近すぎます';
    for(const p of [...fixed,...moving]){
      const dx=p.x-x,dz=p.z-z;
      if(p.group!==key && Math.hypot(dx,dz)<.82+p.r)return key+'宅と '+p.name+' が重なっています';
      // Cylindrical wall radius .82, doorway half-width .2275 from huts.js.
      const along=Math.max(0,Math.min(.82+.2275,-(dx*x+dz*z)/d));
      if(Math.hypot(dx+along*x/d,dz+along*z/d)<.2275+p.r)return key+'宅の玄関を '+p.name+' が塞いでいます';
    }
  }
  for(const p of moving){
    if(sites.some(([x,z])=>Math.hypot(p.x-x,p.z-z)<p.r))return p.name+' と採取場所が重なっています';
    for(const q of fixed){
      if(p.group!==q.group && Math.hypot(p.x-q.x,p.z-q.z)<p.r+q.r)return p.name+' と '+q.name+' が重なっています';
    }
    fixed.push(p);
  }
  return null;
}

if(typeof module!=='undefined')module.exports={villageLayout,villageSites,villageConflict,relocateVillage,villageGroup};
