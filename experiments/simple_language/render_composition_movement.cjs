// Render an already verified diagnostic replay; never runs the simulation.
// node THIS_FILE BASE_RUN REPLAY_OUTPUT [SHARP_MODULE_PATH]
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const [base,replay,sharpPath]=process.argv.slice(2);
assert.ok(base&&replay,'BASE_RUN REPLAY_OUTPUT required');
const sharp=require(sharpPath||'sharp');
const read=name=>JSON.parse(fs.readFileSync(path.join(replay,name),'utf8'));
const verificationFile=fs.existsSync(path.join(replay,'analysis_verification.json'))?'analysis_verification.json':'verification.json';
assert.equal(read(verificationFile).verified,true,'Replay must first match the saved run');
const input=JSON.parse(fs.readFileSync(path.join(base,'input.json'),'utf8'));
const scene=input.scene,day=read('verification.json').day,daySeconds=input.clock.day_us/1e6;
const rows=name=>fs.readFileSync(path.join(replay,name),'utf8').trim().split('\n').filter(Boolean).map(JSON.parse);
const positions=rows('positions.jsonl'),actions=rows('movement_actions.jsonl');
const colors=['#2278ba','#22a884','#c8aa28','#e06a31','#8e4baf'];
const svg=['<svg xmlns="http://www.w3.org/2000/svg" width="1500" height="1050"><rect width="1500" height="1050" fill="#f5f5f1"/><g font-family="Yu Gothic UI,Meiryo,sans-serif" fill="#183047">'];
const txt=(x,y,value,size=17)=>svg.push(`<text x="${x}" y="${y}" font-size="${size}">${value}</text>`);
txt(28,38,`${day}日目：B・Cの実際の移動`,27);
txt(28,68,'上段：全体　下段：歩行が最も集中した2×2区画の周辺を拡大',18);
const summaries=[];
for(let ai=0;ai<2;ai++){
  const actor=['npc_b','npc_c'][ai],track=positions.filter(r=>r.actor===actor);
  const moves=actions.filter(r=>r.actor===actor&&r.action==='walk'),cells=new Map();
  for(const r of moves){if(r.distance<1e-8)continue;const key=`${Math.floor(r.after[0]/2)},${Math.floor(r.after[1]/2)}`;cells.set(key,(cells.get(key)||0)+1);}
  const [cell,count]=[...cells].sort((a,b)=>b[1]-a[1])[0],bin=cell.split(',').map(Number),center=bin.map(x=>2*x+1);
  summaries.push({actor,dominant_walk_cell:bin,cell_walks:count,center,total_walk_ticks:moves.length});
  for(let zoom=0;zoom<2;zoom++){
    const ox=28+ai*744,oy=102+zoom*449,width=716,height=425;
    const limits=zoom?[center[0]-7,center[0]+7,center[1]-7,center[1]+7]:[-65,65,-65,65];
    const [xmin,xmax,zmin,zmax]=limits,scale=350/(xmax-xmin),cx=ox+width/2,cy=oy+height/2+10;
    const X=x=>cx+(x-(xmin+xmax)/2)*scale,Y=z=>cy-(z-(zmin+zmax)/2)*scale;
    svg.push(`<rect x="${ox}" y="${oy}" width="${width}" height="${height}" rx="9" fill="white"/>`);
    txt(ox+16,oy+27,`${actor.slice(-1).toUpperCase()} ${zoom?'集中区画の拡大':'全体'} · 歩行 ${moves.length.toLocaleString('en-US')}回`,20);
    const id=`p${ai}${zoom}`;
    svg.push(`<defs><clipPath id="${id}"><rect x="${X(xmin)}" y="${Y(zmax)}" width="350" height="350"/></clipPath></defs><g clip-path="url(#${id})">`);
    for(let x=Math.ceil(xmin/(zoom?2:20))*(zoom?2:20);x<=xmax;x+=zoom?2:20)svg.push(`<path d="M${X(x)},${Y(zmax)}V${Y(zmin)}" stroke="#e4e8e9"/>`);
    for(let z=Math.ceil(zmin/(zoom?2:20))*(zoom?2:20);z<=zmax;z+=zoom?2:20)svg.push(`<path d="M${X(xmin)},${Y(z)}H${X(xmax)}" stroke="#e4e8e9"/>`);
    for(const o of [...(scene.obstacles||[]),...(scene.low_obstacles||[])])svg.push(`<circle cx="${X(o.x)}" cy="${Y(o.z)}" r="${Math.max(.6,o.radius*scale)}" fill="${o.kind===1?'#d1dfc8':'#b4b8bd'}"/>`);
    for(const f of scene.food||[])svg.push(`<rect x="${X(f.x)-2.5}" y="${Y(f.z)-2.5}" width="5" height="5" fill="${f.acquisition==='fishing'?'#3192be':'#b97833'}"/>`);
    const home=scene.home;svg.push(`<circle cx="${X(home[0])}" cy="${Y(home[1])}" r="${Math.max(4,1.25*scale)}" fill="#9dc8e4"/>`);
    for(let k=0;k<colors.length;k++){
      let route='';for(let i=1;i<track.length;i++){const r=track[i],prior=track[i-1];if(Math.min(4,Math.floor((r.us/1e6-(day-1)*daySeconds)/daySeconds*5))!==k)continue;
        if(r.position[0]===prior.position[0]&&r.position[1]===prior.position[1])continue;
        route+=`M${X(prior.position[0]).toFixed(2)},${Y(prior.position[1]).toFixed(2)}L${X(r.position[0]).toFixed(2)},${Y(r.position[1]).toFixed(2)}`;
      }svg.push(`<path d="${route}" fill="none" stroke="${colors[k]}" stroke-width="${zoom?1.1:.9}" stroke-opacity=".32"/>`);
    }
    for(const r of actions.filter(r=>r.actor===actor&&r.status==='picked_up'))svg.push(`<circle cx="${X(r.after[0])}" cy="${Y(r.after[1])}" r="5" fill="#fff" stroke="#b02d29" stroke-width="2"/>`);
    if(!zoom)svg.push(`<rect x="${X(center[0]-7)}" y="${Y(center[1]+7)}" width="${14*scale}" height="${14*scale}" fill="none" stroke="#dd3434" stroke-dasharray="4 3"/>`);
    const last=track.at(-1).position;svg.push(`<circle cx="${X(last[0])}" cy="${Y(last[1])}" r="4" fill="#192a38"/>`);
    svg.push('</g>');
    txt(ox+15,oy+height-12,zoom?`集中区画内の歩行 ${count}回 · 図の幅14（座標単位）`:`終了位置 (${last[0].toFixed(2)}, ${last[1].toFixed(2)}) · 図の幅130`,15);
  }
}
txt(28,1015,'青→緑→黄→橙→紫：時間経過　黒点：日末　赤白丸：採取成功　薄青：拠点',17);
txt(28,1040,'1秒ごとの実位置。食料印は配置位置で残量ではありません。地形は物体輪郭の簡略図です。',16);
svg.push('</g></svg>');const source=svg.join('\n');
fs.writeFileSync(path.join(replay,'movement-day9.svg'),source);
sharp(Buffer.from(source)).png().toFile(path.join(replay,'movement-day9.png')).then(()=>{
  fs.writeFileSync(path.join(replay,'movement-figure.json'),JSON.stringify(summaries,null,2));console.log(JSON.stringify(summaries));
}).catch(e=>{console.error(e);process.exitCode=1;});
