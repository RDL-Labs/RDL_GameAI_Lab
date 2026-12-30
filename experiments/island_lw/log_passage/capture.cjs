// Optional recapture of B's existing eye sample. Never read a future pose,
// object identity, collision data or the seat model into the observation.
const {chromium}=require('playwright');
const fs=require('node:fs'),path=require('node:path'),{pathToFileURL}=require('node:url');
const assert=require('node:assert/strict');
const village=path.resolve(__dirname,'../../../gui-p5/village');
const output=path.resolve(process.argv[2]||'outputs/log-b5');
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH||undefined,
    args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
  try{
    const page=await browser.newPage();
    await page.goto(pathToFileURL(path.join(village,'eyes.html')).href);
    await page.waitForSelector('body[data-ready=yes]',{state:'attached',timeout:90000});
    const {sample,png}=await page.evaluate(()=>{
      const scene={actor:'B',trial:'return',sec:5};
      const {eye,images}=villageEyeCamera(THREE)(scene);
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
        png:pic.toDataURL().split(',')[1]};
    });
    const old=require(path.join(village,'eyes-sample.json')).scenes.find(
      s=>s.actor==='B'&&s.sec===5&&s.trial==='return').images[2];
    assert.equal(old.width,sample.width);
    assert(Math.abs(sample.front-old.first[6])<.01);
    fs.mkdirSync(output,{recursive:true});
    fs.writeFileSync(path.join(output,'b5.json'),JSON.stringify(sample)+'\n');
    fs.writeFileSync(path.join(output,'b5.png'),Buffer.from(png,'base64'));
    console.log('B at 5s',sample.front,sample.pixels.length);
  }finally{await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
