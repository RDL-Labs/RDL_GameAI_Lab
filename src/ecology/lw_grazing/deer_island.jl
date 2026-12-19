# A fictional northern island, in the same two-LW-unit cells as H.World.
# Atlas coordinates run west to east and north to south in thousandths of
# the map width. Storage and movement retain LW's +z north convention.
const ISLAND_TERRAIN=(
    side=4096, min_side=512, cell=2, centre_z=6., seed=20261216, peak_m=2200.,
    # Relative coastline displacement, coastal climate reach and height taper.
    coast_warp=18., coast_width=.046, shore_rise=.060,
    # Catchment as fraction of the square. Streams drawn on the same grid as movement.
    stream_area=.0013, trunk_area=.009, bank_width=3,
    rock_line=.76, forest_cut=.48, marsh_ceiling=.21, marsh_limit=.285, marsh_cover=.09,
    # Fractional positions of transition bands on this fictional map.
    east=(.34,.63), north=(.22,.43), south=(.59,.80), peninsula=(.33,.50),
    mountain=(.16,.87), upland_label=.48,
    # Temporary stem / outcrop probabilities per cell, radii in LW units.
    tree_chance=.065, rock_chance=.085, open_chance=.0015,
    tree_radius=.43, rock_radius=.62, highland_effort=.85)
const ISLAND_SHORE=[
    (395,51),(422,61),(446,122),(512,195),(580,243),(645,274),(700,287),
    (709,314),(754,314),(788,349),(828,323),(900,245),(875,324),(838,383),
    (863,439),(889,457),(929,437),(890,485),(969,463),(933,509),(854,542),
    (819,528),(778,556),(731,554),(680,594),(630,661),(582,765),
    (543,733),(478,658),(406,612),(353,606),(303,652),(271,673),(257,654),
    (210,664),(197,698),(205,738),(263,773),(261,806),(304,834),(256,881),
    (215,864),(200,909),(135,946),(103,912),(105,867),(127,820),(92,782),
    (76,729),(39,734),(63,665),(112,639),(117,606),(148,596),(125,558),
    (137,535),(89,519),(119,474),(184,497),(237,487),(277,455),(290,418),
    (268,381),(293,331),(324,318),(360,252),(374,185),(369,121),(356,78)]
const ISLAND_ZONES=(:north,:alpine,:west,:east,:south,:coast)
struct IslandMap
    n::Int
    surface::Matrix{UInt8}
    elevation::Vector{Float32} # Fraction of peak height
    marsh::BitVector
    zone::Vector{UInt8}        # Diagnostics only, not a cue
    climate::Vector{NTuple{4,Float32}} # Seasonal temperatures in degrees C
end

island_mix(a,b,t)=a+(b-a)*t
function island_ramp(lo,hi,x)
    r=clamp((x-lo)/(hi-lo),0.,1.)
    r*r*(3-2r)
end
function island_noise(grid,x,y)
    i=floor(Int,x); j=floor(Int,y)
    dx=island_ramp(0.,1.,x-i); dy=island_ramp(0.,1.,y-j)
    sample(a,b)=grid[mod1(a,size(grid,1)),mod1(b,size(grid,2))]
    island_mix(island_mix(sample(i,j),sample(i+1,j),dx),
               island_mix(sample(i,j+1),sample(i+1,j+1),dx),dy)
end
function island_fractal(grid,x,y)
    .53island_noise(grid,x,y)+.26island_noise(grid,2x,2y)+
        .14island_noise(grid,4x,4y)+.07island_noise(grid,8x,8y)
end

# A warped scanline polygon gives bays and peninsulas without a radial boundary.
# Two chamfer passes approximate distance to the water for the maritime climate.
function coast_distance(n,noise)
    outline=falses(n,n)
    crossings=Float64[]
    for j in 1:n
        y=(j-.5)*1000/n
        empty!(crossings)
        x0,y0=last(ISLAND_SHORE)
        for (x1,y1) in ISLAND_SHORE
            if (y0>y)!=(y1>y)
                push!(crossings,x0+(x1-x0)*(y-y0)/(y1-y0))
            end
            x0,y0=x1,y1
        end
        sort!(crossings)
        for i in 1:2:length(crossings)
            lo=ceil(Int,crossings[i]*n/1000+.5)
            hi=floor(Int,crossings[i+1]*n/1000+.5)
            outline[lo:hi,j].=true
        end
    end
    coast=zeros(Float32,n,n)
    for j in 2:n-1, i in 2:n-1
        x=i/n; y=j/n
        shift=ISLAND_TERRAIN.coast_warp*n/1000
        u=round(Int,i+shift*island_fractal(noise,32x,32y))
        v=round(Int,j+shift*island_fractal(noise,32x+40,32y))
        if 1<=u<=n && 1<=v<=n && outline[u,v]
            coast[i,j]=min(coast[i-1,j]+1f0,coast[i,j-1]+1f0,
                min(coast[i-1,j-1],coast[i+1,j-1])+sqrt(2f0))
        end
    end
    for j in n-1:-1:2, i in n-1:-1:2
        coast[i,j]=min(coast[i,j],coast[i+1,j]+1f0,coast[i,j+1]+1f0,
            min(coast[i-1,j+1],coast[i+1,j+1])+sqrt(2f0))
    end
    coast
end

# Ridge geometry in fractions of the island frame. Two saddles separate the
# northern uplands, central massif and south-running spine. Relief fades at sea.
function island_elevation(noise,x,y,shore)
    u=x+.032island_fractal(noise,18x,18y)
    v=y+.025island_fractal(noise,15x,15y+55)
    ridge(dx,dy)=exp(-dx^2-dy^2)
    spine=ridge((u-.32-.37v)/.046,(v-.48)/.28)
    pass=1-.72ridge(0.,(v-.53)/.026)-.64ridge(0.,(v-.327)/.02)
    central=ridge((u-.495)/.087,(v-.405)/.094)
    east=ridge((v-.52+.20u+.028sinpi(9u))/.041,(u-.707)/.16)
    peninsula=ridge((u-.17-.05sinpi(8v))/.06,(v-.715)/.23)
    west=ridge((u-.254)/.106,(v-.575)/.081)
    ridges=max(.83spine*pass,central,.62east,.54peninsula,.42west)
    hills=island_fractal(noise,11x+35,11y)
    folds=1-abs(island_fractal(noise,52u,52v))
    ripple=island_fractal(noise,96x,96y)
    h=.092+.115hills+.044ripple+ridges*(.52+.42folds+.25hills+.14ripple)
    clamp(h*(.12+.88island_ramp(0.,ISLAND_TERRAIN.shore_rise,shore)),.001,1.)
end

# Priority flood with one bucket per metre. Each discovered cell drains to
# an earlier cell. Accumulate in reverse order so rivers reach the sea even
# across closed depressions. The flood changes drainage, never the heights.
function island_rivers!(surface,elevation,n)
    cfg=ISLAND_TERRAIN
    offsets=(-1,1,-n,n,-n-1,-n+1,n-1,n+1)
    downstream=zeros(Int32,n*n)
    order=Int32[]
    buckets=[Int32[] for _ in 0:Int(cfg.peak_m)]
    for k in eachindex(elevation)
        elevation[k]>0 || continue
        if any(d->iszero(elevation[k+d]),offsets)
            downstream[k]=-1
            push!(buckets[1],k)
        end
    end
    for (level,bucket) in enumerate(buckets)
        # FIFO, including new cells at this level.
        for k in bucket
            push!(order,k)
            for d in offsets
                q=k+d
                elevation[q]>0 && downstream[q]==0 || continue
                downstream[q]=k
                push!(buckets[max(level,1+round(Int,cfg.peak_m*elevation[q]))],q)
            end
        end
    end
    flow=ones(Int32,n*n)
    for k in Iterators.reverse(order)
        j=downstream[k]
        j>0 && (flow[j]+=flow[k])
        flow[k]>=cfg.stream_area*n*n || continue
        radius=flow[k]>=cfg.trunk_area*n*n ? 2 : 1
        for dz in -cfg.bank_width:cfg.bank_width, dx in -cfg.bank_width:cfg.bank_width
            q=k+dz*n+dx
            surface[q] in (H.OCEAN,H.WATER) && continue
            surface[q]=dx*dx+dz*dz<=radius^2 ? H.WATER : H.BANK
        end
    end
end

# Four game climate anchors (spring, summer, autumn, winter), not observations.
# Coastal moderation, latitude and elevation blend continuously across zones.
const ISLAND_TEMPERATURE=(north=(8.,23.,10.,-5.),alpine=(2.,16.,4.,-15.),
    west=(15.,26.,16.,2.),east=(13.,32.,14.,-2.),
    south=(19.,30.,21.,10.),coast=(14.,25.,16.,5.))
function island_climate(x,y,h,coastal)
    temp=ISLAND_TEMPERATURE
    cfg=ISLAND_TERRAIN
    east=island_ramp(cfg.east...,x)
    north=1-island_ramp(cfg.north...,y)
    south=island_ramp(cfg.south...,y)*(1-island_ramp(cfg.peninsula...,x))
    mountain=island_ramp(cfg.mountain...,h)
    ocean=coastal*(1-max(north,south))
    local_temp=ntuple(4) do q
        lowland=island_mix(temp.west[q],temp.east[q],east)
        inland=island_mix(island_mix(lowland,temp.north[q],north),temp.south[q],south)
        Float32(island_mix(island_mix(inland,temp.coast[q],ocean),temp.alpine[q],mountain))
    end
    zone=h>=cfg.upland_label ? 2 : south>.5 ? 5 : north>.5 ? 1 : ocean>.5 ? 6 : east>.5 ? 4 : 3
    UInt8(zone),local_temp
end

function island_map(;side=ISLAND_TERRAIN.side,seed=ISLAND_TERRAIN.seed)
    cfg=ISLAND_TERRAIN
    side isa Integer && side>=cfg.min_side && iszero(side%cfg.cell) ||
        throw(ArgumentError("island side must be even and at least 512 LW units"))
    n=side÷cfg.cell
    noise=2 .* rand(Xoshiro(seed),256,256) .- 1
    coast=coast_distance(n,noise)
    island=IslandMap(n,fill(H.OCEAN,n,n),zeros(Float32,n*n),
        falses(n*n),zeros(UInt8,n*n),fill(ntuple(_->0f0,4),n*n))
    for j in 1:n, i in 1:n
        shore=coast[i,j]/n
        shore>0 || continue
        k=i+(n-j)*n
        x=(i-.5)/n; y=(j-.5)/n
        h=island_elevation(noise,x,y,shore)
        coastal=1-island_ramp(0.,cfg.coast_width,shore)
        island.elevation[k]=h
        island.zone[k],island.climate[k]=island_climate(x,y,h,coastal)
        cover=island_fractal(noise,24x,24y+100)+.21island_fractal(noise,112x,112y)
        humid=1-island_ramp(.28,.62,x)
        wet=y<cfg.marsh_limit && h<cfg.marsh_ceiling && cover<cfg.marsh_cover
        island.marsh[k]=wet
        forest=cover+.47humid+.58h>cfg.forest_cut
        island.surface[k]=h>=cfg.rock_line ? H.ROCK : wet ? H.BANK :
                          forest ? H.FOREST : H.GRASSLAND
    end
    island_rivers!(island.surface,island.elevation,n)
    island
end

# World-only forcing. Midseason anchors on a 360-day clock. A snow cover
# fraction estimates inaccessibility, not snow depth or a stored water mass.
const ISLAND_YEAR=(days=360,midpoints=(46,136,226,316),
    seconds=Int(AmbientVision.RULE.day_seconds),
    snow_full=-5.,snow_free=3.,snow_loss=.96,
    green_start=0.,green_full=15.,winter_stubble=.22,
    dry_start=25.,dry_full=33.,dry_loss=.79,bank_buffer=.80,
    autumn_understory=.32)
function island_date(day)
    season=ISLAND_YEAR
    quarter=season.days÷4
    phase=mod(day-first(season.midpoints),season.days)
    i=1+div(phase,quarter)
    weight=(1-cospi(mod(phase,quarter)/quarter))/2
    next=mod1(i+1,4)
    autumn=island_mix(Float64(i==3),Float64(next==3),weight)
    (;i,next,weight,autumn)
end
@inline function island_temperature(island,k,date)
    temps=island.climate[k]
    island_mix(temps[date.i],temps[date.next],date.weight)
end
@inline function island_weather(island,k,date)
    cfg=ISLAND_YEAR
    temperature=island_temperature(island,k,date)
    snow=1-island_ramp(cfg.snow_full,cfg.snow_free,temperature)
    moisture=island.surface[k]==H.BANK ? cfg.bank_buffer : 0.
    dry=island_ramp(cfg.dry_start,cfg.dry_full,temperature)*(1-moisture)
    green=island_mix(cfg.winter_stubble,1.,island_ramp(cfg.green_start,cfg.green_full,temperature))
    understory=island.surface[k]==H.FOREST ? cfg.autumn_understory*date.autumn : 0.
    factor=green*(1+understory)*(1-cfg.dry_loss*dry)*(1-cfg.snow_loss*snow)
    (;temperature,snow,dry,factor)
end

function island_scene(island,seed)
    cfg=ISLAND_TERRAIN
    half=island.n*cfg.cell/2
    bounds=(-half,half,cfg.centre_z-half,cfg.centre_z+half)
    # Independently sampled trees and outcrops. Keep circles inside their own
    # cell and away from the open sea. No hand-cleared starting area.
    rng=Xoshiro(seed)
    obstacles=H.RDLMigrationProbe.Circle[]
    for k in eachindex(island.surface)
        m=island.surface[k]
        m in (H.OCEAN,H.WATER) && continue
        chance=m==H.FOREST ? cfg.tree_chance : m==H.ROCK ? cfg.rock_chance : cfg.open_chance
        rand(rng)<chance || continue
        x=bounds[1]+(mod(k-1,island.n)+.5)*cfg.cell
        z=bounds[3]+(div(k-1,island.n)+.5)*cfg.cell
        push!(obstacles,H.RDLMigrationProbe.Circle(x,z,m==H.ROCK ? cfg.rock_radius : cfg.tree_radius))
    end
    landscape=(extent=bounds,phase=0.,surface_grid=island.surface)
    (;landscape,obstacles,low_obstacles=H.RDLMigrationProbe.Circle[])
end

island_wet(w,p,q)=any(r->w.material[H.cell(w,r...)]==H.WATER,(p,q,((p[1]+q[1])/2,(p[2]+q[2])/2)))
island_land_cost(island,k)=1+ISLAND_TERRAIN.highland_effort*island.elevation[k]^2

# Own the calendar outside the existing World and Herd checkpoint layouts.
# Only the daily boundary changes capacity. H.grass! still owns elapsed
# growth on visits, with no extra pass over the grid per tick.
mutable struct IslandPasture
    map::IslandMap
    world::H.World
    productive::Vector{Int32}
    baseline::Vector{Float64}
    first_day::Int
    elapsed_days::Int
    unavailable::Float64
end
function start_pasture(island,w,first_day)
    first_day isa Int && first_day>=1 || throw(ArgumentError("first_day starts at one"))
    productive=Int32[k for k in eachindex(w.capacity) if w.capacity[k]>0]
    pasture=IslandPasture(island,w,productive,w.capacity[productive],first_day,0,0.)
    date=island_date(first_day)
    for (i,k) in enumerate(productive)
        w.grass[k]=w.capacity[k]=pasture.baseline[i]*island_weather(island,k,date).factor
    end
    w.initial=sum(w.grass)
    pasture
end

function advance_pasture!(pasture)
    w=pasture.world
    elapsed=pasture.elapsed_days+1
    boundary=elapsed*ISLAND_YEAR.seconds
    date=island_date(pasture.first_day+elapsed)
    unavailable=0.
    for (i,k) in enumerate(pasture.productive)
        # Settle the previous day's supply first. Newly available capacity
        # refills through normal growth. Withering / snow remove excess only.
        stock=H.grass!(w,k,boundary)
        cap=pasture.baseline[i]*island_weather(pasture.map,k,date).factor
        w.capacity[k]=cap
        if stock>cap
            unavailable+=stock-cap
            w.grass[k]=cap
        end
    end
    pasture.unavailable+=unavailable
    pasture.elapsed_days=elapsed
    pasture
end

function island_base_world(side,seed)
    island=island_map(;side,seed)
    w,_=build_habitat(island_scene(island,seed),Point[];seed,obstacle_grid=H.ObstacleGrid())
    island,w
end

function island_pasture(;side=ISLAND_TERRAIN.side,seed=ISLAND_TERRAIN.seed,first_day=1)
    island,w=island_base_world(side,seed)
    start_pasture(island,w,first_day)
end

struct SeasonalHerd
    herd::Herd
    pasture::IslandPasture
end

"""Opt-in northern island. Step the wrapper to advance grass and deer together."""
function seasonal_herd(positions,mothers;seed,habitat_seed=ISLAND_TERRAIN.seed,
                       side=ISLAND_TERRAIN.side,first_day=1,kwargs...)
    island=island_map(;side,seed=habitat_seed)
    herd=build(island_scene(island,habitat_seed),positions,mothers;
               seed,habitat_seed,indexed=true,kwargs...)
    all(k->herd.world.walkable[k],herd.animals.current_cell) ||
        throw(ArgumentError("island spawn must be on land away from obstacles"))
    SeasonalHerd(herd,start_pasture(island,herd.world,first_day))
end

finish_pasture_day!(pasture,forage)=advance_pasture!(pasture)
function step!(run::SeasonalHerd;metabolism=nothing,kwargs...)
    observations=step!(run.herd;island=run.pasture.map,metabolism,kwargs...)
    if iszero(mod(run.herd.tick,ISLAND_YEAR.seconds))
        finish_pasture_day!(run.pasture,deer_forage(metabolism))
    end
    observations
end
