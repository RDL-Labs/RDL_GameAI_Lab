(() => {
  'use strict';
  const cases=[
    ['return',3,'B','広場の手前'],
    ['return',5,'B','焚き火へ'],
    ['return',7,'B','焚き火の近く'],
    ['return',8,'C','広場を横切る'],
    ['doors',2,'A','見張り台のそば'],
    ['doors',5,'D','家の前から'],
    ['doors',14,'B','村のはずれ'],
    ['doors',21,'B','草原の小径'],
    ['doors',44,'B','広場へ戻る'],
    ['return',7,'A','西の家の前']
  ].map(([trial,sec,actor,title])=>({trial,sec,actor,title}));
  const $=id=>document.getElementById(id);
  const probe=villageEyeProbe, lens=probe.optics;
  const scenes=[],labels=['低ρ','中ρ','高ρ'];
  let current=1,band='first';
  // Use an identical palette for every frame. Zero encodes no depth sample.
  const palette=[[255,221,129],[237,134,90],[54,142,141],[23,55,77]];
  function depthPixels(image){
    const pixels=new Uint8ClampedArray(image.axial.length*4);
    image.axial.forEach((d,i)=>{
      const base=4*i;
      if(!d){pixels.set([12,25,43,255],base);return;}
      const t=Math.min(3,Math.log2(1+d)),k=Math.min(2,Math.floor(t));
      for(let j=0;j<3;j++)pixels[base+j]=palette[k][j]+(t-k)*(palette[k+1][j]-palette[k][j]);
      pixels[base+3]=255;
    });
    return pixels;
  }
  function save(href,name){
    const link=document.createElement('a');
    link.href=href;link.download=name;
    link.click();
  }
  function paint(canvas,image,depth=false){
    canvas.width=image.width;
    canvas.height=image.height;
    const pixels=depth?depthPixels(image):image.rgba;
    canvas.getContext('2d').putImageData(new ImageData(pixels,image.width,image.height),0,0);
    const {actor,trial,sec}=scenes[current];
    const name=[trial,actor,sec,image.width,depth?'depth':'rgb'].join('-')+'.png';
    canvas.title='保存　'+name;
    canvas.tabIndex=0;
    canvas.setAttribute('role','button');
    canvas.setAttribute('aria-label',canvas.title);
    canvas.onclick=()=>save(canvas.toDataURL(),name);
    canvas.onkeydown=event=>{if(event.key==='Enter')canvas.click();};
  }
  function show(){
    const sample=scenes[current];
    const {actor,trial,sec}=sample;
    $('scene').value=String(current);
    $('trial').textContent=trial+' / '+actor+' / '+sec+'秒';
    $('caption').textContent='住人 '+actor+'　'+cases[current].title+'　'+sec+'秒';
    $('full').setAttribute('aria-pressed',band==='first');
    $('tall').setAttribute('aria-pressed',band==='tall');
    $('cards').replaceChildren();
    for(let level=0;level<3;level++){
      const image=sample.images[level],first=image[band],mid=first[first.length>>1];
      const card=document.createElement('article');
      card.className='card';
      card.innerHTML=`<h3><b>${labels[level]}</b> ${image.width} × ${image.height}</h3>
        <canvas class="rgb"></canvas>
        <div class="detail"><span>深度画像</span><span>橙色 ${image.orangePct.toFixed(2)}%</span><span>正面　${mid<lens.reach?mid.toFixed(2):'検出なし'}</span></div>
        <canvas class="depth"></canvas>
        <div class="lanes"></div>`;
      paint(card.querySelector('.rgb'),image);
      paint(card.querySelector('.depth'),image,true);
      const strip=card.querySelector('.lanes');
      first.forEach((distance,i)=>{
        const cell=document.createElement('span'),seen=distance<lens.reach;
        cell.textContent=seen?distance.toFixed(1):'–';
        const direction=lens.angles[i];
        cell.title=(direction>0?'右':direction<0?'左':'正面')+Math.abs(direction)+'°　'+
          (seen?distance.toFixed(2):'範囲内に検出なし')+'　散策 '+(sample.visitor?(sample.visitor[i]?'接触あり':'接触なし'):'対象外');
        if(seen)cell.style.backgroundColor='hsl('+(24+distance*27)+',66%,83%)';
        strip.append(cell);
      });
      $('cards').append(card);
    }
    paint($('ref'),sample.images.at(-1));
    const count=scenes.length*lens.angles.length;
    const visitorCount=scenes.filter(s=>s.visitor).length*lens.angles.length;
    $('totals').textContent=`${scenes.length}場面 × ${lens.angles.length}方向　高さ ${band==='first'?lens.lower:lens.torso}〜${lens.upper}　前方 ${lens.reach} 描画単位`;
    $('scores').innerHTML=labels.map((name,l)=>{
      const {dense,visitor,cappedMae}=probe.score(scenes,l,band);
      return `<tr><td>${name}</td><td>${dense.hit+dense.clear} / ${count}</td>
        <td>${dense.miss}</td><td>${cappedMae.toFixed(2)}</td><td>${visitor.hit+visitor.clear} / ${visitorCount}</td><td>${visitor.extra}</td></tr>`;
    }).join('');
  }
  function walkingSequence(){
    const sheet=$('sheets');
    const row=document.createElement('div');
    row.className='sheet';
    row.innerHTML='<span></span>'+labels.map((name,l)=>{const w=lens.widths[l];return `<b>${name}　${w} × ${w/lens.aspect}</b>`;}).join('');
    sheet.append(row);
    for(const sample of scenes.slice(0,3)){
      const line=document.createElement('div');
      line.className='sheet';
      line.innerHTML=`<span>${sample.sec} 秒</span>`;
      for(const image of sample.images.slice(0,3)){
        const canvas=document.createElement('canvas');
        canvas.width=image.width;canvas.height=image.height;
        canvas.getContext('2d').putImageData(new ImageData(image.rgba,image.width,image.height),0,0);
        line.append(canvas);
      }
      sheet.append(line);
    }
  }
  function report(){
    const scores=key=>labels.map((_,l)=>probe.score(scenes,l,key));
    return {lens,first:scores('first'),tall:scores('tall'),
      scenes:scenes.map(({images,...sample})=>({...sample,
        images:images.map(({axial,rgba,...metrics})=>metrics)}))};
  }
  function start(){
    const capture=villageEyeCamera(THREE);
    cases.forEach((c,i)=>{
      const opt=new Option(c.actor+'　'+c.title+'　'+c.sec+'秒',String(i));
      $('scene').add(opt);
    });
    function nextFrame(){
      try{
        scenes.push(capture(cases[scenes.length]));
        if(scenes.length<cases.length){
          $('state').textContent='住人の目線を描画中　'+scenes.length+' / '+cases.length;
          requestAnimationFrame(nextFrame);
          return;
        }
        $('scene').onchange=e=>{current=Number(e.target.value);show();};
        const move=delta=>{current=(current+delta+cases.length)%cases.length;show();};
        $('prev').onclick=()=>move(-1);
        $('next').onclick=()=>move(1);
        $('full').onclick=()=>{band='first';show();};
        $('tall').onclick=()=>{band='tall';show();};
        $('export').onclick=()=>{
          const url=URL.createObjectURL(new Blob([JSON.stringify(report())],{type:'application/json'}));
          save(url,'village-eyes.json');
          setTimeout(()=>URL.revokeObjectURL(url),1000);
        };
        walkingSequence();
        show();
        $('observations').hidden=false;
        $('state').hidden=true;
        document.body.dataset.ready='yes';
      }catch(err){fail(err);}
    }
    nextFrame();
  }
  function fail(err){
    $('state').textContent='視点画像を作成できませんでした。WebGLの設定をご確認ください。 '+err.message;
    console.error(err);
  }
  try{start();}catch(err){fail(err);}
})();
