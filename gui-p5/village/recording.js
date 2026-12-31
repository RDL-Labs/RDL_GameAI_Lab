// Match village_report.jl. This is an observer metric, not a recognition
// signal or a conversation. LW +z is north, Three +z faces the camera.
function villagePoint([x,z]) {
  return [2*x, 12-2*z];
}

function villageEncounters(frames) {
  const pairs=[[0,1],[0,2],[0,3],[1,2],[1,3],[2,3]];
  const meetings=[];
  const met=pairs.map(()=>false);
  for(const frame of frames) {
    if(frame.sec===0) continue;
    pairs.forEach(([i,j],k)=>{
      const [x,z]=frame.positions[i], [u,v]=frame.positions[j];
      if(Math.hypot(x,z-6)>6 || Math.hypot(u,v-6)>6 || Math.hypot(x-u,z-v)>1.25){
        met[k]=false;
      } else if(frame.sight[k]===3 && !met[k]){
        meetings.push({sec:frame.sec,i,j});
        met[k]=true;
      }
    });
  }
  return meetings;
}

// A read-only source. Interpolation is for rendering between recorded ticks.
// Facing is inferred from displacement, never used to compute sight.
function villageFacing(){return [.45,.45,-.45,-.45];}
function villageTrack(frames,finalPositions,facing=villageFacing()) {
  const track=frames.map(frame=>{
    return frame.positions.map((point,i)=>{
      function segment(from,to,start=0,duration=1) {
        const [x,z]=villagePoint(from), [u,v]=villagePoint(to);
        const dx=(u-x)/duration, dz=(v-z)/duration, speed=Math.hypot(dx,dz);
        if(speed>.001) facing[i]=Math.atan2(dx,dz);
        return {start,x,z,dx,dz,angle:facing[i],speed:Math.min(1,speed*1.5),
          action:frame.actions[i],active:frame.active[i]};
      }
      if(frame.motion){
        const {times,paths}=frame.motion;
        const segments=times.slice(0,-1).map((t,k)=>
          segment(paths[i][k],paths[i][k+1],t,times[k+1]-t));
        return {...segments[0],segments};
      }
      const next=frames[frame.sec+1]?.positions || finalPositions || frame.positions;
      return segment(point,next[i]);
    });
  });
  // The terminal pose has no new action, observation or sight record.
  if(finalPositions)track.push(finalPositions.map((point,i)=>{
    const [x,z]=villagePoint(point);
    return {x,z,angle:facing[i],speed:0,action:null,active:false};
  }));
  return track;
}

// Stop or turn at the recorded contact time, even when seeking backwards.
function villagePose(state,phase) {
  const part=state.segments?.findLast(s=>s.start<=phase) || state;
  if(part.start==null)return part; // terminal pose
  const dt=phase-part.start;
  return {...part,x:part.x+part.dx*dt,z:part.z+part.dz*dt};
}

// Visual gestures occupy [t-1,t) of the original action. The outcome and
// counters below still become public at t. Never mutate a recorded frame.
function villageActivities({frames,people,cognition}) {
  return people.map(({actor,pickups,deposits,failures=[]})=>{
    const byOp=new Map(pickups.map(p=>[p.op,p.kind]));
    const receipts=new Map();
    for(const {t,kind} of pickups)receipts.set(t-1,{action:'pickup',item:kind});
    for(const {t,refs} of deposits){
      if(!refs.length)continue;
      const items=new Set(refs.map(op=>byOp.get(op)));
      receipts.set(t-1,{action:'deposit',item:items.size===1 ? byOp.get(refs[0]) : null});
    }
    return {frames,changes:cognition?.[actor]??[],failures,receipts};
  });
}

function villageLatest(rows,sec) {
  let lo=0,hi=rows.length;
  while(lo<hi){
    const mid=(lo+hi)>>>1;
    if(rows[mid].sec<=sec)lo=mid+1;
    else hi=mid;
  }
  return rows[lo-1];
}

// Observer-only timings, in seconds on the recording clock. One brief beat
// for surprise followed by enough time to see the shape at normal speed.
const approachCueTime={alert:.45,hold:1.2,pop:.16,fade:.2};
const approachFoods=new Map([
  ['brown_capped_ovoid','ドングリ'],['red_berry_cluster','木苺'],
  ['red_round_fruit','果実'],['ridged_shell','貝']
]);
function villageCue(person,seconds) {
  const entry=person.approaches && villageLatest(person.approaches,seconds);
  if(!entry)return null;
  const {alert,hold,pop,fade}=approachCueTime;
  const change=entry.sec+alert,finish=entry.sec+(alert+hold);
  if(seconds>=finish)return null;
  const noticed=seconds>=change;
  const icon=noticed ? approachFoods.get(entry.appearance) : '！';
  if(!icon)return null;
  const phase=Math.min(1,(seconds-(noticed?change:entry.sec))/pop);
  return {icon,phase,opacity:Math.min(1,(finish-seconds)/fade)};
}

function villageActivity(index,actorIndex,seconds) {
  const {frames,changes,failures,receipts}=index[actorIndex];
  const sec=Math.floor(seconds);
  // Independent of playback order, including backwards scrubbing. At the
  // terminal pose retain the last state but never start a new gesture.
  const state=villageLatest(changes,sec)?.state??null;
  const action=frames[sec]?.actions[actorIndex];
  if(action!=='pickup' && action!=='deposit')return {state,gesture:null};
  const receipt=receipts.get(sec);
  const success=receipt?.action===action ? true : sec<villageLatest(failures,sec)?.end ? false : null;
  return {state,gesture:{phase:seconds-sec,item:success ? receipt.item??null : null,success}};
}

// Receipts belong to the end of an LW step. Never infer an outcome from
// the selected action, current position, or initial food on the map.
function villageOutcomes(people) {
  const events=[];
  people.forEach(({trips,pickups,deposits},i)=>{
    const byOp=new Map(pickups.map(p=>[p.op,p]));
    for(const {depart,arrival,load} of trips){
      events.push({i,sec:depart,kind:'depart',text:'食料を探しに出発'});
      if(arrival!=null)events.push({i,sec:arrival,kind:'return',
        text:load ? '食料'+load+'個を持ち帰る' : '手ぶらで帰還'});
    }
    for(const p of pickups)
      events.push({i,sec:p.t,kind:'pickup',text:p.kind+'1個を採取'});
    for(const {t,refs} of deposits){
      const sources=refs.map(ref=>byOp.get(ref));
      const counts=new Map();
      for(const p of sources)counts.set(p.kind,(counts.get(p.kind)||0)+1);
      const items=Array.from(counts,([name,n])=>name+n+'個').join('・');
      events.push({i,sec:t,kind:'deposit',text:items+'を荷下ろし',sources});
    }
  });
  return events.sort((a,b)=>a.sec-b.sec || a.i-b.i);
}

function villageProgress(events,sec,actor) {
  let picked=0,unloaded=0,latest=null,prev=null,next=null;
  for(const event of events){
    if(actor>=0 && event.i!==actor)continue;
    if(event.sec>sec){next=event;break;}
    if(event.sec<sec)prev=event;
    latest=event;
    if(event.kind==='pickup')picked++;
    if(event.kind==='deposit')unloaded+=event.sources.length;
  }
  return {picked,unloaded,latest,prev,next};
}
