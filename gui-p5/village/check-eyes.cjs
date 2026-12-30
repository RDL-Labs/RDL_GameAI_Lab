// CPU geometry checks. Optionally re-score the JSON exported by eyes.html.
const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm'),path=require('node:path');
const T=require('./vendor/three.min.js');
const probe=vm.runInNewContext(fs.readFileSync(path.join(__dirname,'eye-probe.js'),'utf8')+'\nvillageEyeProbe');
const {optics:lens}=probe;
const close=(actual,expected)=>assert.ok(Math.abs(actual-expected)<1e-8,actual+' vs '+expected);
const camera=new T.PerspectiveCamera(probe.verticalDegrees,lens.aspect,lens.near,lens.far);
const eye={right:-.03,forward:.42,y:1.22};
camera.position.set(eye.right,eye.y,-eye.forward);
camera.rotation.x=-T.MathUtils.degToRad(lens.downDegrees);
camera.updateMatrixWorld();
for(const width of lens.widths){
  const height=width/lens.aspect;
  for(const [ix,iy,depth] of [[0,0,.4],[width-1,height-1,4],[width/2,height/2,10]]){
    const u=(ix+.5)/width,v=(iy+.5)/height;
    const [right,up,forward]=probe.project(u,v,depth,eye);
    const screen=new T.Vector3(right,up,-forward).project(camera);
    close((1+screen.x)/2,u);close((1-screen.y)/2,v);
    close(lens.near*lens.far/(lens.far-(screen.z+1)/2*(lens.far-lens.near)),depth);
  }
}
const surface=depth=>probe.measure({width:1,height:1,axial:[depth],rgba:[255,155,10,255]},eye);
assert(surface(0).first.every(d=>d===lens.reach)); // no sample
const centre=lens.angles.indexOf(0);
const low=surface(4);
assert(low.first[centre]<lens.reach&&low.tall[centre]===lens.reach);
assert.equal(low.orange,1);
assert(surface(1).tall[centre]<lens.reach);
assert.equal(probe.visitorCheck(()=>true,{x:0,z:0,angle:0}),null);
const pole=probe.visitorCheck((x,z)=>x>1&&z>2,{x:0,z:0,angle:0});
assert(pole[0]&&!pole[centre]&&!pole.at(-1));
console.log('PASS camera projection, unknown pixels, height bands, left/right, blocked origin');
if(process.argv[2]){
  const report=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
  assert.deepEqual(report.lens,JSON.parse(JSON.stringify(lens)));
  assert.equal(report.scenes.length,10);
  for(const scene of report.scenes){
    assert.deepEqual(scene.images.map(im=>im.width),[...lens.widths]);
    assert.equal(scene.visitor.length,lens.angles.length);
    for(const im of scene.images){
      assert.equal(im.width/im.height,lens.aspect);
      assert.equal(im.first.length,lens.angles.length);
      assert.equal(im.tall.length,lens.angles.length);
      assert(im.first.every((d,i)=>d>=0&&d<=im.tall[i]&&im.tall[i]<=lens.reach));
      assert(im.clippedNear>=0&&im.clippedNear<im.width*im.height);
    }
  }
  for(const key of ['first','tall']){
    const scores=lens.widths.slice(0,-1).map((_,level)=>probe.score(report.scenes,level,key));
    assert.deepEqual(JSON.parse(JSON.stringify(scores)),report[key]);
  }
  console.log('PASS 10 frozen poses, 4 levels, 13 directions, both reports reproduced');
}
