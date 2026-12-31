// Village scenery. The animation clock is visual only; neither the fire nor
// the workshop contains or mutates a simulated food item.
function buildProps(T, kit) {
  const {scene, group, mesh, box, ball, cyl, beam, rand} = kit;
  const turn = Math.PI * 2;
  const wood = 0x905532, bark = 0x714025, sapwood = 0xeab575, rope = 0xd8a665;
  const pick = colors => colors[Math.floor(rand() * colors.length)];
  const timbers = [0x9c5d37, 0xb36f41, 0xa96539, 0xbd7e4a];
  const granite = [0x96837a, 0x827577, 0xb4a096, 0x9f9183, 0x807067];
  const circle = (parent, color, x, y, z, radius, tube) => {
    const ring = mesh(parent, new T.TorusGeometry(radius, tube, 5, 16), color, x, y, z);
    ring.rotation.x = Math.PI / 2;
    return ring;
  };
  const profile = (parent, color, points) =>
    mesh(parent, new T.LatheGeometry(points.map(([r, y]) => new T.Vector2(r, y)), 16), color);
  const stem = (parent, x, z, height, radius) => {
    const post=cyl(parent, pick(timbers), x, height / 2, z, radius * .94, radius, height, 9);
    cyl(parent, sapwood, x, height + .003, z, radius * .78, radius * .78, .01, 9);
    return post;
  };
  function tie(parent, x, y, z, radius) {
    for (const dy of [-.027, .027])
      circle(parent, rope, x, y + dy, z, radius, .027).rotation.z = dy * 3;
  }

  // Shared radial alpha for small luminous and translucent particles.
  const pixels = new Uint8Array(64 * 64 * 4);
  for (let i = 0; i < 64 * 64; i++) {
    const r = Math.hypot(i % 64 - 31.5, Math.floor(i / 64) - 31.5) / 32;
    pixels.set([255, 255, 255, 255 * Math.pow(Math.max(0, 1 - r * r), 3)], i * 4);
  }
  const haze = new T.DataTexture(pixels, 64, 64);
  haze.magFilter = T.LinearFilter;
  haze.needsUpdate = true;
  function puff(parent, color, size, opacity, additive) {
    const sprite = new T.Sprite(new T.SpriteMaterial({
      map: haze, color, opacity, depthWrite: false, toneMapped: false,
      blending: additive ? T.AdditiveBlending : T.NormalBlending
    }));
    sprite.userData.keep = true;
    sprite.scale.setScalar(size);
    parent.add(sprite);
    return sprite;
  }
  const unlit = color => new T.MeshBasicMaterial({color, toneMapped: false});
  function pebble(parent, x, y, z, width, height, depth) {
    const rock = mesh(parent, new T.DodecahedronGeometry(1, 1), pick(granite), x, y, z);
    rock.scale.set(width, height, depth);
    rock.rotation.set(rand() * .32, rand() * turn, rand() * .3);
    return rock;
  }
  function logSeat(x, z, rotation) {
    const seat = group(scene, x, .245, z);
    seat.rotation.y = rotation;
    const timber=beam(seat, wood, [-.82,0,0], [.82,0,0], .25, 14);
    kit.onObstacle?.('log',timber);
    for (const side of [-1, 1]) {
      beam(seat, sapwood, [side*.82,0,0], [side*.832,0,0], .215, 14);
      for (const r of [.052, .118, .17])
        circle(seat, 0xb77947, side*.832, .008, -.007, r, .009).rotation.set(0, Math.PI/2, 0);
    }
    for (let i = 0; i < 15; i++) {
      const a = i*turn/15;
      const y = Math.cos(a)*.239, z = Math.sin(a)*.239;
      beam(seat, pick(timbers), [-.79+rand()*.1,y,z], [.76+rand()*.06,y,z], .023, 5);
    }
  }

  // The fish and the split ends of the skewers tilt together.
  function skewer(parent, side) {
    if(kit.stockDriven)return;
    const pole = group(parent, .79*side, .05, -.08);
    pole.rotation.z = side * .195;
    beam(pole, 0x62361d, [0,0,0], [0,1.55,0], .031);
    const fish = group(pole, 0, 1.1, 0);
    fish.rotation.y = side * .26;
    ball(fish, 0xa8b9b6, 0,0,0, .122,.315,.092);
    ball(fish, 0x57727c, side*.055,.007,-.006, .087,.282,.084);
    ball(fish, 0xffebc1, -side*.066,-.008,.024, .067,.258,.056);
    for (let i = -1; i <= 1; i++)
      ball(fish, 0xc57945, -.016*side, -.04+i*.078,.089, .058,.014,.008).rotation.z = side*.47;
    for (const direction of [-1,1]) {
      ball(fish, 0x67818c, direction*.047,-.302,0,.046,.105,.024).rotation.z = direction*.59;
      ball(fish, 0x2e2826, .016*side,.193,.066*direction, .029,.03,.022);
    }
    ball(fish, 0xfbf2d4, 0,.204,.086,.009,.009,.006);
  }
  const hearth = group(scene);
  const firebed=cyl(hearth, 0x584037, 0,.028,0,.91,.94,.06,24);
  for (let i = 0; i < 13; i++) {
    const angle = turn * i / 13, radius = .872 + rand()*.035;
    const stone = pebble(hearth, radius*Math.sin(angle), .112, radius*Math.cos(angle),
      .238+rand()*.036,.174+rand()*.065,.167+rand()*.04);
    stone.rotation.y = angle;
  }
  const coal = unlit(0xff7337);
  for (let i = 0; i < 18; i++) {
    const a = turn*i/18, r = .25 + rand()*.34;
    const cinder = ball(hearth, i%3 === 0 ? bark : coal, r*Math.sin(a),.114,r*Math.cos(a),.09,.065,.07);
    if (cinder.material === coal) {
      cinder.userData.keep = true;
      cinder.castShadow = false;
    }
  }
  for (let j = 0; j < 7; j++) {
    const a = turn*j/7;
    const end = [.64*Math.sin(a), .182, .64*Math.cos(a)];
    beam(hearth, 0x562d22, end, [-end[0]*.07,.47,-end[2]*.07], .102);
    beam(hearth, 0xad5d36, end, [end[0]*1.03,.177,end[2]*1.03], .083);
  }
  // Only the hearth and firewood are solid. Flames, smoke and sparks animate.
  kit.onObstacle?.('fire',firebed,{wood:hearth});
  skewer(hearth, -1);
  skewer(hearth, 1);
  logSeat(...kit.sites.seat1, -.33);
  logSeat(...kit.sites.seat2, -1.24);

  const fire = group(hearth,0,.26,0);
  fire.userData.keep = true;
  const glow = puff(fire, 0xff7c19, 2.34,.45,true);
  glow.position.set(0,.42,.25);
  const tongues = [];
  for (let i = 0; i < 8; i++) {
    const a = turn*i/7;
    const tongue = group(fire, i ? Math.sin(a)*.22 : 0, i ? 0 : .22, i ? Math.cos(a)*.22 : 0);
    const width = i ? .15 : .22;
    const flame = profile(tongue, unlit(i%2 ? 0xff7819 : 0xffad13),
      [[0,0],[width,.14],[width*.94,.34],[width*.49,.62],[0,1]]);
    // A bent tip makes the silhouette read at the normal zoom level.
    const verts = flame.geometry.attributes.position;
    for (let j=0; j<verts.count;j++) verts.setX(j,verts.getX(j)+.14*verts.getY(j)**3);
    ball(tongue, unlit(i%2 ? 0xffdc47 : 0xfff5a1),0,.25,.066,width*.86,.31,width*.88);
    tongues.push(tongue);
  }
  fire.traverse(obj => { obj.castShadow = obj.receiveShadow = false; });
  const sparks = Array.from({length: 11}, (_, i) => {
    const spark = ball(fire, unlit(i%2 ? 0xffda5d : 0xffa229), 0,0,0,.022,.039,.022);
    spark.castShadow = spark.receiveShadow = false;
    return spark;
  });
  const sparkShape = sparks[0].scale.clone();
  const smoke = Array.from({length: 8}, () => puff(fire, 0xfff5e2, .5,.11,false));

  // Cross bracing on each face, a lash at each joint, and a pennant sewn
  // from staggered triangles. The free corner flutters in the sea breeze.
  const tower = group(scene,kit.sites.tower[0],0,kit.sites.tower[1]);
  const towerDeck = 2.23;
  for (let i = 0; i < 4; i++) {
    const frame = group(tower);
    frame.rotation.y = turn*i/4;
    beam(frame, wood, [.675,0,.675],[.54,towerDeck,.54], .102,10);
    beam(frame, bark, [-.63,.69,.63],[.63,.69,.63], .068);
    beam(frame, pick(timbers), [-.58,.71,.628],[.53,2.13,.55], .073);
    beam(frame, pick(timbers), [.58,.71,.698],[-.54,2.13,.63], .07);
    beam(frame, bark, [-.69,2.13,.59],[.69,2.13,.59], .093);
    for (const y of [.695,2.117]) tie(frame,.675-.06*y,y,.675-.06*y,.119);
    const railing = group(frame,0,towerDeck,0);
    for (const x of [.65,0]) stem(railing,x,.65,.54,.046);
    beam(railing,wood,[-.705,.426,.65],[.7,.426,.65],.05);
    tie(railing,.65,.43,.65,.059);
  }
  for (let i=-3; i<=3; i++) box(tower,pick(timbers),i*.211,towerDeck,0,.203,.126,1.57);
  stem(tower,.09,-.24,3.93,.057);
  for (const y of [3.16,3.81]) tie(tower,.09,y,-.24,.073);
  kit.onObstacle?.('tower',tower);
  const flag = group(tower,.13,3.8,-.24);
  flag.userData.keep = true;
  const pennant = new T.BufferGeometry(), cloth = [], dye = [];
  function triangle(color, ...points) {
    for (const point of points) {
      cloth.push(...point);
      dye.push(...new T.Color(color).toArray());
    }
  }
  for (let i=0; i<4; i++) {
    const point = (u,k) => [1.38*u, -.23*u-.64*(1-u)*k, 0];
    const a=i/4, b=(i+1)/4;
    triangle(0x435d84,point(a,0),point(b,0),point(a,1));
    triangle(0xffedc0,point(a,1),point(b,1),point(b,0));
  }
  pennant.setAttribute("position",new T.Float32BufferAttribute(cloth,3));
  pennant.setAttribute("color",new T.Float32BufferAttribute(dye,3));
  const clothMesh = mesh(flag,pennant,new T.MeshBasicMaterial({vertexColors:true,side:T.DoubleSide}),0,0,0);
  clothMesh.castShadow = false;

  function pot(parent,x,y,z,scale,color) {
    const clay = group(parent,x,y,z);
    clay.scale.setScalar(scale);
    profile(clay,color,[[0,0],[.162,0],[.228,.12],[.207,.245],[.155,.305],
      [.18,.353],[.14,.353],[.132,.315],[.16,.22],[0,.19]]);
    circle(clay,0xd48358,0,.347,0,.166,.025);
    cyl(clay,0x683b2d,0,.235,0,.151,.153,.02);
    circle(clay,0xf1c38f,0,.19,0,.219,.011);
  }
  const bench = group(scene,kit.sites.workshop[0],0,kit.sites.workshop[1]);
  for (const side of [-1,1]) {
    for (const x of [-1.01,.67]) {
      const post=stem(bench,x,.57*side,2.075,.073);
      kit.onObstacle?.('workshop',post);
      tie(bench,x,1.92,.57*side,.082);
    }
    beam(bench,bark,[-1.25,1.98,side*.57],[1.14,1.98,side*.57],.069);
    beam(bench,wood,[side*1.082,2,-.727],[side*1.082,2,.727],.064);
  }
  for (let i = 0; i < 19; i++) {
    const x = -1.15+i*.125, d=.713+rand()*.052;
    beam(bench,pick([0xdfac6d,0xd79853,0xebc485,0xce9157]),[x,2.055,-d],[x,2.055,d],.067);
  }
  for (let i = 0; i < 7; i++) {
    const z = -.61 + i*.202;
    beam(bench,i%2 ? 0xc58a49 : rope,[-1.2,2.12,z],[1.15,2.12,z],.024,6);
  }
  function table(x,z,len) {
    for (const side of [-1,1])
      for (const edge of [-1,1])
        stem(bench,x+side*(len*.5-.103),z+edge*.23,.59,.06);
    const boards=[];
    for (let k=-1; k<=1; k++)
      boards.push(box(bench,pick(timbers),x,.58,z+k*.23,len,.115,.226));
    kit.onObstacle?.('table',boards[1],{boards});
  }
  table(-.51,.1,1.45);
  table(.67,1.05,1.42);
  pot(bench,-.94,.64,.08,1.19,0xb45e3d);
  pot(bench,-.45,.64,-.011,.82,0x855544);
  pot(bench,-.17,.64,.26,.68,0xde9559);
  pot(bench,-1.32,0,.62,1.49,0xb5653f);
  cyl(bench,bark,.996,.68,1.052,.26,.27,.09);
  pot(bench,.996,.726,1.052,.97,0xc6724d);
  box(bench,0xffdfb8,.352,.65,1.052,.38,.021,.697);
  box(bench,0xffdfb8,.352,.472,1.405,.38,.38,.023);
  for (const y of [.323,.39,.535]) box(bench,0xb6513d,.352,y,1.419,.38,.029,.009);
  for (let j=0;j<3;j++)
    box(bench,0xc85538,.232+.12*j,.465,1.419,.072,.072,.01).rotation.z = Math.PI*.25;

  // The stone guardian's face is pitched up towards the player.
  const shrine = group(scene,kit.sites.statue[0],0,kit.sites.statue[1]);
  shrine.rotation.y = .46;
  for (let i=0; i<8; i++) {
    const angle = turn*i/8;
    pebble(shrine,.515*Math.cos(angle),.12,.446*Math.sin(angle),.25,.2,.227);
  }
  const pedestal=cyl(shrine,0x98917f,0,.245,0,.51,.61,.265);
  ball(shrine,0xa39c8d,0,.752,0,.373,.585,.298);
  cyl(shrine,0xba3c2c,0,.987,0,.309,.391,.26);
  ball(shrine,0xdf5841,0,.965,.266,.26,.137,.134);
  for (const s of [-1,1])
    ball(shrine,0xb6ae9f,.102*s,.75,.316,.094,.19,.093).rotation.z = s*.3;
  const head = group(shrine,0,1.385,0);
  head.rotation.x = -.34;
  ball(head,0xbeb7a8,0,0,0,.507,.475,.457);
  for (const side of [-1,1]) {
    const eye = .19*side;
    ball(head,0xce8e70,side*.27,-.05,.379,.061,.028,.019);
    for (const s of [-1,1])
      beam(head,0x483833,[eye,.089,.43],[eye+.077*s,.038,.426-.035*side*s],.018);
  }
  for (let j=-3;j<3;j++) {
    const lip = i => [i*.03,-.11+.005*i*i,.447];
    beam(head,0x483833,lip(j),lip(j+1),.014);
  }
  kit.onObstacle?.('statue',pedestal,{head});
  const blueGem = group(shrine,.417,.435,.353);
  blueGem.userData.keep = true;
  mesh(blueGem,new T.IcosahedronGeometry(.117),unlit(0x45ceff),0,0,0);
  ball(blueGem,unlit(0xfcffff),.016,.053,.084,.04,.048,.027);
  puff(blueGem,0x33c8ff,.82,.85,true);

  function shell(x,z,size,rotation) {
    if(kit.stockDriven)return;
    const whorl=group(scene,x,size*.088,z);
    whorl.rotation.y=rotation;
    whorl.scale.setScalar(size);
    for (let j=0; j<6; j++) {
      const r=.125-j*.016;
      ball(whorl,j%2 ? 0xffebc5 : 0xfff9e0,j*.054-.14,0,0,.098-j*.009,r,r);
    }
    // Inlaid spiral, visible from above.
    const spiral = u => {
      const angle=turn*u*1.6;
      return [-.147+Math.cos(angle)*.096*u,.12-.034*u*u,Math.sin(angle)*.097*u];
    };
    for (let j=0;j<18;j++) beam(whorl,0xdd9465,spiral(j/18),spiral((j+1)/18),.009,5);
  }
  shell(8.6,1.6,1.32,-.53);
  shell(8.29,1.33,.86,.69);
  shell(8.19,1.83,1.08,.07);
  shell(7.78,1.63,.75,-.82);
  shell(8.8,1.95,.59,-.29);

  return function updateProps(t) {
    glow.material.opacity=.48+.06*Math.sin(9*t)+.025*Math.sin(15*t);
    tongues.forEach((tongue,i) => {
      const phase=t*6+i*1.67;
      tongue.scale.y=(i ? .59 : .97)+.11*Math.sin(phase)+.085*Math.cos(phase*1.84);
      tongue.rotation.z=.16*Math.sin(phase*.82)+.14*Math.sin(i*turn/7);
      tongue.rotation.y=.7*Math.cos(i*2.41+t*.91);
    });
    sparks.forEach((spark,i) => {
      const u=(t*(.64+.056*(i%5))+i*.389)%1;
      spark.scale.copy(sparkShape).multiplyScalar(.05+1.35*Math.sin(Math.PI*u));
      spark.position.set(.24*Math.sin(i*5+u*5)+.27*u,.34+u*1.3,.19*Math.cos(i+u*3));
    });
    smoke.forEach((sprite,i) => {
      const u=(t*.39+i/8)%1;
      sprite.position.set(.4*u+.09*Math.sin(9*u+t*1.8),.72+u*2.29,-.08-u*.18);
      sprite.scale.setScalar(.43+u*.91);
      sprite.material.opacity=.145*Math.sin(Math.PI*u);
    });
    const points=pennant.attributes.position;
    for (let i=0; i<points.count;i++) {
      const x=points.getX(i);
      points.setZ(i,x*.14*Math.sin(4.3*x-3.8*t));
      points.setY(i,cloth[3*i+1]+x*.079*Math.sin(3*x-3.8*t));
    }
    points.needsUpdate=true;
  };
}
