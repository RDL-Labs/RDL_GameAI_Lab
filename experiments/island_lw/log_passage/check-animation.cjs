// Run animate.cjs first. WebGL is required even in headless Chromium.
const {chromium}=require('playwright'),path=require('node:path'),fs=require('node:fs');
const assert=require('node:assert/strict'),{pathToFileURL}=require('node:url');
const dir=path.resolve(process.argv[2]||path.join(__dirname,'../../../outputs/log-b5'));
(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH||undefined,
   args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
 try {
  const page=await browser.newPage({viewport:{width:1180,height:864},reducedMotion:'reduce'});
  const faults=[];
  page.on('pageerror',e=>{console.error(e.message);faults.push(e.message)});
  const url=pathToFileURL(path.join(dir,'animation.html')).href;
  await page.goto(url+'#capture');
  assert.equal(await page.getAttribute('body','data-ready'),'yes');
  await page.screenshot({path:path.join(dir,'player.png')});
  const rendered=await page.evaluate(()=>{
    const {model,render}=preview;
    const grid=document.createElement('canvas');grid.width=1200;grid.height=1020;
    const ctx=grid.getContext('2d'),canvas=document.querySelector('canvas');
    const before=performance.now();
    let results=[];
    model.options.forEach((o,i)=>{
      const mid=(o.seconds-o.distance)/2+3.21;
      const times=i<3?[mid-.49,mid,mid+.46]:[1.7,3.52,4.9];
      const start=render(i,0,'front',600,340);
      times.forEach((time,col)=>{
        const p=render(i,time,['front','side','above'][col],600,340);
        ctx.drawImage(canvas,400*col,204*i,400,204);
      });
      const end=render(i,o.seconds,'front',600,340);
      results.push({start,end});
    });
    return {img:grid.toDataURL('image/jpeg',.92),results,ms:(performance.now()-before)/25,goal:model.goal};
  });
  fs.writeFileSync(path.join(dir,'poses.jpg'),Buffer.from(rendered.img.split(',')[1],'base64'));
  console.log('ms per frame',rendered.ms);
  for(const {start,end} of rendered.results){
    assert.equal(start.x,0);assert.equal(start.z,0);
    assert(Math.abs(end.x)<1e-6&&Math.abs(end.z-rendered.goal)<1e-6&&end.y===0);
  }
  await page.goto(url+'?controls');
  await page.evaluate(()=>{
    const el=id=>document.getElementById(id);
    for(const b of el('choices').children){
      b.click();el('seek').value=3.7;el('seek').dispatchEvent(new Event('input'));
      if(b.getAttribute('aria-pressed')!=='true'||!el('time').textContent.startsWith('3.70'))throw Error('select / seek');
    }
    for(const b of document.querySelectorAll('[data-view]')){
      b.click();if(b.getAttribute('aria-pressed')!=='true')throw Error('view');
    }
    for(const id of ['auto','guide']){
      el(id).click();if(el(id).getAttribute('aria-pressed')!=='false')throw Error(id);
    }
    el('reset').click();if(+el('seek').value!==0)throw Error('reset');
    el('speed').value='.5';el('play').click();
  });
  await page.waitForFunction(()=>+document.getElementById('seek').value>0.04);
  await page.evaluate(()=>document.getElementById('play').click());
  await page.setViewportSize({width:390,height:820});
  await page.screenshot({path:path.join(dir,'phone.png')});
  assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  assert.deepEqual(faults,[]);
  console.log('B5 animation: 5 paths, shared endpoint, 3 views, playback, mobile OK');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
