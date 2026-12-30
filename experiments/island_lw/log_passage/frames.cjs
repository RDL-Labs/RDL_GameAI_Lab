// Silent comparison, 24 frames/second. Reuse the interactive viewer's clock
// and rig. A brief hold separates candidate routes. No state goes back to LW.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path');
const {pathToFileURL}=require('node:url');
const dir=path.resolve(process.argv[2]||path.join(__dirname,'../../../outputs/log-b5'));
const target=path.join(dir,'frames');
const fps=24,hold=.58;
(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH||undefined,
   args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
 try{
  fs.mkdirSync(target,{recursive:true});
  const page=await browser.newPage({viewport:{width:960,height:720}});
  page.on('pageerror',e=>console.error(e.message));
  await page.goto(pathToFileURL(path.join(dir,'animation.html')).href+'#capture');
  const durations=await page.evaluate(()=>{
    const {model,names,render}=preview,src=document.querySelector('canvas');
    const frame=document.createElement('canvas');frame.width=960;frame.height=540;
    const g=frame.getContext('2d');
    const font=(px,color,x,y,label,align='left')=>{
      g.fillStyle=color;g.font='bold '+px+'px "Yu Gothic UI",sans-serif';g.textAlign=align;
      g.textBaseline='middle';g.fillText(label,x,y);
    };
    const rect=(x,y,w,h,r,color)=>{
      g.fillStyle=color;g.beginPath();g.roundRect(x,y,w,h,r);g.fill();
    };
    const cream='#fff9e9',ink='#17483e',gold='#ffdd86';
    window.captureFrame=(i,t)=>{
      const o=model.options[i];
      const state=render(i,t,['front','side','side','front','front'][i],960,540);
      g.drawImage(src,0,0);
      rect(22,20,244,53,27,cream);
      rect(28,26,41,41,22,'#625067');
      font(26,'white',48,47,'B','center');
      font(25,ink,80,47,names[i]);
      font(17,'#5a776d',245,48,(i+1)+' / 5','right');
      rect(668,22,268,43,23,'#163b37e6');
      font(17,cream,802,44,'帰路 5 秒目からの動作例','center');
      const shade=g.createLinearGradient(0,424,0,540);
      shade.addColorStop(0,'#132d2700');shade.addColorStop(.95,'#102e2bed');
      g.fillStyle=shade;g.fillRect(0,424,960,116);
      font(24,cream,28,481,state.phase);
      font(19,cream,928,482,'所要 '+o.seconds.toFixed(2)+' 秒　　消費 '+o.energy.toFixed(2)+'　　選択率 '+(o.probability*100).toFixed(1)+'%','right');
      rect(28,511,904,6,3,'#ffffff60');
      const width=904*Math.min(1,t/o.seconds);
      if(width>0)rect(28,511,width,6,3,gold);
      return frame.toDataURL('image/jpeg',.94).split(',')[1];
    };
    return model.options.map(o=>o.seconds);
  });
  let serial=0;
  for(const [i,duration] of durations.entries()){
    let pixels;
    for(let k=0;k<Math.ceil((duration+hold)*fps);k++){
      if(k<=Math.ceil(duration*fps)){
        pixels=Buffer.from(await page.evaluate(([i,t])=>captureFrame(i,t),[i,Math.min(k/fps,duration)]),'base64');
      }
      fs.writeFileSync(path.join(target,String(serial++).padStart(4,'0')+'.jpg'),pixels);
    }
    console.log('route',i+1,'frames',serial);
  }
  console.log(serial,'frames,',serial/fps,'s');
 }finally{await browser.close()}
})().catch(err=>{console.error(err);process.exitCode=1});
