// Local +Z faces forward. Motions and costume details belong to the viewer
// only. In particular, props in the illustration never enter an LW inventory.
function makeResident(T, kit, index) {
  const {scene, group, mesh, ball, cyl, beam} = kit;
  const visitor = index === 4; // Optional walkaround avatar, outside the LW roster.
  const [coat, crown, paw, lining, scarf, brow] = [
    [0xffe8b9, 0xbb7141, 0x874625, 0xf6aa87, 0xc7382a, 0xba7042],
    [0x706171, 0x514454, 0x423744, 0xd59686, 0x517fac, 0xffedbe],
    [0xe5c49e, 0x887060, 0x684f44, 0xeaa287, 0x438463, 0xffedce],
    [0xf4a353, 0xc57632, 0x9d5727, 0xffbb92, 0x366699, 0xffedca],
    [0xa7e5ce, 0x328e80, 0x335f58, 0xffba91, 0xffbb16, 0x28594e]
  ][index];
  const root = group(scene);
  root.userData.keep = true; // Keep the pose hierarchy out of the static village mesh.
  const body = group(root);
  const head = group(body, 0, 1.055, .018);
  const ink = 0x301a1c;
  const css = color => '#' + color.toString(16).padStart(6, '0');

  // Paint directly on the model's UVs. All share the same proportions,
  // so a slight difference in coat pattern can be read without a name tag.
  function fabric(width, height, draw) {
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    draw(canvas.getContext('2d'));
    const map = new T.CanvasTexture(canvas);
    map.colorSpace = T.SRGBColorSpace;
    map.wrapS = T.RepeatWrapping;
    map.anisotropy = 4;
    return new T.MeshStandardMaterial({map, roughness: .9});
  }
  const fur = fabric(1024, 512, c => {
    function oval(x, y, w, h, color, tilt = 0) {
      c.fillStyle = color;
      c.beginPath();
      c.ellipse(x, y, w, h, tilt, 0, 2 * Math.PI);
      c.fill();
    }
    c.fillStyle = css(coat);
    c.fillRect(0, 0, 1024, 512);
    c.fillStyle = css(crown);
    c.beginPath();
    c.moveTo(0, 0);
    for (let x = 0; x <= 1024; x += 2) {
      const center = Math.exp(-Math.pow((x - 512) / 140, 2));
      const part = [115, 55, 72, 90, 84][index] * center;
      c.lineTo(x, 230 - part + 14 * Math.cos(x * Math.PI / 64) + 5 * Math.sin(x * Math.PI / 16));
    }
    c.lineTo(1024, 0);
    c.fill();
    if (index === 3) oval(512, 341, 84, 78, '#ffdb9f');
    if (index === 0) oval(685, 191, 42, 60, css(crown));
    if (visitor) {
      oval(512, 350, 113, 81, '#fff2cc');
      oval(512, 290, 42, 43, '#fff2cc');
    }
    for (const side of [-1, 1]) {
      const blush = index === 1 ? '#fa9d84' : '#df6c57';
      oval(512 + side * 107, 275, 20, 7, blush, side * .12);
      oval(512 + side * 101, 295, 15, 6, blush, side * .25);
      oval(512 + side * 204, 268, 28, 8, css(crown), side * .12);
      oval(512 + side * 204, 293, 24, 7, css(crown), side * .15);
    }
  });
  const skull = new T.SphereGeometry(1, 40, 28, -Math.PI / 2);
  const vertices = skull.attributes.position;
  for (let i = 0; i < vertices.count; i++) {
    const y = vertices.getY(i);
    vertices.setX(i, vertices.getX(i) * (1 - .16 * y));
  }
  skull.computeVertexNormals();
  mesh(head, skull, fur).scale.set(.56, .43, .455);

  const eyes = [], smiles = [], legs = [], feet = [], arms = [];
  const earOutline = new T.Shape();
  earOutline.moveTo(-.178, -.05);
  earOutline.quadraticCurveTo(-.115, .22, .003, .27);
  earOutline.quadraticCurveTo(.095, .29, .172, -.05);
  earOutline.quadraticCurveTo(.005, -.12, -.178, -.05);
  const earShape = new T.ExtrudeGeometry(earOutline, {
    depth: .055, bevelThickness: .048, bevelSize: .03, bevelSegments: 3, curveSegments: 8
  });
  function line(parent, color, points, radius) {
    const curve = new T.CatmullRomCurve3(points.map(p => new T.Vector3(...p)));
    return mesh(parent, new T.TubeGeometry(curve, 12, radius, 7, false), color);
  }
  for (const side of [-1, 1]) {
    const ear = group(head, side * .33, .251, -.045);
    ear.rotation.z = -side * .38;
    ear.rotation.y = side * .33;
    mesh(ear, earShape, index === 0 && side === 1 ? coat : crown);
    mesh(ear, earShape, lining, .002, .033, .077).scale.set(.6, .68, .45);

    const eye = group(head, side * .184, .012, .426);
    eye.rotation.y = side * .28;
    ball(eye, ink, 0, 0, 0, .056, .07, .032);
    ball(eye, 0xfff9e5, -.013, .027, .029, .014, .014, .008);
    eyes.push(eye);
    smiles.push(line(head, ink, [[side * .128, .004, .444],
      [side * .184, .05, .432], [side * .241, .004, .411]], .017));
    const arch = ball(head, brow, side * .195, .151, .387, .072, .025, .023);
    arch.rotation.order = 'YXZ';
    arch.rotation.y = side * .32;
    arch.rotation.x = -.35;
    arch.rotation.z = -side * .23;

    const hip = group(root, side * .137, .276, 0);
    legs.push(hip);
    ball(hip, coat, 0, -.083, 0, .091, .119, .094);
    feet.push(ball(hip, paw, 0, -.207, .037, .099, .072, .13));
    const arm = group(body, side * .252, .532, .012);
    arms.push(arm);
    ball(arm, coat, 0, -.142, 0, .092, .182, .094);
    ball(arm, paw, 0, -.261, 0, .094, .104, .094);
  }
  ball(head, ink, 0, -.041, .461, .028, .017, .015);
  const grin = line(head, ink, [[-.066,-.083,.448],[-.037,-.104,.447],
    [0,-.09,.451],[.037,-.104,.447],[.066,-.083,.448]], .01);
  const laugh = group(head, 0, -.129, .44);
  laugh.rotation.x = .33;
  ball(laugh, 0x632529, 0, 0, 0, .092, .075, .017);
  ball(laugh, 0xff8077, 0, -.035, .013, .055, .032, .01);

  const sprout = group(head, 0, .405, .045);
  for (const side of [-1, 1]) {
    const stem = group(sprout);
    stem.rotation.z = side * (side === 1 ? .82 : 1.1);
    stem.rotation.y = side * .16;
    const length = side === 1 ? .248 : .185;
    ball(stem, side === 1 ? 0x88b633 : 0xb6d43e, 0, length / 2, 0, .067, length / 2, .032);
    beam(stem, 0xd6dd68, [0,.02,.025], [0,length*.8,.027], .007, 5);
  }
  sprout.rotation.y = (index - 1.5) * .55;
  if (visitor) {
    const hat = group(head, 0, .345, .074);
    hat.rotation.z = -.085;
    ball(hat, 0xe8ab56, 0, 0, .059, .334, .038, .343);
    ball(hat, 0xffd787, 0, .017, 0, .262, .174, .254);
    cyl(hat, 0x875237, 0, .058, 0, .245, .268, .055, 24);
    ball(hat, scarf, 0, .067, .264, .043, .043, .018);
    sprout.position.set(.012, .512, .074);
    sprout.rotation.y = -.25;
  }

  const tunic = fabric(512, 128, c => {
    c.fillStyle = '#ffe7b3';
    c.fillRect(0,0,512,128);
    c.fillStyle = css(scarf);
    c.fillRect(0,82,512,34);
    c.fillRect(0,120,512,4);
    c.strokeStyle = '#fff2c9';
    c.lineWidth = 4;
    c.beginPath();
    c.moveTo(0,88);
    for (let i = 1; i <= 32; i++) c.lineTo(i*16, i%2 ? 109 : 88);
    c.stroke();
  });
  ball(body, coat, 0, .356, 0, .274, .253, .233);
  cyl(body, tunic, 0, .429, 0, .231, .334, .405, 28).scale.z = .90;
  const collar = mesh(body, new T.TorusGeometry(.254, .063, 8, 26), scarf, 0, .614, .014);
  collar.rotation.x = Math.PI / 2;
  collar.scale.y = .92;
  ball(body, scarf, .103, .581, .251, .076,.058,.062);
  const scarfEnd = ball(body, scarf, .159, .512, .246, .046,.092,.026);
  scarfEnd.rotation.z = .52;
  const tail = group(body, 0, .31, -.194);
  line(tail, coat, [[0,0,0],[-.12,.017,-.153],[-.241,.083,-.22],[-.269,.165,-.225]], .073);
  ball(tail, crown, -.269, .16, -.225, .079,.092,.076);

  if (visitor) {
    // Attach the pack and its rolled blanket to the same moving torso.
    const pack = group(body, 0, .442, -.331);
    ball(pack, 0x904e31, 0, 0, 0, .222, .204, .133);
    ball(pack, 0xc57b3f, 0, .051, -.065, .219, .122, .089);
    ball(pack, 0xffce53, 0, .005, -.152, .034, .034, .016);
    beam(pack, 0x5caeb1, [-.248,.17,0], [.248,.17,0], .073, 16);
    for (const side of [-1, 1]) {
      const x = side * .142;
      beam(pack, 0x774329, [x-.018,.17,0], [x+.018,.17,0], .078, 16);
      line(body, 0x875237, [[x,.468,-.327], [x*1.54,.574,-.117],
        [x*1.49,.569,.123], [x,.306,.232]], .021);
    }
  }

  // The fish and the basket's shell decoration belong to the concept scene.
  const fish = group(arms[1], 0, -.268, 0);
  const basket = group(body, 0, .447, .472);
  const shells = group(basket);
  if (index === 0) {
    beam(fish, 0x9a5d2b, [0,-.116,0],[0,.59,0],.019);
    ball(fish, 0x72919a, 0,.37,0,.106,.207,.06);
    ball(fish, 0xffe2a8, -.034,.37,.017,.081,.169,.05);
    for (const side of [-1, 1]) {
      ball(fish, 0x74919b, side*.044,.159,0,.036,.095,.024).rotation.z = side*.54;
      ball(fish, ink, .007,.478,side*.047,.022,.022,.015);
    }
    for (let i = 0; i < 3; i++)
      beam(fish, 0xce7a40, [-.064,.302+i*.047,.062],[.018,.339+i*.047,.065],.009);
  }
  if (!visitor) {
    cyl(basket, 0xba7433, 0,0,0,.224,.163,.234,16);
    for (let i=0;i<5;i++) {
      const rim = mesh(basket, new T.TorusGeometry(.173+i*.014,.012,6,20), 0xf0b957,0,-.079+i*.048,0);
      rim.rotation.x = Math.PI/2;
    }
  }
  if (index === 3) {
    for (let i=-1;i<=1;i++) {
      const shell = group(shells, i * .088, .094, i === 0 ? .05 : -.022);
      shell.rotation.z = -i*.6;
      for (let j=-2;j<=2;j++) {
        ball(shell,j%2 ? 0xf7c9a6 : 0xfff6df,j*.035,.076,0,.026,.095,.029).rotation.z = -j*.245;
      }
    }
  }

  // These small silhouettes show the recorded result in the observer's
  // camera. Attach to the paw so the item follows even when scrubbing.
  const hand = group(arms[1], 0, -.261, 0);
  const items = new Map();
  if (!visitor) {
    function item(name) {
      const prop = group(hand, .046, .011, .108);
      items.set(name, prop);
      return prop;
    }
    const nut = item('ドングリ');
    ball(nut, 0xe79037, 0, -.018, 0, .095, .114, .095);
    ball(nut, 0x743716, 0, .054, 0, .112, .059, .112);
    beam(nut, 0x743716, [0,.08,0], [.028,.154,0], .018);
    ball(nut, 0xffda82, -.034,-.014,.089,.015,.032,.009);
    const berries = item('木苺');
    for (const [x,y,z] of [[-.049,.024,0],[.048,.022,0],[0,-.056,.012],[0,.004,.061]])
      ball(berries, z>.04 ? 0xff4846 : 0xd9193a, x,y,z, .066);
    const fruit = item('果実');
    ball(fruit, 0xfc5b23, 0,0,0, .122,.11,.119);
    for (const bunch of [berries, fruit]) {
      ball(bunch, 0x73b64b, -.045,.109,0,.076,.027,.037).rotation.z=-.51;
      beam(bunch, 0x774a22, [0,.056,0], [.026,.15,0], .014);
    }
    const shell = item('貝');
    for (let j=-2;j<=2;j++)
      ball(shell, j%2 ? 0xf3a37d : 0xffedbc, j*.035, 0, 0, .034,.11,.035).rotation.z=-j*.31;
  }

  // Time is normalized within one recorded action. No animation state or
  // elapsed-frame counters survive a seek or a switch back to the tableau.
  function ease(p, start, end) {
    const x=Math.max(0,Math.min(1,(p-start)/(end-start)));
    return x*x*(3-2*x);
  }
  function gatherPose(gesture, unloading) {
    const {phase:p, item, success}=gesture;
    const pluck=!unloading && (item==='木苺'||item==='果実');
    const scoop=!unloading && item==='貝';
    const reach=ease(p,.04,.42)*(1-ease(p,.5,.83));
    const lift=ease(p,.46,.72)*(1-ease(p,.82,1));
    const look=ease(p,0,.28)*(1-ease(p,.62,.96));
    const miss=success===false ? lift : 0;
    const bend=pluck ? .24*reach : reach;
    const sweep=scoop ? Math.sin((p-.33)*16)*reach : 0;
    const pitch=.44*bend;
    body.rotation.x=pitch;
    body.rotation.z-=unloading ? 0 : .072*reach;
    body.position.y-=.064*bend;
    body.position.z=-.17*bend;
    head.rotation.x+=.31*look+.16*lift;
    head.rotation.y+=(unloading ? 0 : .27*look)+miss*.55*Math.sin(14*p);
    head.rotation.z+=.18*miss;
    tail.rotation.x=.42*bend;
    sprout.rotation.x=.21*look-.14*lift;
    for (let i=0;i<2;i++) {
      // Bend at the hips while keeping the soles planted in local space.
      const hip=legs[i], a=-.54*bend;
      hip.rotation.x=a;
      feet[i].rotation.x=-a;
      hip.position.y=.069+.207*Math.cos(a)+.037*Math.sin(a);
      hip.position.z=.037+.207*Math.sin(a)-.037*Math.cos(a);
    }
    if (unloading) {
      const carry=ease(p,0,.18)*(1-ease(p,.63,1));
      for(const arm of arms) {
        arm.rotation.z*=1-carry;
        arm.rotation.x-=1.05*carry-.18*reach;
        arm.position.z+=.105*reach;
      }
      // Lower the basket. A failed deposit brings it back up.
      basket.visible=success!==null && carry>0;
      basket.rotation.x=-pitch;
      basket.position.set(0,.446-.068*reach,.424-.036*reach);
      const release=success ? ease(p,.56,.69) : ease(p,.84,1);
      basket.scale.setScalar(ease(p,0,.14)*(1-release));
      return;
    }
    const right=arms[1], left=arms[0];
    right.position.z+=.105*reach;
    right.rotation.z+=.23*lift-.19*reach+.33*sweep;
    right.rotation.x-=(pluck ? 1.46 : .66)*reach+1.14*lift;
    left.rotation.x+=.41*reach-.35*lift;
    left.rotation.z-=.42*reach;
    const prop=success===true && items.get(item);
    if (prop && p>.44 && p<.98) {
      hand.visible=true;
      for (const each of items.values()) each.visible=each===prop;
      hand.quaternion.copy(body.quaternion).multiply(right.quaternion).invert();
      prop.scale.setScalar(ease(p,.44,.53)*(1-ease(p,.86,.98)));
      prop.rotation.z=.23*lift;
    }
  }

  function animate(t, speed, action, selected, gesture=null) {
    const time = t + index * 1.743;
    const stride = Math.sin(9 * time) * speed;
    const breathing = Math.sin(2.9 * time);
    const cheer = action === 'cheer';
    const show = action === 'show_fish';
    const working = action === 'pottery' || action === 'process_food';
    const eating = action === 'eat';
    const resting = action === 'inactive' || action === 'rest';
    const looking = action === 'scan';
    const performing = !!gesture && (action==='pickup'||action==='deposit');
    const happy = cheer || show || (performing && gesture.success===true &&
      action==='pickup' && gesture.phase>.64 && gesture.phase<.93);
    const blink = resting || show || (cheer && breathing>.48) || Math.sin(time * 1.99) > .994;
    fish.visible = show;
    basket.visible = action === 'basket';
    shells.visible = basket.visible;
    basket.position.set(0,.447,.472);
    basket.rotation.x=0;
    basket.scale.setScalar(1);
    hand.visible=false;
    body.position.z=body.rotation.x=tail.rotation.x=sprout.rotation.x=0;
    grin.visible = !happy;
    laugh.visible = happy;
    for (let i=0;i<2;i++) {
      const side = i === 0 ? -1 : 1;
      eyes[i].visible = !blink;
      smiles[i].visible = blink;
      legs[i].position.y = resting ? .209 : .276;
      legs[i].position.z = feet[i].rotation.x = 0;
      legs[i].rotation.x = resting ? -.94 : .62 * stride * side;
      arms[i].position.z=.012;
      arms[i].rotation.order='XYZ';
      arms[i].rotation.z = side * .27;
      arms[i].rotation.y = 0;
      arms[i].rotation.x = -.22 - .52 * stride * side;
      if (working || eating || basket.visible || cheer) {
        arms[i].rotation.z = -side * (cheer ? .57 : .22);
        arms[i].rotation.x = cheer ? -1.74 + .24 * breathing :
          eating ? -1.63 + .45 * Math.sin(6*time) :
          working ? -1.12 + .28 * side * Math.sin(5*time) : -1.32;
      }
      if(action==='give'||(action==='deposit'&&!performing))arms[i].rotation.x=-1.38;
      if(action==='pickup'&&!performing)arms[i].rotation.x=-.84;
    }
    body.position.y = .015 + .012 * breathing + .064 * Math.abs(stride)
      + (cheer ? .061 * Math.max(0,breathing) : 0) - (resting ? .086 : 0);
    body.rotation.z = .038 * stride;
    // An earlier pursuit pose may have turned the head before pitching it.
    head.rotation.order = 'XYZ';
    head.rotation.x = -.39 + (resting ? .21 : working ? .14 : happy ? -.12 : 0)
      - (selected ? .1 : 0) + .038 * breathing;
    head.rotation.z = .036 * breathing + (show ? .15 : selected ? -.12 : 0);
    head.rotation.y = Math.sin(1.87 * time) * (looking ? .72 : .073);
    tail.rotation.y = -.24 + Math.sin(time * 2.53) * .37;
    sprout.rotation.z = .16 * Math.sin(time * 3.37) - .25 * stride;
    if (performing) gatherPose(gesture,action==='deposit');
    if (show) {
      arms[1].rotation.order='YXZ';
      arms[1].rotation.y=-.97;
      arms[1].rotation.z = 1.85 + .1 * breathing;
      arms[1].rotation.x = -.36;
      fish.rotation.z = -2.17;
      fish.position.y=-.32;
    }
  }
  animate(0,0,'stand',false);
  // The eye groups remain anchored to the head even during a blink.
  function eyePoint(){
    return eyes[0].getWorldPosition(new T.Vector3()).lerp(eyes[1].getWorldPosition(new T.Vector3()),.5);
  }
  // Optional posing for the local movement viewer, after the usual walk cycle.
  return {root, animate, eyePoint, rig:{body, head, legs, arms, tail, sprout}};
}
