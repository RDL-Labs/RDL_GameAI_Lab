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
function villageTrack(frames) {
  const facing=[.45,.45,-.45,-.45];
  return frames.map(frame=>{
    return frame.positions.map((point,i)=>{
      const [x,z]=villagePoint(point);
      const next=frames[frame.sec+1] || frame;
      const [u,v]=villagePoint(next.positions[i]);
      const dx=u-x, dz=v-z, distance=Math.hypot(dx,dz);
      if(distance>.001) facing[i]=Math.atan2(dx,dz);
      return {x,z,dx,dz,angle:facing[i],speed:Math.min(1,distance*1.5),
        action:frame.actions[i],active:frame.active[i]};
    });
  });
}
