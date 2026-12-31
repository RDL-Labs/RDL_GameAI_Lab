// Recorded village only. A sweep uses the same body radius as movement_clear.
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const dir = path.resolve(__dirname,'../../../outputs/village-obstacles');
const read = name => JSON.parse(fs.readFileSync(path.join(dir,name+'.json'),'utf8'));
const run = read('connected'), {obstacles} = read('geometry');
const {margin,geometry_sha} = read('parameters');
assert.equal(run.geometry_sha,geometry_sha);
const actor = run.people.findIndex(p=>p.actor==='npc_a');
const start = run.people[actor].deposits.at(-1).t;
const poses = read('connected-views').filter(r=>r.actor==='npc_a' && r.sec>=start && r.method==='personal_house_return');
const steps = run.resolved.map(frame=>frame.paths[actor]);
const solid = obstacles.filter(o=>o.solid);
const wall = i=>solid.find(o=>o.id==='house:A:'+i);
// Opposite samples of the circular wall and the middle of its opening.
const midpoint = (a,b)=>[(a.x+b.x)/2,(a.z+b.z)/2];
const house = midpoint(wall(4),wall(24)), door = midpoint(wall(4),wall(38));
function clearance([x,z],[u,v]){
  const dx=u-x, dz=v-z;
  return Math.min(...solid.map(o=>{
    const t=Math.max(0,Math.min(1,((o.x-x)*dx+(o.z-z)*dz)/(dx*dx+dz*dz)));
    return Math.hypot(x+t*dx-o.x,z+t*dz-o.z)-o.radius-margin;
  }));
}
const straight = poses.filter(r=>clearance(r.p,house)>0);
module.exports={actor, start, run, poses, steps, solid, house, door, clearance, margin, straight, wall, read, dir};
