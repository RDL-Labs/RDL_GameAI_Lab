// This page is served only by live.cjs. The stream carries completed
// trajectories and private perceptions. It has no control channel to Julia.
function villageFeed(header){
  const people=['npc_a','npc_b','npc_c','npc_d'].map(actor=>
    ({actor,trips:[],pickups:[],deposits:[],approaches:[]}));
  const resident=new Map(people.map(p=>[p.actor,p]));
  const cognition=Object.fromEntries(people.map(p=>[p.actor,[]]));
  const frames=[],track=[],facing=villageFacing();
  const recording={...header,layout:villageLayout(header.layout),cognition,frames,people};
  const feed={recording,track,done:false,append};
  function append(row){
    if(feed.done)throw Error('Already finished');
    if(row.done){
      if(row.seconds!==frames.length || row.seconds!==header.seconds)throw Error('Incomplete day');
      feed.done=true;
      return false;
    }
    const {sec,positions,actions,active,sight,times,paths,states}=row;
    if(sec!==frames.length || sec>=header.seconds || paths.length!==people.length)
      throw Error('Unexpected frame '+sec);
    const frame={sec,positions,actions,active,sight,motion:{times,paths}};
    if(row.gaze)frame.gaze=row.gaze;
    const end=paths.map(path=>path.at(-1));
    const [step,terminal]=villageTrack([frame],end,facing);
    frames.push(frame);
    recording.finalPositions=end;
    track[sec]=step;
    track[sec+1]=terminal;
    for(const [i,state] of states.entries()){
      const history=cognition[people[i].actor];
      if(history.at(-1)?.state!==state)history.push({sec,state});
    }
    let event=false;
    for(const field of ['approaches','pickups','deposits']){
      for(const {actor,...entry} of row[field]){
        resident.get(actor)[field].push(entry);
        event=true;
      }
    }
    return event;
  }
  return feed;
}

async function watchLiveVillage(start){
  const startup=document.getElementById('startup');
  const status=document.getElementById('feedStatus');
  document.body.classList.add('connecting');
  startup.textContent='四軒村の実行を待っています…';
  // A single outstanding request. Never advance the byte offset on partial
  // JSON lines, an unavailable producer or a disconnected spectator.
  // Viewer-only. Check several times per alert, drain large backlogs immediately.
  const pollMs=150,backlogBytes=128*1024;
  const wait=()=>new Promise(resolve=>setTimeout(resolve,pollMs));
  let offset=0,feed,refresh;
  try{
    while(!feed?.done){
      const response=await fetch('/frames?offset='+offset,{cache:'no-store'});
      if(response.status===204){
        await wait();
        continue;
      }
      if(!response.ok)throw Error('Live feed '+response.status);
      const bytes=await response.arrayBuffer();
      const rows=new TextDecoder().decode(bytes).trimEnd().split('\n');
      if(!feed){
        feed=villageFeed(JSON.parse(rows.shift()));
        startup.textContent='村の最初の1秒を計算中…';
      }
      let changed=false;
      for(const line of rows)changed=feed.append(JSON.parse(line))||changed;
      offset+=bytes.byteLength;
      if(!refresh && feed.track.length){
        refresh=start(feed.recording,feed);
        document.body.classList.remove('connecting');
        if(!refresh)return;
      }else if(refresh)refresh(changed);
      if(!feed.done && bytes.byteLength<backlogBytes)await wait();
    }
  }catch(error){
    console.error(error);
    (refresh?status:startup).textContent='受信中断　接続先を確認して再読み込み';
  }
}
