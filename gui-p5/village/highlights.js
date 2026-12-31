// Replay only. Angles, framing and pauses do not feed back into LW.
function villageInterior(x,z,home) {
  // Radius 0.6 LW at two scene units/LW. The doorstep itself is outside.
  return Math.hypot(x-home.x,z-home.z)<1.2-1e-7;
}

function villageHighlights(recording,index=villageActivities(recording)) {
  const shots=[], {people,cognition,layout,frames}=recording;
  // Prefer a short continuous shot containing a recorded approach and a
  // pickup of that kind. The edit does not identify a particular fruit.
  const maxLeadSeconds=6;
  const entries=people.flatMap(({pickups,approaches=[]},i)=>pickups.map(p=>{
    const cue=villageLatest(approaches,p.t-1);
    const discovery=cue && p.t-cue.sec<=maxLeadSeconds && approachFoods.get(cue.appearance)===p.kind;
    return {...p,i,notice:discovery ? cue.sec : null};
  }));
  entries.sort((a,b)=>Number(b.kind==='ドングリ')-Number(a.kind==='ドングリ')||
    Number(b.notice!==null)-Number(a.notice!==null)||a.i-b.i||a.t-b.t);
  const shown=new Set();
  const name=i=>String.fromCharCode(65+i);
  function clip(i,title,start,end,speed,cover,view,orbit=0,discovery=false) {
    shots.push({i,title,start:Math.max(0,start),end:Math.min(end,frames.length),
      speed,cover,view,orbit,discovery});
  }
  for(const {kind,i,t,notice} of entries){
    if(shown.has(kind))continue;
    shown.add(kind);
    clip(i,name(i)+'　'+kind+(['木苺','果実'].includes(kind)?'を摘む':'を拾う'),
      notice??t-1.68,t+.26,notice===null?.4:.6,notice===null?t-.26:notice+.8,
      'reach',kind==='ドングリ'?(notice===null?-1.12:.36):.48,notice!==null);
  }
  const store=people.flatMap(({deposits},i)=>deposits.map(d=>({...d,i})))
    .filter(d=>d.refs.length).sort((a,b)=>b.refs.length-a.refs.length||a.t-b.t)[0];
  if(store)clip(store.i,name(store.i)+'　荷物を下ろす',store.t-1.88,store.t+.35,.5,store.t-.53,'reach',.48);
  if(!layout||!cognition)return shots;
  const homes=villageSites(layout);
  const inside=(i,t)=>villageInterior(...villagePoint(frames[t].positions[i]),
    {x:homes[name(i)][0],z:homes[name(i)][1]});
  // Locate a real entrance from the track. Never infer home from inactivity.
  for(const [i,{actor}] of people.entries()){
    let t=cognition[actor]?.find(c=>c.state==='house_pause')?.sec;
    if(!t||!inside(i,t))continue;
    while(t>0&&inside(i,t-1))t--;
    if(t>0){
      clip(i,name(i)+'　家に帰る',t-3.5,t+1.5,1,t+.6,'door');
      break;
    }
  }
  // End on a shared home scene only if the recording contains one.
  const together=state=>frames.findIndex((_,t)=>people.every((p,i)=>
    villageActivity(index,i,t).state===state && inside(i,t)));
  const home=together('house_pause'), sleep=together('sleeping');
  if(home>=0)clip(-1,'みんなの家に明かりがともる',home-2.5,home+1,1,home+.5,'village');
  if(sleep>=0)clip(-1,'村のおやすみ',sleep-4,sleep+1,1,sleep+.5,'night');
  return shots;
}
