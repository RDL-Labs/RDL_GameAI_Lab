// Manual visitor for the viewer only. No LW actions, inventory, or collisions
// are sent back to the residents. All item counts refer to the input snapshot.
const villageStops=[
  {name:'木苺の小径',x:-23.6,z:10.5},
  {name:'ドングリの林',x:-60,z:-13},
  {name:'貝の浜',x:6,z:-44.9},
  {name:'東の草原',x:20,z:1.4},
  {name:'林の果樹',x:-31,z:17.6},
  {name:'村の広場',x:0,z:3.4}
];
const fieldNames={berry:'木苺',fruit:'果実',acorn:'ドングリ',shell:'貝'};
const siteColors={berry:'#ce3450',fruit:'#cf7929',acorn:'#6f4726',shell:'#387298'};

function visitorState(T,kit,homes,shade,scenery){
  const actor=makeResident(T,kit,4);
  actor.root.traverse(n=>n.castShadow=false);
  const shadow=new T.Mesh(new T.PlaneGeometry(1.95,1.56),shade);
  shadow.rotation.x=-Math.PI/2;
  const waypoint=new T.Mesh(new T.RingGeometry(.22,.30,28),
    new T.MeshBasicMaterial({color:0xfff8c4,side:T.DoubleSide}));
  waypoint.rotation.x=-Math.PI/2;
  kit.scene.add(shadow,waypoint);
  let active=false,goal=null,stop=0,pace=0;
  const keys=new Set();
  const position=actor.root.position;
  const barriers=homes.map(h=>[h.x,h.z,1.98]);
  const sites=kit.sites??villageSites();
  if(kit.customLayout)barriers.push([...sites.seat1,1.1],[...sites.seat2,1.1]);
  barriers.push([0,0,1.43],[...sites.tower,1.37],[...sites.workshop,1.48],[...sites.statue,.95],
    ...scenery.map(t=>[t.x,t.z,.46*t.s+.23]));
  function blocked(x,z) {
    const b=villageBounds;
    return x<b.west||x>b.east||z>b.south||z<Math.max(b.north,shoreAt(x)+.34)
      || barriers.some(([u,v,r])=>(x-u)**2+(z-v)**2<r*r);
  }
  function clear() {keys.clear();goal=null;waypoint.visible=false;pace=0;}
  function activate(value) {
    active=value;
    clear();
    actor.root.visible=shadow.visible=value;
  }
  function arrive(i){
    activate(true);
    stop=(i+villageStops.length)%villageStops.length;
    const {x,z}=villageStops[stop];
    position.set(x,0,z);
    actor.root.rotation.y=.32;
  }
  function location(){
    const {x,z}=position;
    let dist=4,near;
    for(const site of fieldSites){
      const d=Math.hypot(site[0]-x,site[1]-z);
      if(d<dist){dist=d;near=site;}
    }
    const here=villageStops.find(p=>Math.hypot(x-p.x,z-p.z)<6);
    const name=here?.name || (z<shoreAt(x)+5?'海岸':fieldCell(x,z)==='3'?'森の中':Math.hypot(x,z)<10?'村の広場':'草原');
    const info=near?fieldNames[near[2]]+'　初期 '+near[3]+' 個':'地面をタップ、または矢印キーで歩く';
    return [name,info,Math.round(Math.hypot(x,z)*5)];
  }
  function moveTo(x,z){
    goal={x,z};
    waypoint.position.set(x,.055,z);
    waypoint.visible=true;
  }
  const directions={ArrowLeft:[-1,0],KeyA:[-1,0],ArrowRight:[1,0],KeyD:[1,0],
    ArrowUp:[0,-1],KeyW:[0,-1],ArrowDown:[0,1],KeyS:[0,1]};
  function press(code){
    if(!active||!directions[code])return false;
    keys.add(code);goal=null;waypoint.visible=false;return true;
  }
  function update(time,dt) {
    if(!active)return;
    let dx=0,dz=0;
    if(goal){dx=goal.x-position.x;dz=goal.z-position.z;}
    for(const k of keys){dx+=directions[k][0];dz+=directions[k][1];}
    const length=Math.hypot(dx,dz);
    let distance=4.35*dt;
    if(goal)distance=Math.min(distance,length);
    if(dt>0)pace=0;
    if(length>.001&&distance>0){
      dx/=length;dz/=length;
      const count=Math.ceil(distance/.12), step=distance/count;
      actor.root.rotation.y=Math.atan2(dx,dz);
      for(let i=0;i<count;i++){
        const {x,z}=position,u=x+dx*step,v=z+dz*step;
        if(!blocked(u,v))position.set(u,0,v);
        else if(Math.abs(dx)>.01&&!blocked(u,z))position.x=u;
        else if(Math.abs(dz)>.01&&!blocked(x,v))position.z=v;
        else break;
        pace=1;
      }
    }
    if(goal && dt>0 && (pace===0 || Math.hypot(goal.x-position.x,goal.z-position.z)<.03)){
      goal=null;waypoint.visible=false;
    }
    shadow.position.set(position.x,.016,position.z);
    actor.animate(time,pace,pace?'walk':'idle',false);
  }
  activate(false);
  return {actor,position,activate,arrive,clear,moveTo,press,blocked,release:code=>keys.delete(code),
    update,location,get active(){return active;},get stop(){return stop;}};
}
