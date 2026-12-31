// All geometry here is post hoc. Never give a target, route or opening to LW.
const assert=require('node:assert/strict');
const fs=require('node:fs'), path=require('node:path');
const {actor,start,run,poses,steps,solid,house,door,clearance,margin,straight,wall,read,dir}=
    require('./house_a_geometry.cjs');
const trace=read('house-a');
const distance=([x,z],q=house)=>Math.hypot(x-q[0],z-q[1]);
const dot=(p,q)=>p[0]*q[0]+p[1]*q[1];
const delta=(p,q)=>[p[0]-q[0],p[1]-q[1]];
const heading=deg=>[Math.sin(deg*Math.PI/180),Math.cos(deg*Math.PI/180)];
const move=(p,u,d)=>p.map((x,i)=>x+d*u[i]);
// First intersection on a half-line. Used for the obstruction IDs and to
// stop at the near edge of the arrival circle rather than beyond the goal.
function entry(p,u,center,r){
    const v=delta(center,p), along=dot(v,u);
    const discriminant=r*r-(dot(v,v)-along*along);
    if(discriminant<0 || along+Math.sqrt(discriminant)<0) return Infinity;
    return Math.max(0,along-Math.sqrt(discriminant));
}
function firstHit(p,u){
    let d=Infinity,id=null;
    for(const o of solid){
        const s=entry(p,u,[o.x,o.z],o.radius+margin);
        if(s<d){d=s;id=o.id;}
    }
    return {d,id};
}
const rounded=n=>typeof n==='number'?Number(n.toFixed(5)):n;
const rows=[],crossings=[],near=[],half=[],arrival=[],openToHouse=[],sight=[];
let probes=0,clear=0,short=0;
const axis=delta(door,house), normal=[axis[1],-axis[0]];
const jamb=[wall(4).x,wall(4).z], across=delta([wall(38).x,wall(38).z],jamb);
const cross=(a,b)=>a[0]*b[1]-a[1]*b[0];
// Intersect each recorded visual prefix with the segment joining the two
// doorposts. Do not inflate visual rays to the width of a walking body.
function throughDoor(p,u,length){
    const denom=cross(u,across), v=delta(jamb,p);
    if(denom===0) return false;
    const t=cross(v,across)/denom, k=cross(v,u)/denom;
    return t>0 && t<length && k>0 && k<1;
}
assert.deepEqual(run.trial.slice(start,379).map(t=>t.actions[actor]),['rest','rest','rest']);
assert.equal(trace.length,run.seconds-379);
for(const [i,c] of trace.entries()){
    const {sec,chosen,refined,peer}=c;
    assert.equal(sec,379+i);
    const obs=poses.find(r=>r.sec===sec), {p,heading:yaw}=obs;
    const step=steps[sec], q=step.at(-1);
    assert.deepEqual(p,step[0]);
    assert.equal(obs.method,'personal_house_return');
    assert(Math.abs(distance(p)-c.distance)<1e-8);
    assert.equal(peer.heading,refined); // no near redirect succeeded in this replay
    if(obs.prior){
        near.push(sec);
        assert(c.distance<=1.25 && clearance(p,move(p,heading(yaw+c.center),.5))<=0);
    }else assert(c.distance>1.25);
    for(let j=1;j<step.length;j++){
        const u=delta(step[j],step[j-1]), rate=dot(u,normal);
        if(rate===0) continue;
        const t=dot(delta(house,step[j-1]),normal)/rate;
        if(t<0 || t>=1) continue;
        const at=move(step[j-1],u,t);
        if(dot(delta(at,house),axis)>0) crossings.push([sec,rounded(distance(at))]);
    }
    const directions={};
    for(const [j,d] of c.directions.entries()){
        const u=heading(yaw+d.angle),hit=firstHit(p,u);
        assert.equal(d.angle,obs.probes[j].angle);
        assert.equal(hit.d>1,d.clear);
        assert.equal(d.clear,obs.probes[j].clear);
        probes++;
        clear+=Number(d.clear);
        short+=Number(hit.d>.5);
        directions['remaining_'+d.angle]=d.clear?d.remaining:hit.id;
        if(entry(p,u,house,.48)<hit.d) arrival.push([sec,d.angle]);
        const stop=move(p,u,.5);
        if(hit.d>.5 && distance(stop)<=1.25 && clearance(stop,house)>0)
            half.push([sec,d.angle,rounded(hit.d),hit.id,rounded(distance(stop))]);
    }
    assert(Array.isArray(c.openings));
    const openings=c.openings;
    const through=c.rays.filter(r=>throughDoor(p,heading(yaw+r.angle),r.distance));
    for(const r of through){
        const u=heading(yaw+r.angle);
        const hit=solid.find(o=>o.id.startsWith('house:A:') &&
            Math.abs(entry(p,u,[o.x,o.z],o.radius)-r.distance)<1e-7);
        assert(r.status==='hit' && hit);
        sight.push([sec,r.angle,rounded(r.distance),hit.id]);
    }
    for(const o of openings){
        const u=heading(yaw+o.angle);
        if(entry(p,u,house,.48)<firstHit(p,u).d) openToHouse.push([sec,o.angle]);
    }
    const final=peer.heading+peer.turn;
    const option=peer.options.find(x=>x.turn===peer.turn && x.pace===peer.pace);
    assert(!peer.options.length || option);
    if(distance(q,p)>0) assert(distance(q,move(p,heading(yaw+final),distance(q,p)))<1e-7);
    if(sec===510){
        const u=heading(yaw+78.75), range=entry(p,u,house,.48);
        assert(range<1 && firstHit(p,u).d>1);
        const other=peer.options.find(x=>x.pace===1 && peer.heading+x.turn===78.75);
        assert(other && option.score>other.score && peer.turn===0);
        console.log({sec,range,kept:option.score,alternative:other.score});
    }
    rows.push({sec,x:p[0],z:p[1],yaw,center_distance:c.distance,center_angle:c.center,
        clear_to_center:clearance(p,house)>0,direct_attempt:!!obs.prior,openings:openings.length,
        through_door_deg:through.map(r=>r.angle).join('|'),
        ...directions,chosen,rho:c.rho,refined,potential:c.potentials.find(x=>x.angle===refined)?.total,
        peer_turn:peer.turn,peer_score:option?.score,peer_H:option?.H,peer_penalty:option?.penalty,
        final,travel:run.resolved[sec].travel[actor],next_distance:distance(q)});
}
assert.deepEqual(straight.map(o=>o.sec),[382,428,510,548,549,591,592]);
assert.deepEqual(near,[385,387,389,400,511,513]);
assert.equal(crossings.length,8);
assert(crossings.every(([,d])=>d>1.25));
assert.deepEqual(arrival,[]);
assert.deepEqual(openToHouse,[]);
assert.equal(sight.length,33);
assert.equal(rows.filter(r=>r.through_door_deg!=='').length,26);
assert.deepEqual(half.map(([sec,angle])=>[sec,angle]),
    [[384,90],[427,-45],[511,90],[548,45],[567,0],[590,-45],[592,-90]]);
assert(half.every(h=>h[2]<=1));
// Successful controls in the same recording. Positions are evaluated before
// a step. Arrival is measured after committing the last step.
const views=read('connected-views');
for(const [id,center,sec] of [['npc_b',[-2.8,3.2],284],['npc_d',[2.8,3.2],443]]){
    const k=run.people.findIndex(p=>p.actor===id);
    const pose=t=>views.find(r=>r.actor===id && r.sec===t);
    assert(distance(pose(sec-1).p,center)>1.25 && clearance(pose(sec-1).p,center)>0);
    for(const t of [sec,sec+1]){
        const {p,prior,q}=pose(t);
        assert(prior && distance(p,center)<=1.25 && clearance(p,center)>0);
        assert(Math.abs(cross(delta(q,p),delta(center,p)))<1e-7);
    }
    assert(distance(run.resolved[sec+1].paths[k].at(-1),center)<=.48+1e-8);
}
const width=Math.hypot(wall(4).x-wall(38).x,wall(4).z-wall(38).z)-wall(4).radius-wall(38).radius-2*margin;
console.log({probes,clear,short,width,near,crossings,half,openToHouse,
    sightCount:sight.length,sightAtDoor:sight.filter(([sec])=>sec===510 || sec===511),
    openings:rows.filter(r=>r.openings).length,
    stalled:rows.filter(r=>!r.travel).map(r=>r.sec),peerTurns:rows.filter(r=>r.peer_turn).length,
    distance:rows.reduce((n,r)=>n+r.travel,0)});
const csv=[Object.keys(rows[0]),...rows.map(row=>Object.values(row).map(rounded))];
fs.writeFileSync(path.join(dir,'house-a.csv'),csv.map(line=>line.join(',')).join('\n')+'\n');
