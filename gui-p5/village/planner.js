// Offline authoring only. Loading or editing a plan never rewrites a run.
(()=>{
  const $=id=>document.getElementById(id);
  const names={A:'Aの家',B:'Bの家',C:'Cの家',D:'Dの家',tower:'見張り塔',workshop:'作業小屋',
    statue:'神の像',seat1:'丸太椅子 1',seat2:'丸太椅子 2'};
  const colors={A:'#3970a3',B:'#478453',C:'#d35339',D:'#87539c'};
  const area=$('map'),selector=$('selected'),defaultPlan=villageLayout();
  const history=[],unit=50,limit=[9,7];
  let plan=villageLayout(),key='A',drag=null;
  const keys=Object.keys(names);
  const pair=(p,k)=>(p.houses[k]??p[k]);
  const same=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
  for(const k of keys)selector.add(new Option(names[k],k));
  const clampOffset=(value,i)=>Math.max(-limit[i],Math.min(limit[i],value));
  function symbol(id,x,z){
    if(colors[id]){
      const rotation=Math.atan2(x,z)*180/Math.PI;
      return `<circle r="42" cy="4" fill="#6c5837" opacity=".34"/>
        <circle r="41" fill="#e5a557" stroke="#835833" stroke-width="2.2"/>
        <circle r="34" fill="#f2c276" stroke="#b9763b" stroke-width="10" stroke-dasharray="1.8 5"/>
        <circle r="24" fill="${colors[id]}" stroke="#ffedc6" stroke-width="3"/>
        <text y="9" font-size="26" font-weight="bold" text-anchor="middle" fill="white">${id}</text>
        <g transform="rotate(${rotation})"><path d="M-10 33L0 48L10 33Z" fill="#fffef1" stroke="#644424" stroke-width="2.5"/></g>`;
    }
    if(id.startsWith('seat'))return `<g transform="rotate(${id==='seat1'?19:71})" stroke="#67482e" stroke-width="2.5">
      <rect x="-20" y="-7" width="40" height="14" rx="5" fill="#bf7e46"/>
      <path d="M-13-5V5M13-5V5" stroke="#f4d68d"/><path d="M-8 2H6"/></g>`;
    if(id==='workshop')return `<rect x="-36" y="-14" width="67" height="53" rx="6" fill="#855633"/>
      <path d="M-39 10L-30-23H21L33 10Z" fill="#ae5c3f" stroke="#783c32" stroke-width="2"/>
      <path d="M-19-20L-23 7M-5-20V7M10-20L14 7" stroke="#ecaa68" stroke-width="4"/>
      <rect x="-26" y="16" width="46" height="12" rx="3" fill="#e6af67"/>`;
    if(id==='tower')return `<rect x="-19" y="-19" width="38" height="38" rx="8" fill="#885036"/>
      <path d="M-15-15H15V15H-15Z" fill="#f3c477"/><path d="M-14 14L14-14M14 14L-14-14" stroke="#966037" stroke-width="4"/>
      <path d="M0 0V-36" stroke="#4c4133" stroke-width="4"/><path d="M2-37L29-28L2-21" fill="#d75232"/>`;
    return `<circle r="17" fill="#687870" stroke="#425955" stroke-width="2"/><ellipse rx="14" ry="13" cy="-6" fill="#a9b9a8"/>
      <path d="M-6-8h2M4-8h2" stroke-linecap="round" stroke="#294d42" stroke-width="4"/>
      <path d="M0-3L6 4L0 11L-6 4Z" fill="#65dee7" stroke="#216875" stroke-width="2"/>`;
  }
  $('grove').innerHTML=district.pieces.filter(p=>p.kind==='tree'||p.kind==='rock').map(p=>{
    const x=p.x*unit,y=(6-p.z)*unit;
    return p.kind==='tree'?`<use href="#pine" transform="translate(${x} ${y}) scale(${.7+p.radius*1.5})"/>`:
      `<circle cx="${x}" cy="${y}" r="${p.radius*unit}" fill="#8e9489"/>`;
  }).join('');
  function redraw(){
    const [east,north]=pair(plan,key);
    const issue=villageConflict(plan,relocateVillage(plan,district.pieces),district.sites);
    const accent=issue?'#bf4328':'#164f3a';
    $('measureLine').innerHTML=`<path d="M0 0L${east*unit} ${-north*unit}" fill="none" stroke="${accent}" stroke-width="3" stroke-dasharray="6 7"/>`;
    $('assets').innerHTML=keys.filter(k=>k!==key).concat(key).map(k=>{
      const [x,z]=pair(plan,k);
      const r=colors[k]?49:k==='workshop'?46:29;
      return `<g data-key="${k}" transform="translate(${x*unit} ${-z*unit})">
        <title>${names[k]}</title><circle class="halo" r="${r}" fill="transparent" stroke="${k===key?accent:'none'}" stroke-width="4"/>
        <g pointer-events="none">${symbol(k,x,z)}</g></g>`;
    }).join('');
    selector.value=key;
    $('east').value=east;$('north').value=north;
    $('distance').textContent=Math.hypot(east,north).toFixed(2)+' LW';
    $('note').textContent=colors[key]?'玄関は焚き火の方を向きます。家の持ち主と室内の保管位置は家に追従します。':
      key==='workshop'?'屋根と作業台を移し、加工できる範囲も同じ距離だけ動かします。廃棄所は固定です。':
      key.startsWith('seat')?'椅子の長さと向きはそのままで、位置だけを変えます。':
      key==='tower'?'塔の位置を変えると、周囲から見える目印の方向も変わります。':'石像の位置を変えると、目印と通行判定が一緒に移ります。';
    $('save').disabled=!!issue;
    $('status').classList.toggle('error',!!issue);
    $('status').textContent=issue?issue.replace(/[a-z]+\d*/g,k=>names[k]??({tree:'木',rock:'岩',fire:'焚き火'})[k]??k):'✓　玄関と配置の簡易検査を通過';
    $('undo').disabled=!history.length;
    $('restore').disabled=same(pair(plan,key),pair(defaultPlan,key));
    $('normal').setAttribute('aria-pressed',same(plan,defaultPlan));
    $('wide').setAttribute('aria-pressed',same(plan,district.spacious));
  }
  function remember(previous){
    if(!same(plan,previous))history.push(previous);
    if(history.length>100)history.shift();
  }
  function replace(p){
    const previous=plan;
    plan=villageLayout(p);remember(previous);redraw();
  }
  function move(point,record=true){
    const previous=villageLayout(plan);
    const dest=pair(plan,key);
    point.forEach((v,i)=>dest[i]=clampOffset(+v.toFixed(3),i));
    if(record)remember(previous);
    redraw();
  }
  function coordinates(event){
    const p=new DOMPoint(event.clientX,event.clientY).matrixTransform(area.getScreenCTM().inverse());
    return [p.x/unit,-p.y/unit];
  }
  area.onpointerdown=e=>{
    const target=e.target.closest('[data-key]');
    if(!target||e.button!==0||drag)return;
    e.preventDefault();area.focus({preventScroll:true});key=target.dataset.key;
    drag={id:e.pointerId,mouse:coordinates(e),snapshot:villageLayout(plan)};
    area.setPointerCapture(e.pointerId);area.classList.add('moving');redraw();
  };
  area.onpointermove=e=>{
    if(drag?.id!==e.pointerId)return;
    const origin=pair(drag.snapshot,key);
    move(coordinates(e).map((v,i)=>origin[i]+Math.round((v-drag.mouse[i])*10)/10),false);
  };
  function finish(e){
    if(drag?.id!==e.pointerId)return;
    if(e.type==='pointercancel')plan=drag.snapshot;else remember(drag.snapshot);
    drag=null;area.classList.remove('moving');redraw();
  }
  area.onpointerup=area.onpointercancel=area.onlostpointercapture=finish;
  area.onkeydown=e=>{
    const delta=({ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,1],ArrowDown:[0,-1]})[e.key];
    if(!delta||drag)return;
    e.preventDefault();move(pair(plan,key).map((v,i)=>v+delta[i]*(e.shiftKey?1:.1)));
  };
  for(const [i,id] of ['east','north'].entries())$(id).onchange=()=>{
    const v=$(id).valueAsNumber;
    if(Number.isFinite(v))move(pair(plan,key).map((n,j)=>i===j?v:n));else redraw();
  };
  selector.onchange=()=>{key=selector.value;redraw();};
  $('undo').onclick=()=>{if(history.length){plan=history.pop();redraw();}};
  $('grid').onchange=()=>$('gridLayer').style.display=$('grid').checked?'':'none';
  const viewer=$('viewer'),frame=viewer.querySelector('iframe');
  $('preview').onclick=()=>{
    // The disposable scene has no resident recording. Only validated, finite
    // coordinate pairs cross into the sandbox, never the imported file text.
    viewer.showModal();
    frame.srcdoc=previewSource.replace('<body>',()=>"<body data-plan='"+JSON.stringify(villageLayout(plan))+"'>");
  };
  $('close').onclick=()=>viewer.close();
  viewer.onclose=()=>{frame.srcdoc='';};
  $('restore').onclick=()=>move(pair(defaultPlan,key));
  $('normal').onclick=()=>replace(defaultPlan);
  $('wide').onclick=()=>replace(district.spacious);
  $('load').onclick=()=>$('file').click();
  $('file').onchange=async()=>{
    const file=$('file').files[0];if(!file)return;
    try{
      const next=villageLayout(JSON.parse(await file.text()));
      if(keys.some(k=>pair(next,k).some((v,i)=>clampOffset(v,i)!==v)))
        throw Error('この配置図の編集範囲は東西±9、南北±7 LWです');
      replace(next);
    }catch(e){alert('読み込めません。'+e.message);}
    $('file').value='';
  };
  $('save').onclick=()=>{
    const link=document.createElement('a');
    link.download='four-houses.json';
    link.href=URL.createObjectURL(new Blob([JSON.stringify(plan,null,2)+'\n'],{type:'application/json'}));
    link.click();setTimeout(()=>URL.revokeObjectURL(link.href),1000);
  };
  redraw();
})();
