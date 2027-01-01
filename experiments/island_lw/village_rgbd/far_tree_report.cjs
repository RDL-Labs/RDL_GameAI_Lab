// Compare completed far runs. Only this audit measures world positions.
const fs = require('node:fs')
const {join} = require('node:path')
const assert = require('node:assert/strict')
const [offDir, onDir, auditDir] = process.argv.slice(2)
assert(offDir && onDir, 'Usage: node far_tree_report.cjs OFF_DIR ON_DIR [ON_AUDIT_DIR]')
const read = (dir, name) => JSON.parse(fs.readFileSync(join(dir, name + '.json'), 'utf8'))
const world = read(offDir, 'world')
assert.deepEqual(read(onDir, 'world'), world, 'Different maps, stock, clock or seed')
const {home, seconds, seed, min_food, camp_radius} = world
const distance = (x,z) => Math.hypot(x-home[0], z-home[1])
const round = n => +n.toFixed(3)
const sum = rows => rows.reduce((a,b)=>a+b,0)
const byItem = rows => Object.fromEntries(Object.entries(Object.groupBy(rows, p=>p.kind))
  .map(([kind,items])=>[kind,items.length]))
const sites = world.sites.filter(s=>s.far>0)
for (const s of world.sites) assert.equal(s.far, distance(s.x,s.z)<min_food ? 0 : s.stock)

function summarize(record) {
  const {label,stats,people,paths,trial,resolved,places} = record
  assert.equal(label, 'far')
  for (const n of [stats.seconds,trial.length,resolved.length]) assert.equal(n,seconds)
  assert.deepEqual(people.map(p=>p.actor), ['npc_a','npc_b','npc_c','npc_d'])
  const residents = people.map(({actor,trips,pickups,deposits,unloaded,maximum_lw},i)=>{
    // A return counts plaza entry even if the same load was carried earlier.
    // Credit storage only once per actual pickup operation.
    const returned = trips.filter(t=>t.arrival!==null)
    const productive = trips.filter(t=>pickups.some(p=>p.t>=t.depart && p.t<=(t.arrival??seconds)))
    const delivered = deposits.flatMap(d=>d.refs)
    assert.equal(delivered.length,unloaded)
    assert.equal(new Set(delivered).size,unloaded)
    const stored = pickups.filter(p=>delivered.includes(p.op))
    assert.equal(stored.length,unloaded)
    const [last_move,x,z] = paths[actor].at(-1)
    assert.deepEqual([x,z],resolved.at(-1).paths[i].at(-1))
    const end = distance(x,z)
    const stationary=Object.groupBy(trial.filter(r=>r.sec>=last_move),r=>r.actions[i])
    return {actor,picks:pickups.length,items:byItem(pickups),outings:trips.length,
      outings_with_pickups:productive.length,returns_after_pickups:productive.filter(t=>t.arrival!==null).length,
      returns:returned.length,loaded_returns:returned.filter(t=>t.load>0).length,
      unloaded,stored_items:byItem(stored),peak_lw:round(maximum_lw),end_lw:round(end),
      outside:end>camp_radius,last_move,after_last_move:Object.fromEntries(
        Object.entries(stationary).map(([k,v])=>[k,v.length])),
      eats:trial.filter(r=>r.actions[i]==='eat').length,
      walk_lw:round(sum(resolved.map(r=>r.travel[i]))),
      observations:places.filter(p=>p.actor===actor).length}
  })
  const total = key=>sum(residents.map(p=>p[key]))
  assert.equal(total('observations'),stats.frames)
  assert.equal(total('picks'),stats.picks)
  assert.equal(total('unloaded'),stats.unloaded)
  return {stats,items:byItem(people.flatMap(p=>p.pickups)),outings:total('outings'),
    outings_with_pickups:total('outings_with_pickups'),returns_after_pickups:total('returns_after_pickups'),
    returns:total('returns'),loaded_returns:total('loaded_returns'),
    outside:residents.filter(p=>p.outside).map(p=>p.actor),people:residents}
}
const before=read(offDir,'far'), after=read(onDir,'far')
const off=summarize(before), on=summarize(after)
assert(!before.landmarks && after.landmarks)
const {actors,choices}=after.landmarks
const totals=Object.fromEntries(Object.keys(actors.npc_a).map(key=>
  [key,sum(Object.values(actors).map(a=>a[key]))]))
assert.equal(totals.captures,on.stats.frames)
assert.equal(totals.selected,choices.length)
assert.equal(totals.context_selected,choices.filter(c=>c.context).length)
for(const p of on.people){
  const a=actors[p.actor]
  assert.equal(a.captures,p.observations)
  assert(a.projected>=a.offered && a.offered>=a.selected)
  assert(a.context>=a.context_offered && a.context_offered>=a.context_selected)
}
const goals=Object.fromEntries(['food','home'].map(goal=>{
  const rows=choices.filter(c=>c.goal===goal)
  return [goal,{selected:rows.length,context:rows.filter(c=>c.context).length,
    channel:rows.filter(c=>c.chunk!==null).length}]
}))
const {isDeepStrictEqual}=require('node:util')
const withoutTimers=({lesson_seconds,foot_seconds,...evidence})=>evidence
function compare(a,b) {
  const keys=['trial','resolved','paths','storage','people','places','approaches']
  const same=Object.fromEntries(keys.map(k=>[k,isDeepStrictEqual(a[k],b[k])]))
  same.acorn_without_timers=isDeepStrictEqual(withoutTimers(a.acorn),withoutTimers(b.acorn))
  return same
}
const firstChange=before.trial.findIndex((t,i)=>!isDeepStrictEqual(t.actions,after.trial[i].actions) ||
  !isDeepStrictEqual(t.positions,after.trial[i].positions))
const same=compare(before,after)
// A separate diagnostic replay may add outcome counts. Never substitute
// its render timings for the two measured trials.
const audit=auditDir?read(auditDir,'far'):after
if(auditDir) {
  assert.deepEqual(read(auditDir,'world'),world)
  assert(Object.values(compare(after,audit)).every(Boolean),'Changed replay events')
  assert.deepEqual(audit.landmarks.choices,choices)
}
function decisions(record) {
  const keys=['recalls','no_reference','references','home_refs','inspected','pose','distinct',
    'ambiguous','insufficient','unfamiliar','conflict','unlocated','no_cue','projected']
  const byActor={}
  for(const [id,row] of Object.entries(record.landmarks.actors)) {
    if (!auditDir && row.no_reference===undefined) return undefined
    for(const [k,n] of Object.entries(actors[id])) {
      if(!k.endsWith('_ns')) assert.equal(row[k],n,id+' '+k)
    }
    assert.equal(row.references,row.distinct+row.ambiguous+row.insufficient+row.unfamiliar+row.conflict+row.unlocated)
    assert(row.no_reference<=row.recalls && row.distinct>=row.no_cue+row.projected)
    byActor[id]=Object.fromEntries(keys.map(k=>[k,row[k]]))
  }
  const sums=Object.fromEntries(keys.map(k=>[k,sum(Object.values(byActor).map(a=>a[k]))]))
  return {separate_replay:!!auditDir,totals:sums,byActor}
}
console.log(JSON.stringify({seed,seconds,min_food,camp_radius,sites:sites.length,
  stock:sum(sites.map(s=>s.far)),nearest_lw:round(Math.min(...sites.map(s=>distance(s.x,s.z)))),
  off,on,time_change_pct:round(100*(on.stats.time/off.stats.time-1)),
  same,first_change_sec:firstChange<0?null:before.trial[firstChange].sec,
  landmarks:{totals,goals,actors,first:choices[0]??null,decisions:decisions(audit)}},null,2))
