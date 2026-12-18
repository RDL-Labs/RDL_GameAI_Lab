# Provisional innate cue for walking. Strength relative to the unit of
# previous heading. A visible landing is useful even on a bare bank, but
# pulls less than entry resistance so a crossing can continue.
const DEER_SHORE=(entry=1.,landing=.5,depletion_gain=1.,reach_cells=.5)
const SHORE_RESPONSE=(gradient=true,recheck=true)
default_shore_response(i)=SHORE_RESPONSE

# Match the two terrain representations used in execute!. The seasonal
# island has a surface grid. The older river has a continuous boundary.
deer_in_water(w,p,island)=island===nothing ? H.material(w.phase,p...)==H.WATER :
                                           w.material[H.cell(w,p...)]==H.WATER

# Eight local samples at half a cell per axis. A straight shore exposes
# three rays with a combined normal component of 1 + sqrt(2). Opposite
# shores can cancel. Neither the far bank nor an unseen crossing is given.
const SHORE_RAYS=map(H.OFFSETS) do (dx,dz)
    (;dx,dz,bearing=atan(dz,dx),direction=unit(dx,dz))
end
function shore_gradient(herd,i,island)
    w=herd.world
    origin=position(herd.animals,i)
    swimming=deer_in_water(w,origin,island)
    reach=w.cellsize*DEER_SHORE.reach_cells
    normal=(0.,0.)
    for ray in SHORE_RAYS
        point=(origin[1]+reach*ray.dx,origin[2]+reach*ray.dz)
        deer_in_water(w,point,island)==swimming && continue
        P.field_factor(ray.bearing-herd.gaze[i],true)>0 || continue
        H.clear(w,origin,point,herd.obstacle_grid) || continue
        normal=normal.+ray.direction
    end
    # Actual body condition (0..100), independent of seasonal appetite.
    depletion=clamp(1-herd.animals.energy[i]/BODY.energy_limit,0.,1.)
    gain=(swimming ? DEER_SHORE.landing : -DEER_SHORE.entry)*
         (1+DEER_SHORE.depletion_gain*depletion)
    normal.*(gain/max(1+sqrt(2.),hypot(normal...)))
end
