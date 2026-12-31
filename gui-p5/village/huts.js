// Only the local obstacle trial faces each entrance towards the LW camp.
// House-local half spaces shared with the RGB-D mesh export. A point in
// the front opening has non-negative distance to all four planes.
function villageDoorPlanes(T,halfWidth){
  return [[0,0,1,-1],[0,-1,0,1.45],[-1,0,0,halfWidth],[1,0,0,halfWidth]]
    .map(([x,y,z,d])=>new T.Plane(new T.Vector3(x,y,z),d));
}
function buildHuts(T, kit, homes, lwDoors=false) {
  const {scene, group, mesh, box, beam, rand} = kit;
  const cyl = (parent, color, top, bottom, y, height, segments) =>
    kit.cyl(parent, color, 0, y, 0, top, bottom, height, segments);
  const pi = Math.PI, turn = 2 * pi;
  const honey = 0xaf6840, wood = 0x865037, bark = 0x613829;
  const glass = new T.MeshBasicMaterial({color:0xffd579});
  const straw = 0xedba6d, thread = 0xffe0a1, dark = 0x44282a;
  const pick = values => values[Math.floor(rand() * values.length)];
  const polar = (r, y, a) => [r * Math.sin(a), y, r * Math.cos(a)];
  const hoop = (parent, color, r, y, tube, segments = 28) => {
    const m = mesh(parent, new T.TorusGeometry(r, tube, 5, segments), color, 0, y, 0);
    m.rotation.x = pi / 2;
  };
  function tangent(parent, radius, angle, height = 0) {
    const g = group(parent, ...polar(radius, height, angle));
    g.rotation.y = angle;
    return g;
  }

  // Packed triangles for many narrow blades or stitches of the same dye.
  function strips(parent) {
    const colors = new Map();
    function quad(color, a, b, c, d) {
      if (!colors.has(color)) colors.set(color, []);
      colors.get(color).push(...a, ...b, ...c, ...a, ...c, ...d);
    }
    function finish() {
      for (const [color, positions] of colors) {
        const geometry = new T.BufferGeometry();
        geometry.setAttribute("position", new T.Float32BufferAttribute(positions, 3));
        geometry.computeVertexNormals();
        mesh(parent, geometry, color);
      }
    }
    return {quad, finish};
  }

  // Laid in three overlapping courses. Each bundle has a different length,
  // a fluted surface, a shaded upper edge, and a few longer loose fibres.
  function thatch(hut, radius, cap, y, rise, bundles) {
    const {quad, finish} = strips(hut);
    const colors = [0xd99649, 0xe6a950, 0xe8ad59, 0xefb460, 0xf2bc6a, 0xe2a34e];
    const steps = bundles * 5, phase = rand() * turn;
    const lengths = Array.from({length: bundles}, () => (rand() - .5) * .056);
    function section(i) {
      const a = phase + turn * i / steps;
      const flute = Math.sin(pi * (i % 5) / 5);
      const tilt = .032 * Math.sin(5 * a + phase) + .015 * Math.cos(9 * a);
      const loose = lengths[Math.floor(i / 5)] + .025 * flute + rand() * .024;
      const r = radius + loose + tilt;
      const lip = y + .55 * tilt - .46 * loose;
      return [
        polar(radius - .32, y + .04, a), polar(r - .035, lip - .065, a),
        polar(r, lip, a), polar(r - .08, lip + .068, a),
        polar(.60 * radius + .40 * cap + .028 * flute, y + .46 * rise + tilt * .3, a),
        polar(cap + .025 * flute, y + rise, a)
      ];
    }
    const sections = Array.from({length:steps}, (_, i) => section(i));
    for (let i = 0; i < steps; i++) {
      const left = sections[i], right = sections[(i + 1) % steps];
      const shade = i % 5 === 0 ? 0xd18b3d : pick(colors);
      const layers = [0x865031, 0xb97435, pick([straw,0xf3c476,0xe6a24d]), shade, shade];
      layers.forEach((color, k) => quad(color, left[k], right[k], right[k+1], left[k+1]));
      if (i % 3 === 0) {
        const a = phase + turn * (i + .2) / steps;
        const w = .011 / radius;
        const base = y - .095 - rand() * .05;
        quad(0xd89843, polar(radius+.016, base, a-w), polar(radius+.016, base, a+w),
          polar(radius-.09, y+.068, a+w), polar(radius-.09, y+.068, a-w));
      }
    }
    finish();
  }

  // A repeated chevron with a contrasting seed in each valley, wrapped on
  // the dyed apron of the eaves. Also used at pottery scale.
  function braid(parent, r, y, h, repeats, color, diamonds) {
    const {quad, finish} = strips(parent);
    const period = turn / repeats;
    function stitch(a, b, low, high, width) {
      quad(color, polar(r, low-width, a), polar(r, high-width, b),
        polar(r, high+width, b), polar(r, low+width, a));
    }
    for (let n = 0; n < repeats; n++) {
      const a = n * period;
      for (let side = 0; side < 2; side++) {
        const b = a + period * side / 2;
        const sign = side ? -1 : 1;
        stitch(b, b+period/2, y-sign*h, y+sign*h, h*.20);
        if (diamonds) stitch(b, b+period/2, y+sign*h, y-sign*h, h*.20);
      }
      if (!diamonds) {
        const high = y + h * .36, span = period * .064;
        quad(color, polar(r, high, a-span), polar(r, high-h*.34, a),
          polar(r, high, a+span), polar(r, high+h*.34, a));
      }
    }
    finish();
  }

  function roof(hut, dye, index) {
    cyl(hut, bark, 1.94, 1.58, 1.49, .11, 44);
    cyl(hut, dye, 1.971, 1.971, 1.675, .35, 80);
    hoop(hut, 0xeabc76, 1.96, 1.515, .027, 64);
    braid(hut, 1.99, 1.655, .096, 24, thread, index % 2 === 0);
    thatch(hut, 2.12, 1.32, 1.88, .51, 44);
    thatch(hut, 1.59, .77, 2.29, .50, 33);
    thatch(hut, 1.04, .24, 2.67, .45, 23);
    cyl(hut, wood, .39, .46, 3.055, .10, 20);
    hoop(hut, honey, .42, 3.09, .055);
    hoop(hut, 0xc68c4e, .407, 3.166, .043);
    for (let i = 0; i < 7; i++) {
      const a = turn * i / 7 + index;
      const r = .40 + rand() * .105, y = 3.31 + rand() * .17;
      beam(hut, pick([honey,wood,0x985630]), polar(.17, 2.99, a), polar(r, y, a), .079, 7);
      beam(hut, straw, polar(r, y, a), polar(r+.012, y+.017, a), .073, 7);
    }
  }

  function doorway(hut) {
    const door = group(hut, 0, 0, 1.585);
    const arch = (color, radius, tube, y, depth) =>
      mesh(door, new T.TorusGeometry(radius, tube, 8, 22, pi), color, 0, y, depth);
    const opening=box(door, dark, 0, .49, 0, .91, .84, .22);
    cyl(door, dark, .47, .47, .91, .17, 24).rotation.x = pi/2;
    for (let i = -3; i <= 3; i++) {
      const x = i * .122;
      const h = .73 + Math.sqrt(.433 ** 2 - (Math.abs(x)+.025) ** 2);
      box(door, pick([wood,0x995c35,0x9d603a,0x8d512c]), x, .16+h/2, .108, .115, h, .061);
    }
    for (const sign of [-1,1]) {
      cyl(door, honey, .104, .117, .515, .795, 9).position.x = sign*.483;
      box(door, 0xb07446, sign*.483, .53, .101, .168, .78, .15);
    }
    arch(0xb47442, .489, .11, .90, .088);
    arch(0xd0975c, .523, .022, .90, .192);
    box(door, bark, 0, 1.395, .169, .042, .176, .047);
    kit.cyl(door, dark, .263, .7, .169, .047, .047, .05, 10).rotation.x = pi / 2;
    const grip = mesh(door, new T.TorusGeometry(.076,.025,6,16), 0x4d3730, .263,.649,.205);
    grip.rotation.x = -.2;
    mesh(door, new T.IcosahedronGeometry(1,0), 0xc9965f,.263,.726,.182).scale.set(.045,.044,.048);
    for (const [y,z,w,h,shade] of [[.093,.24,.57,.102,0xa3866c],[.035,.53,.67,.076,0xc2aa84]]) {
      const step = cyl(door, shade, 1, 1.04, y, h*2, 8);
      step.position.z = z;
      step.scale.set(w,1,.255);
    }
    return opening;
  }

  function walls(hut, side, owner) {
    const wall=cyl(hut, 0xf5d49e, 1.57, 1.64, .78, 1.54, 40);
    cyl(hut, 0xd09a6b, 1.638, 1.65, .164, .285, 40);
    for (let i = 0; i < 28; i++) {
      const p = polar(1.61,.105,i*turn/28);
      const rock = mesh(hut, new T.IcosahedronGeometry(1,0),
        pick([0xad9074,0x857766,0xa99783,0x937963]), ...p);
      rock.scale.set(.25,.15+rand()*.08,.18);
      rock.rotation.y = i*turn/28;
    }
    for (let i = 0; i < 8; i++) {
      const angle = (i+.5)*turn/8;
      beam(hut, wood, polar(1.636,.11,angle), polar(1.596,1.5,angle), .087);
      beam(hut, honey, polar(1.6,1.43,angle), polar(1.9,1.55,angle), .061);
    }
    for (const angle of [side*pi/4,-side*3*pi/4,side*3*pi/4]) {
      const w = tangent(hut,1.602,angle,.836);
      const pane=cyl(w,glass,.223,.223,0,.084,22);
      pane.rotation.x=pi/2;
      pane.userData.keep=true;
      pane.userData.homeWindow=owner;
      pane.castShadow=false;
      pane.position.z=.009;
      mesh(w, new T.TorusGeometry(.233,.047,6,24), bark, 0,0,.037);
      box(w,wood,0,0,.059,.46,.046,.042);
      box(w,bark,0,0,.059,.046,.46,.045);
    }
    const opening=doorway(hut);
    hut.userData.halfDoor=opening.scale.x/2;
    kit.onObstacle?.('house',wall,{owner,opening});
  }

  function jar(parent, x, z, size, color) {
    const pot = group(parent,x,0,z);
    pot.scale.setScalar(size);
    const rim = [[.18,0],[.29,.09],[.37,.28],[.37,.48],[.33,.565],[.197,.655],[.193,.74],[.22,.76]];
    mesh(pot, new T.LatheGeometry(rim.map(([r,y])=>new T.Vector2(r,y)),22), color);
    hoop(pot,color,.217,.764,.032);
    cyl(pot,0x562c24,.198,.19,.747,.016,24);
    for (const y of [.28,.485]) hoop(pot,thread,.37,y,.012);
    braid(pot,.393,.382,.060,9,thread,false);
    kit.onObstacle?.('jar',pot);
  }

  function logs(parent) {
    const woodpile=group(parent,-1.35,0,1.58);
    woodpile.rotation.y=.22;
    for(const side of [-1,1]) beam(woodpile,bark,[side*.543,0,.26],[side*.569,.741,.26],.052);
    for(let row=0;row<3;row++) {
      for(let i=0;i<4-row;i++) {
        const x=(i-(3-row)/2)*.24, y=.124+row*.212, length=.357+rand()*.117;
        beam(woodpile,pick([bark,wood,0x905735]),[x,y,-.38],[x,y,length],.127,9);
        beam(woodpile,straw,[x,y,length],[x,y,length+.014],.102,9);
        beam(woodpile,0xce8a4a,[x,y,length+.012],[x,y,length+.019],.046,8);
      }
    }
    const stump=group(parent,-.875,0,2.16);
    cyl(stump,wood,.208,.27,.189,.37,10);
    cyl(stump,straw,.191,.191,.379,.016,10);
    hoop(stump,0xbc793d,.133,.39,.009,15);
    kit.onObstacle?.('woodpile',woodpile);
    kit.onObstacle?.('stump',stump);
  }

  function laundry(parent) {
    const line=group(parent,2.29,0,.883);
    line.rotation.y=.22;
    for (const x of [-1.03,1.03]) {
      beam(line,wood,[x,0,0],[x*1.03,1.36,.026],.052);
      for (const y of [1.114,1.158,1.20]) hoop(tangent(line,Math.abs(x)*1.025,Math.sign(x)*pi/2),straw,.065,y,.018,10);
    }
    beam(line,honey,[-1.15,1.21,0],[1.15,1.21,0],.037);
    for(let k=0;k<3;k++) {
      const cloth=group(line,(k-1)*.63,1.205,0);
      const {quad,finish}=strips(cloth);
      const p=(s,t)=>[s*.543+.049*t*t,-t*(k===1 ? .685 : .80),.115*t*t+.034*Math.sin(10*s+1.5*t)];
      for(let i=0;i<10;i++) {
        const s=i*.1-.5, e=s+.1;
        for(let j=0;j<8;j++) {
          const a=j/8,b=a+.125;
          const color=j===6?0xffefc3:[0x3b7698,0x1e4e78,0x658cb0][k];
          quad(color,p(s,b),p(e,b),p(e,a),p(s,a));
        }
      }
      finish();
      for(const x of [-.202,.202]) box(cloth,straw,x,0,.018,.036,.156,.093);
      const sprig=group(cloth,.01,-.327,.114);
      beam(sprig,thread,[0,-.144,0],[0,.15,0],.012,5);
      for(const side of [-1,1]) for(const y of [-.093,.013]) {
        beam(sprig,thread,[0,y,0],[side*.1,y+.085,0],.013,5);
      }
    }
    kit.onObstacle?.('laundry',line);
  }

  function basket(parent,x,z,size,color,handle) {
    const base=group(parent,x,0,z);
    base.scale.setScalar(size);
    const r=y=>.30+.17*y;
    cyl(base,0xa86530,r(.47),r(0),.235,.47,24);
    cyl(base,0x764929,.351,.346,.469,.007,24);
    for(let k=0;k<8;k++) {
      const y=.03+k*.061;
      hoop(base,k===4||k===5?color:k%2?0xdf9c55:0xf8c16b,r(y),y,.032,24);
    }
    for(let i=0;i<14;i++) {
      const a=turn*i/14;
      beam(base,0xe9b373,polar(r(0)+.024,0,a),polar(r(.47)+.024,.47,a),.014,5);
    }
    if(handle) {
      mesh(base,new T.TorusGeometry(.376,.037,6,22,pi),0xc9904a,0,.468,0);
    }
    kit.onObstacle?.('basket',base);
  }

  for (const [index, home] of homes.entries()) {
    const hut = group(scene,home.x,0,home.z);
    const side = home.x < 0 ? -1 : 1;
    hut.rotation.y = lwDoors ? Math.atan2(-home.x,-home.z) : -side*(home.z<0 ? .309 : .37);
    walls(hut,side,home.id);
    roof(hut,home.color,index);
    if (home.id === "A") {
      jar(hut,1.57,1.378,1.16,0xb54d38);
      jar(hut,.915,1.787,.88,0xb96040);
    } else if (home.id === "B") {
      logs(hut);
    } else if (home.id === "C") {
      laundry(hut);
    } else if (home.id === "D") {
      basket(hut,-1.55,1.54,1.12,0xc18346,true);
      basket(hut,-.945,1.95,.905,home.color,false);
    }
  }
}

// Called only by the overhead viewer, after baking. Reuse all three panes
// and give just the camera-facing one a soft glow. No scene lights or
// shadows, and no change to what the LW eyes or obstacle exporter see.
function makeHomeLights(T,kit,homes) {
  const panes=new Map(homes.map(home=>[home.id,[]]));
  kit.scene.traverse(node=>panes.get(node.userData.homeWindow)?.push(node));
  const dark=new T.MeshBasicMaterial({color:0x394250});
  const warm=new T.MeshBasicMaterial({color:0xffed91});
  const canvas=document.createElement('canvas');
  canvas.width=canvas.height=64;
  const ctx=canvas.getContext('2d');
  const gradient=ctx.createRadialGradient(32,32,0,32,32,32);
  gradient.addColorStop(0,'rgba(255,216,87,.68)');
  gradient.addColorStop(.4,'rgba(255,170,44,.40)');
  gradient.addColorStop(1,'rgba(255,147,25,0)');
  ctx.fillStyle=gradient;
  ctx.fillRect(0,0,64,64);
  const map=new T.CanvasTexture(canvas);
  map.colorSpace=T.SRGBColorSpace;
  const halo=new T.SpriteMaterial({map,blending:T.AdditiveBlending,depthWrite:false});
  const point=new T.Vector3();
  return homes.map(home=>{
    const windows=panes.get(home.id);
    const original=windows[0].material;
    // The camera looks from +Z. Use the actual rotated wall and window
    // transforms so edited layouts and historical entrances both work.
    const front=windows.reduce((a,b)=>
      b.getWorldPosition(point).z>a.getWorldPosition(point).z ? b : a);
    const glow=new T.Sprite(halo);
    // Mounted on the pane so the viewer's roof fade hides the glow too.
    glow.position.y=1.1;
    glow.scale.set(1.36/front.scale.x,1.36/front.scale.y,1);
    front.add(glow);
    let current;
    const control={
      get visible(){return current;},
      set visible(on){
        if(current===on)return;
        current=on;
        glow.visible=on===true;
        for(const pane of windows)pane.material=on==null ? original : on ? warm : dark;
      }
    };
    control.visible=false;
    return control;
  });
}
