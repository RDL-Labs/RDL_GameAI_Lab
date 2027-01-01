// Read completed trials only. Positions are the audit reference, not an input to place recall.
const fs = require('node:fs')
const {join} = require('node:path')
const assert = require('node:assert/strict')
const [directory, prefix, outerDir] = process.argv.slice(2)
const read = (dir, file) => JSON.parse(fs.readFileSync(join(dir, file + '.json'), 'utf8'))
const world = read(directory, 'world')
const {home, camp_radius: radius, min_food: far, old_extent: old} = world
const distance = (x,z) => Math.hypot(x-home[0], z-home[1])
const outsideOld = (x,z) => x<old[0] || x>=old[1] || z<old[2] || z>=old[3]
const round = x => +x.toFixed(3)
// Match the 16 LW outside control used in the five-placement probe.
const exterior = 16
const counts = rows => Object.fromEntries(['inside','outside','unknown'].map(
  state => [state,rows.filter(r=>r.state===state).length]))
const sum = rows => rows.reduce((a,b)=>a+b,0)
const first = (rows, test) => rows.find(test)?.sec ?? null
function observe(record, person, i) {
  const {actor,pickups,trips,unloaded} = person
  const path = record.paths[actor]
  const walked = path.map(([sec,x,z]) => ({sec,d:distance(x,z),outer:outsideOld(x,z)}))
  const peak = walked.reduce((a,b)=>a.d>=b.d?a:b)
  assert(Math.abs(peak.d-person.maximum_lw)<1e-9)
  const scans = record.places.filter(p=>p.actor===actor).map(p=>{
    const frame = record.trial[p.sec]
    assert.equal(frame.sec,p.sec)
    return {...p,d:distance(...frame.positions[i])}
  })
  const reach = walked.find(s=>s.d>=far)
  const after = reach ? scans.filter(p=>p.sec>=reach.sec) : []
  const falseInside = scans.filter(s=>s.d>=exterior && s.state==='inside')
  const timeline = reach ? {
    reach: reach.sec,
    last_flame_before: scans.filter(p=>p.sec<reach.sec && p.flame!==null).at(-1)?.sec ?? null,
    first_inside_estimate: first(after,p=>p.state==='inside'),
    first_village_entry: first(walked,p=>p.sec>reach.sec && p.d<=radius),
    flame_again: first(after,p=>p.flame!==null),
    next_return: trips.find(t=>t.arrival>reach.sec)?.arrival ?? null,
    next_unload: person.deposits.find(s=>s.t>reach.sec)?.t ?? null,
  } : null
  const storage = record.storage.filter(p=>p.actor===actor)
  const unavailable = storage.filter(p=>p.action==='deposit' && p.status==='unavailable')
  const byTime = new Map(scans.map(scan=>[scan.sec,scan]))
  const apparent = unavailable.filter(row=>{
    const scan = byTime.get(row.sec)
    return scan?.flame!=null && scan.flame<=world.near && scan.d>world.near
  })
  const firstMiss = byTime.get(apparent[0]?.sec)
  const delivered = person.deposits.flatMap(d=>d.refs)
  assert.equal(new Set(delivered).size,unloaded)
  assert(delivered.every(ref=>pickups.some(p=>p.op===ref)))
  const lastMove = walked.at(-1).sec
  const tail = record.trial.slice(lastMove).map(frame=>frame.actions[i])
  return {actor,peak_lw:round(peak.d),peak_sec:peak.sec,end_lw:round(walked.at(-1).d),
    last_move:lastMove,after_last_move:Object.fromEntries(Object.entries(Object.groupBy(tail,a=>a)).map(([k,v])=>[k,v.length])),
    ate:storage.filter(p=>p.status==='ate').map(p=>p.sec+1),
    unavailable_deposits:unavailable.length,flame_near_but_out_of_reach:apparent.length,
    first_miss:firstMiss?{sec:firstMiss.sec,observed_lw:firstMiss.flame,actual_lw:firstMiss.d}:null,
    deposited_pickup_times:pickups.filter(p=>delivered.includes(p.op)).map(p=>p.t),
    first_outer:first(walked,s=>s.outer),walk_lw:round(sum(record.resolved.map(s=>s.travel[i]))),
    first_false_inside_16:falseInside[0]??null,
    trips:trips.length,returns:trips.filter(t=>t.arrival!==null).length,
    loaded_returns:trips.filter(t=>t.arrival!==null && t.load>0).length,unloaded,
    pickups:pickups.map(p=>[p.t,p.kind,round(distance(p.x,p.z))]),timeline,
    observations:scans.length,within:counts(scans.filter(s=>s.d<=radius)),
    fringe:counts(scans.filter(s=>s.d>radius && s.d<exterior)),
    outside_16:counts(scans.filter(s=>s.d>=exterior)),outside_48:counts(scans.filter(s=>s.d>=far)),
    furthest_inside_lw:round(Math.max(0,...scans.filter(s=>s.state==='inside').map(s=>s.d)))}
}
function summarize(name,dir=directory,fieldWorld=world) {
  const record = read(dir,name)
  assert.equal(record.label,name)
  assert.equal(record.stats.seconds,world.seconds)
  assert.equal(record.trial.length,world.seconds)
  assert.equal(record.resolved.length,world.seconds)
  if (prefix && name!=='outer') {
    const prev = read(prefix,name)
    assert(prev.stats.seconds<world.seconds)
    for (const key of ['trial','resolved','places','storage','approaches']) {
      const before = record[key].filter((row,i)=>(row.sec??i)<prev.stats.seconds)
      assert.deepEqual(before,prev[key],name+' prefix '+key)
    }
  }
  const people = record.people.map((p,i)=>observe(record,p,i))
  assert.equal(sum(people.map(p=>p.observations)),record.stats.frames)
  assert.equal(sum(people.map(p=>p.pickups.length)),record.stats.picks)
  assert.equal(sum(people.map(p=>p.unloaded)),record.stats.unloaded)
  const field = name==='ordinary'?'stock':'far'
  const sites = fieldWorld.sites.filter(s=>s[field]>0)
  return {sites:sites.length,stock:sum(sites.map(s=>s[field])),
    nearest_lw:round(Math.min(...sites.map(s=>distance(s.x,s.z)))),
    stats:record.stats,people}
}
for (const s of world.sites) assert.equal(s.far,distance(s.x,s.z)<far?0:s.stock)
if (prefix) {
  const {seconds,...earlier} = read(prefix,'world')
  assert.deepEqual({outer_only:false,...earlier,seconds:world.seconds},{outer_only:false,...world})
}
const report = {...world,exterior,matched_prefix_seconds:prefix?read(prefix,'world').seconds:null,
  ordinary:summarize('ordinary'),far:summarize('far')}
if (outerDir) {
  const outer = read(outerDir,'world')
  assert.deepEqual(outer,{...world,outer_only:true,sites:world.sites.map(s=>({...s,far:outsideOld(s.x,s.z)?s.stock:0}))})
  report.outer = summarize('outer',outerDir,outer)
}
for (const key of ['surface','sites','obstacles','layout','outer_only']) delete report[key]
fs.writeFileSync(join(directory,'report.json'),JSON.stringify(report,null,2)+'\n')
for (const run of [report.ordinary,report.far,report.outer].filter(Boolean)) {
  console.log(run.sites,run.stock,run.stats.time,run.stats.picks,run.stats.unloaded)
  for (const p of run.people) console.log(p.actor,p.peak_lw,p.end_lw,p.pickups,p.returns,p.trips,p.unloaded,
    p.fringe.inside,p.outside_16,p.outside_48,p.timeline)
}
