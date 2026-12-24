# Opt-in island resource. One patch per occupied cell, no per-fruit clocks.
# Unit = one gathered serving. A deer can graze a fraction of it.
const BERRY_CROP=(first_day=75,last_day=120,interval=3,capacity=3.,
                  edge_fraction=1/8,seed=20261223)

Base.@kwdef mutable struct BerryPatch
    day::Int=0
    phase::Int=0
    remaining::Float64=0.
    ripened::Float64=0.
    picked::Float64=0.
    eaten::Float64=0.
    lost::Float64=0.
end

function berry_edge(w,k)
    w.walkable[k] && w.material[k]==H.GRASSLAND || return false
    x,z=mod1(k,w.nx),cld(k,w.nx)
    any(((1,0),(-1,0),(0,1),(0,-1))) do (dx,dz)
        1<=x+dx<=w.nx && 1<=z+dz<=w.nz && w.material[k+dx+dz*w.nx]==H.FOREST
    end
end

function berry_patches(w,cells=eachindex(w.material);seed=BERRY_CROP.seed,
                       edge_fraction::Real=BERRY_CROP.edge_fraction)
    0<=edge_fraction<=1 || throw(ArgumentError("berry edge fraction must be in [0, 1]"))
    patches=Dict{Int,BerryPatch}()
    for k in cells
        berry_edge(w,k) || continue
        # A district and an overlapping window must generate the same patch.
        rng=Xoshiro(UInt64[seed,k])
        rand(rng)<edge_fraction || continue
        patches[k]=BerryPatch(phase=rand(rng,0:BERRY_CROP.interval-1))
    end
    patches
end

function berry_dawn!(patches,day)
    cfg=BERRY_CROP
    doy=mod1(day,ISLAND_YEAR.days)
    for p in values(patches)
        p.day==day && continue
        p.day+1==day || throw(ArgumentError("skipped berry day"))
        if cfg.first_day<=doy<=cfg.last_day && iszero(mod(doy-cfg.first_day+p.phase,cfg.interval))
            gain=min(1.,cfg.capacity-p.remaining)
            p.remaining+=gain
            p.ripened+=gain
        elseif doy==cfg.last_day+1
            p.lost+=p.remaining
            p.remaining=0.
        end
        p.day=day
    end
    nothing
end

function berry_balance(patches)
    for p in values(patches)
        @assert 0<=p.remaining<=BERRY_CROP.capacity
        @assert p.ripened≈p.picked+p.eaten+p.lost+p.remaining
    end
    total(field)=sum(p->getfield(p,field),values(patches);init=0.)
    (;ripened=total(:ripened),picked=total(:picked),eaten=total(:eaten),
      lost=total(:lost),remaining=total(:remaining))
end
