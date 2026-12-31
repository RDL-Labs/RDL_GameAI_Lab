// The overhead viewer and the local eye experiment share one scene recipe.
// Camera placement, observer-only fading and DOM labels belong to each viewer.
function createVillageStage(T,renderer,onFlower,onObstacle,layout,stockDriven=false,crownBase) {
  const sites=villageSites(layout);
  const homes=[
    {id:'A',color:0x3970a3,fur:'クリーム',accent:'#b54430'},
    {id:'B',color:0x478453,fur:'すみ色',accent:'#5d546a'},
    {id:'C',color:0xd35339,fur:'薄茶',accent:'#477c50'},
    {id:'D',color:0x87539c,fur:'みかん色',accent:'#ad6825'}
  ].map(home=>({...home,x:sites[home.id][0],z:sites[home.id][1]}));
  renderer.outputColorSpace=T.SRGBColorSpace;
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=T.PCFSoftShadowMap;
  renderer.shadowMap.autoUpdate=false;
  const scene=new T.Scene();
  scene.background=new T.Color(0x43bfd1);
  const sky=new T.HemisphereLight(0xfff5df,0xe4b187,1.86);
  const sun=new T.DirectionalLight(0xffebbf,2.3);
  const fill=new T.DirectionalLight(0xfff3e0,.58);
  fill.position.set(4,6,9);
  sun.position.set(-9,14,-5);
  sun.castShadow=true;
  Object.assign(sun.shadow.camera,{left:-15,right:15,bottom:-15,top:15,near:.3,far:45});
  sun.shadow.mapSize.set(2048,2048);
  sun.shadow.bias=-.00035;
  sun.shadow.normalBias=.024;
  const ember=new T.PointLight(0xff8833,2.9,5,1.6);
  ember.position.set(0,.85,.46);
  scene.add(sky,sun,fill,ember);
  for(const light of [sky,sun,fill,ember])light.layers.enable(1);
  const kit=villageKit(T,scene,742);
  // The optional offline export samples static meshes before they are baked.
  // Retain the original door directions in all previous recordings.
  kit.onObstacle=onObstacle;
  // The live eye renderer supplies its own food from the current LW stock.
  kit.stockDriven=stockDriven;
  kit.crownBase=crownBase;
  kit.sites=sites;
  kit.customLayout=!!layout;
  const lwDoors=!!layout || !!onObstacle || (typeof villageOuting!=='undefined' && !!villageOuting.geometry_sha);
  const landscape=buildIsland(T,kit,homes,onFlower);
  const huts=kit.group(scene);
  buildHuts(T,{...kit,scene:huts},homes,lwDoors);
  const cabins=huts.children.map(h=>bakeVillage(T,h));
  const props=kit.group(scene);
  const updateProps=buildProps(T,{...kit,scene:props});
  bakeVillage(T,props);
  // Contact shadows move with the residents; the more expensive sun shadow
  // only needs to be rendered once for the static village.
  const smudge=document.createElement('canvas');
  smudge.width=smudge.height=128;
  const ctx=smudge.getContext('2d');
  const radial=ctx.createRadialGradient(64,64,3,64,64,63);
  radial.addColorStop(0,'#411c0de0');radial.addColorStop(.6,'#51331e60');radial.addColorStop(1,'#65432100');
  ctx.fillStyle=radial;ctx.fillRect(0,0,128,128);
  const shadowMap=new T.CanvasTexture(smudge);
  shadowMap.colorSpace=T.SRGBColorSpace;
  const shade=new T.MeshBasicMaterial({map:shadowMap,transparent:true,opacity:.69,depthWrite:false});
  const people=homes.map((home,i)=>{
    const actor=makeResident(T,kit,i);
    actor.root.traverse(n=>n.castShadow=false);
    const shadow=new T.Mesh(new T.PlaneGeometry(1.92,1.5),shade);
    shadow.rotation.x=-Math.PI/2;
    scene.add(shadow);
    return {...actor,shadow,home};
  });
  renderer.shadowMap.needsUpdate=true;
  scene.add(sun.target);
  return {scene,homes,sky,sun,fill,ember,kit,landscape,cabins,updateProps,shade,people};
}
