// Exercise the standalone viewer with no network, including a backwards seek.
const {chromium}=require('playwright');
const assert=require('node:assert/strict');
const path=require('node:path');
const {pathToFileURL}=require('node:url');
const fs=require('node:fs');
const {gunzipSync}=require('node:zlib');
const file=path.resolve(process.argv[2]);
const data=fs.readFileSync(file,'utf8').match(/id="data"[^>]+>([^<]+)<\/script>/)[1];
const {runs,field,timings}=JSON.parse(gunzipSync(Buffer.from(data,'base64')));
assert.equal(timings.length,2);
assert.equal(field.cells.length*field.cell,384);
const end=runs[0].frames.length;
const list=(arr,key)=>arr.flatMap(p=>p[key]);
const total=runs.map(({people})=>{
  const picks=list(people,'pickups').length;
  const returns=list(people,'trips').filter(t=>t.arrival!=null).length;
  const deposited=list(people,'deposits').flatMap(d=>d.refs).length;
  return '採取 '+picks+'　帰還 '+returns+'　入庫 '+deposited;
});
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:process.env.CHROMIUM_PATH||undefined,
    args:['--enable-unsafe-swiftshader','--use-gl=angle','--use-angle=swiftshader']});
  try {
    const page=await browser.newPage({viewport:{width:1360,height:848}});
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    page.on('request',req=>{if(/^https?:/.test(req.url()))errors.push('external request '+req.url());});
    await page.goto(pathToFileURL(file).href);
    const ready=()=>page.evaluate(()=>new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(()=>done()))));
    const snap=async name=>{
      await ready();
      if(process.argv.includes('--screens'))await page.screenshot({
        path:path.join(path.dirname(file),name+'.jpg'),quality:87});
    };
    await page.waitForSelector('#loading',{state:'hidden'});
    await snap('comparison');
    assert.equal(await page.locator('.side:visible').count(),2);
    assert.equal(await page.locator('.pin:visible').count(),8);
    await page.locator('.actor .show').first().click();await ready();
    assert.equal(await page.locator('.pin:visible').count(),6);
    await page.locator('.actor .show').first().click();
    const jump=async sec=>{
      await page.locator('#time').evaluate((el,s)=>{el.value=s;el.dispatchEvent(new Event('input'));},sec);
      await ready();
    };
    const opt=await page.locator('#event option').allTextContents();
    const item=opt.findIndex(s=>s.includes('B')&&s.includes('ドングリ'));
    if(item>0){
      await page.selectOption('#event',{index:item});
      await snap('pick');
      assert((await page.locator('.reading').first().textContent()).includes('B'));
      await page.click('#eyes');await snap('pov');
      assert.equal(await page.locator('.missing:visible').count(),0);
      await page.check('#foot');
      await page.click('#eyes');
    }
    await page.selectOption('#kind','deposit');
    if(await page.locator('#event').isEnabled()){
      await jump(0);
      await page.click('#next');
      await ready();
      const time=Number(await page.inputValue('#time'));
      assert(time%1>0);
      assert((await page.locator('.count').first().textContent()).endsWith('入庫 0'));
      await page.click('#step');await ready();
      assert.equal(Number(await page.inputValue('#time')),time+1);
      assert((await page.locator('.count').first().textContent()).endsWith('入庫 1'));
      await page.click('#back');await ready();
      assert.equal(Number(await page.inputValue('#time')),time);
      assert((await page.locator('.count').first().textContent()).endsWith('入庫 0'));
    }
    await page.click('#map');await jump(end);await snap('overview');
    assert.deepEqual(await page.locator('.count').allTextContents(),[total[0],total.at(-1)]);
    assert.equal(await page.locator('.pin:visible').count(),8);
    await jump(0);
    assert.equal(await page.locator('.find:visible').count(),0);
    await page.click('[data-mode=on]');await ready();
    assert.equal(await page.locator('.side:visible').count(),1);
    await page.click('#home');await page.click('#play');
    await page.waitForFunction(()=>+document.getElementById('time').value>0);
    await page.click('#play');
    await page.click('[data-mode=pair]');
    await page.setViewportSize({width:390,height:844});
    await snap('phone');
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    const a=await page.locator('.side').first().boundingBox();
    const b=await page.locator('.side').last().boundingBox();
    assert(a.y+a.height<=b.y);
    assert.deepEqual(errors,[]);
    console.log('PASS',end+' seconds',total,'WebGL playback and mobile layout');
  }finally{await browser.close();}
})().catch(err=>{console.error(err);process.exitCode=1;});
