// Optional recapture of B's existing eye sample. Never read a future pose,
// object identity, collision data or the seat model into the observation.
const {chromium}=require('playwright');
const fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const village=path.resolve(__dirname,'../../../gui-p5/village');
const replay=process.argv.includes('--return');
const recheck=process.argv.includes('--recheck');
assert(!(recheck&&replay));
const output=path.resolve(process.argv.slice(2).find(s=>!s.startsWith('--'))||'outputs/log-b5');
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH||undefined,
    args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
  try{
    const page=await browser.newPage();
    await page.goto(pathToFileURL(path.join(village,'eyes.html')).href);
    await page.waitForSelector('body[data-ready=yes]',{state:'attached',timeout:90000});
    const seconds=await page.evaluate(replay=>{
      window.capturePassage=villageEyeCamera(THREE);
      if(!replay)return [5];
      // Same eligibility as eye-camera.js. Never use the direction after
      // a turn as B's estimated gaze. Only the observation goes to Julia.
      const b=villageTrack(villageReturnRecording).map(row=>row[1]);
      return b.flatMap((p,i)=>i>0&&p.action==='walk'&&p.speed&&b[i-1].speed&&
        Math.abs(b[i-1].angle-p.angle)<=1e-5?[i]:[]);
    },replay);
    const capture=(sec,backstep=0)=>page.evaluate(({sec,backstep})=>{
      const scene={actor:'B',trial:'return',sec};
      const {eye,images}=capturePassage(scene,backstep);
      const {radius,reach,lower,upper}=villageEyeProbe.optics;
      const im=images[2],pixels=[];
      for(let i=0;i<im.axial.length;i++){
        if(!(im.axial[i]>0))continue;
        const col=i%im.width,row=Math.floor(i/im.width);
        const [x,y,z]=villageEyeProbe.project((col+.5)/im.width,(row+.5)/im.height,im.axial[i],eye);
        if(y>=lower&&y<=upper&&z>0&&z<=reach+radius&&Math.abs(x)<=reach)
          pixels.push([col,row,x,y,z]);
      }
      const pic=document.createElement('canvas');
      pic.width=im.width;pic.height=im.height;
      pic.getContext('2d').putImageData(new ImageData(im.rgba,im.width,im.height),0,0);
      return {sample:{scene,eye,radius,reach,lower,upper,width:im.width,height:im.height,pixels,front:im.first[6]},
        reference:images.at(-1).first[6],bottomDegrees:villageEyeProbe.optics.downDegrees+villageEyeProbe.verticalDegrees/2,
        png:pic.toDataURL().split(',')[1]};
    },{sec,backstep});
    fs.mkdirSync(output,{recursive:true});
    if(recheck){
      // Separate inputs: the shifted image may only be read after the choice.
      for(const [name,backstep] of [['b7',0],['b7-back',1]]){
        const {sample,png,bottomDegrees}=await capture(7,backstep);
        if(!backstep){
          const ref=require(path.join(village,'eyes-sample.json')).scenes.find(
            s=>s.actor==='B'&&s.sec===7&&s.trial==='return');
          assert(Math.abs(sample.front-ref.images[2].first[6])<.01);
        }
        fs.writeFileSync(path.join(output,name+'.json'),JSON.stringify({...sample,bottomDegrees,backstep})+'\n');
        fs.writeFileSync(path.join(output,name+'.png'),Buffer.from(png,'base64'));
        console.log(name,sample.front,sample.pixels.length);
      }
      return;
    }
    if(replay){
      const samples=[],audit=[];
      for(const sec of seconds){
        const {sample,reference}=await capture(sec);
        samples.push(sample);
        audit.push({sec,reference});
      }
      const five=samples.find(s=>s.scene.sec===5);
      assert(Math.abs(five.front-require('./b5.json').front)<.01);
      fs.writeFileSync(path.join(output,'return.json'),JSON.stringify(samples)+'\n');
      // Higher resolution is diagnostic only; keep it out of the decision input.
      fs.writeFileSync(path.join(output,'return-dense.json'),JSON.stringify(audit)+'\n');
      console.log('B straight segments',samples.length,samples.map(s=>s.scene.sec+':'+s.front.toFixed(2)).join(' '));
      return;
    }
    const {sample,png}=await capture(5);
    const old=require(path.join(village,'eyes-sample.json')).scenes.find(
      s=>s.actor==='B'&&s.sec===5&&s.trial==='return').images[2];
    assert.equal(old.width,sample.width);
    assert(Math.abs(sample.front-old.first[6])<.01);
    fs.writeFileSync(path.join(output,'b5.json'),JSON.stringify(sample)+'\n');
    fs.writeFileSync(path.join(output,'b5.png'),Buffer.from(png,'base64'));
    console.log('B at 5s',sample.front,sample.pixels.length);
  }finally{await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
