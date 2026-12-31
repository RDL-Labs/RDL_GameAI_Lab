// Summarize outcomes only from actual steps and accepted receipt IDs.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const dir=process.argv[2];
const read=name=>JSON.parse(fs.readFileSync(path.join(dir,name+'.json')));
const {conditions,rows}=read('timing');
// Optional, offline only. The geometric check uses initial stock, so it
// cannot by itself establish visibility or remaining supplies at that time.
const pathArg=process.argv.find(s=>s.startsWith('--input='));
const initial=[];
if(pathArg){
  const bytes=fs.readFileSync(pathArg.slice('--input='.length));
  assert.equal(require('node:crypto').createHash('sha256').update(bytes).digest('hex'),conditions.source_sha);
  initial.push(...JSON.parse(bytes).scene.food.filter(f=>f.stock>0));
}
assert.equal(rows.length,2*conditions.repeat);
const count=(list,where)=>list.filter(where).length;
const actors={};
for(const mode of ['control','image']){
  const raw=read(mode),views=read(mode+'-views');
  for(const key of ['seconds','seed','geometry_sha','source_sha','layout'])
    assert.deepEqual(raw[key],conditions[key]);
  assert.equal(raw.trial.length,raw.seconds);
  assert.equal(raw.resolved.length,raw.seconds);
  assert.equal(views.length,raw.trial.reduce((n,r)=>n+r.active.filter(Boolean).length,0));
  for(const row of rows.filter(x=>x.enabled===(mode==='image'))){
    assert.equal(row.frames,views.length);
    if(row.name!==mode){
      const next=read(row.name);
      for(const k of ['trial','resolved','people','storage','training'])
        assert.deepEqual(next[k],raw[k],mode+' '+k);
      assert.deepEqual(read(row.name+'-views'),views);
    }
  }
  actors[mode]=raw.people.map((p,index)=>{
    const samples=views.filter(s=>s.a===p.actor);
    const storage=raw.storage.filter(s=>s.actor===p.actor);
    const actions={};
    let moved=0,blocked=0;
    for(const [sec,row] of raw.trial.entries()){
      const key=row.actions[index];
      actions[key]=(actions[key]||0)+1;
      const points=raw.resolved[sec].paths[index];
      const step=points.some(([x,z])=>Math.hypot(x-points[0][0],z-points[0][1])>1e-8);
      if(step)moved++;
      else if(['walk','run','climb'].includes(key))blocked++;
    }
    const ids=p.deposits.flatMap(d=>d.refs);
    assert.equal(new Set(ids).size,ids.length);
    assert.equal(ids.length,p.unloaded);
    assert.ok(ids.every(id=>p.pickups.some(pick=>pick.op===id)));
    assert.equal(count(storage,r=>r.status==='picked_up'),p.pickups.length);
    const eaten=count(storage,r=>r.action==='eat' && r.status==='ate');
    const held=storage.at(-1)?.held??0;
    assert.equal(eaten+held+p.unloaded,p.pickups.length);
    const failedPicks=count(storage,r=>r.action==='pickup' && r.status!=='picked_up');
    if(initial.length && mode==='image'){
      let nearest=Infinity,sec=null;
      for(const t of raw.trial){
        if(!t.active[index])continue;
        const [x,z]=t.positions[index];
        for(const f of initial){
          const distance=Math.hypot(f.x-x,f.z-z);
          if(distance<nearest){nearest=distance;sec=t.sec;}
        }
      }
      console.log(p.actor, 'closest initially stocked site', nearest, 'LW at', sec, 's');
    }
    return {actor:p.actor,actions,moved,stationaryMoves:blocked,views:samples.length,
      eaten,held,failedPicks,
      foodViews:count(samples,s=>s.food>0),firstFood:samples.find(s=>s.food>0)?.sec??null,
      hearthViews:count(samples,s=>s.flame),peerViews:count(samples,s=>s.peers>0),
      trips:p.trips,arrived:count(p.trips,t=>t.arrival!==null),
      loaded:count(p.trips,t=>t.arrival!==null&&t.load>0),
      harvested:p.pickups.map(({t,kind})=>[t,kind]),unloaded:p.unloaded,
      deposits:p.deposits.map(d=>[d.t,d.refs.length]),maxRadius:+p.maximum_lw.toFixed(3)};
  });
  console.table(actors[mode].map(r=>({actor:r.actor,moved:r.moved,stuck:r.stationaryMoves,
    views:r.views,food:r.foodViews,home:r.hearthViews,peer:r.peerViews,
    trips:r.trips.length,returned:r.arrived,loaded:r.loaded,picked:r.harvested.length,stored:r.unloaded})));
}
const summary={conditions,rows,actors};
console.table(rows.map(({name,time,compile,render,read,frames,focus,write_time})=>
  ({name,time,compile,render,read,frames,focus,write_time})));
const json=JSON.stringify(summary,null,2)+'\n';
if(process.argv[3]==='--check')assert.equal(fs.readFileSync(path.join(__dirname,'comparison.json'),'utf8').replaceAll('\r\n','\n'),json);
else fs.writeFileSync(path.join(dir,'comparison.json'),json);
