// Stage data in the same frame as villagePoint: the hearth is at (0,0),
// north runs up the map and through -Z in the Three scene.
const assert = require('node:assert/strict')
const types = {red_berry_cluster:'berry',red_round_fruit:'fruit',brown_capped_ovoid:'acorn',ridged_shell:'shell'}
module.exports = function extractFarField(world,geometry) {
  const {home,n,cell,extent,surface,min_food,outer_only} = world
  assert.deepEqual(home,[0,6])
  const r=n*cell/2
  assert.deepEqual(extent,[-r,r,6-r,6+r])
  assert.equal(surface.length,n*n)
  const cells=Array.from({length:n},(_,j)=>surface.slice((n-1-j)*n,(n-j)*n).join(''))
  assert(cells.every(row=>row.length===n && /^[356]+$/.test(row)))
  const sites=world.sites.map(({x,z,appearance,stock,far})=>{
    assert(Object.hasOwn(types,appearance),appearance)
    assert(Number.isInteger(far) && far>=0 && far<=stock)
    if(!outer_only && Math.hypot(x,z-6)<min_food) assert.equal(far,0)
    return [2*x,12-2*z,types[appearance],far]
  })
  // The world JSON lists island solids, while the village export also
  // contains the original decorative trunks. Keep one solid per location.
  const solids=new Map()
  function add({x,z,radius,height},kind){
    assert(kind==='rock'||kind==='tree')
    solids.set(x+','+z,[2*x,12-2*z,kind,2*radius,height?2*height:null])
  }
  if(geometry) {
    assert.deepEqual(geometry.layout,world.layout)
    for(const o of geometry.obstacles) {
      if(o.kind==='rock'||(o.kind==='tree'&&!o.forage)) add(o,o.kind)
    }
  }
  const count=solids.size
  for(const o of world.obstacles){
    if(!solids.has(o.x+','+o.z)) add(o,({1:'tree',2:'rock'})[o.kind])
  }
  if(geometry) assert.equal(solids.size-count,world.added)
  return {cells,cell:2*cell,sites,solids:[...solids.values()]}
}
