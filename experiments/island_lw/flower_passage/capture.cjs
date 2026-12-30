// Optional recapture. Use a local Playwright install and a WebGL-capable Chromium.
const {chromium}=require('playwright');
const fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const village=path.resolve(__dirname,'../../../gui-p5/village');
const output=path.resolve(process.argv[2]||'outputs/flower-b3');
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH||undefined,
    args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
  try{
    const page=await browser.newPage();
    await page.goto(pathToFileURL(path.join(village,'eyes.html')).href);
    await page.waitForSelector('body[data-ready=yes]',{state:'attached',timeout:90000});
    const {sample,png}=await page.evaluate(()=>{
      const world=[],capture=villageEyeCamera(THREE,stem=>world.push(stem));
      const scene={actor:'B',trial:'return',sec:3};
      const {eye,yaw,images,visitor}=capture(scene);
      const {radius,reach,angles}=villageEyeProbe.optics;
      const track=villageTrack(villageReturnRecording),start=track[scene.sec][1];
      const relative=({x,z})=>[(z-start.z)*Math.sin(yaw)-(x-start.x)*Math.cos(yaw),
        (x-start.x)*Math.sin(yaw)+(z-start.z)*Math.cos(yaw)];
      // Include the complete trial corridor plus a margin for flower patches.
      const inView=([x,z])=>Math.abs(x)<=reach && z>=-radius && z<=reach+radius;
      const walk=track.slice(scene.sec,scene.sec+6).map(frame=>relative(frame[1]));
      const stems=world.map(stem=>[...relative(stem),stem.radius]).filter(inView);
      // Keep colour and depth evidence separate from the scene's stem geometry.
      const im=images[2],pixels=[];
      for(let i=0;i<im.axial.length;i++){
        if(!(im.axial[i]>0))continue;
        const col=i%im.width,row=Math.floor(i/im.width);
        const [x,y,z]=villageEyeProbe.project((col+.5)/im.width,(row+.5)/im.height,im.axial[i],eye);
        if(inView([x,z])&&y>=.1&&y<=.5)
          pixels.push([col,row,...im.rgba.slice(i*4,i*4+3),x,y,z]);
      }
      const pic=document.createElement('canvas');
      pic.width=im.width;pic.height=im.height;
      pic.getContext('2d').putImageData(new ImageData(im.rgba,im.width,im.height),0,0);
      return {sample:{scene,eye,yaw,radius,reach,angles,walk,pixels,world:{stems,visitor}},
        png:pic.toDataURL().split(',')[1]};
    });
    assert(sample.pixels.some(p=>p[0]===70&&p[1]===40));
    assert(sample.walk.every(([x,z],i)=>Math.abs(x)<1e-6&&Math.abs(z-i)<.001));
    fs.mkdirSync(output,{recursive:true});
    fs.writeFileSync(path.join(output,'b3.json'),JSON.stringify(sample)+'\n');
    fs.writeFileSync(path.join(output,'b3.png'),Buffer.from(png,'base64'));
    console.log('PASS',sample.scene,sample.pixels.length,'pixels',sample.world.stems.length,'stems');
  }finally{await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
