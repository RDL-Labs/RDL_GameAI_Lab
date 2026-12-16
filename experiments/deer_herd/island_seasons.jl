# Render actual LW rasters. Julia writes uncompressed BGR and the measurements.
# The separate Windows figure script only adds typography and exports the PNGs.
include("fixture.jl")
const SEASON_KEYS=("spring","summer","autumn","winter")
const GRASS_COLORS=((182.,132.,86.),(231.,187.,107.),(238.,220.,137.),
                    (173.,203.,107.),(88.,169.,103.),(26.,124.,97.),(4.,73.,73.))
const FOREST_COLORS=((69.,129.,83.),(35.,101.,76.),(190.,94.,41.),(48.,86.,77.))
const MEADOW_COLORS=((173.,198.,103.),(143.,184.,83.),(215.,177.,90.),(180.,167.,126.))
const SEA=(18.,49.,68.)
const RIVER=(70.,171.,201.)
const SNOW=(234.,243.,248.)
mixrgb(a,b,x)=a .+ x .* (b .- a)
function grass_rgb(amount)
    u=clamp(amount,0.,Float64(length(GRASS_COLORS)-1))
    lo=min(floor(Int,u)+1,length(GRASS_COLORS)-1)
    mixrgb(GRASS_COLORS[lo],GRASS_COLORS[lo+1],u-lo+1)
end

function offshore(island)
    # Distance tint on the ocean is only a cartographic outline.
    n=island.n
    coast=ifelse.(island.surface.==H.OCEAN,100f0,0f0)
    for z in 2:n, x in 2:n-1
        coast[x,z]=min(coast[x,z],min(coast[x-1,z],coast[x,z-1])+1,
            min(coast[x-1,z-1],coast[x+1,z-1])+sqrt(2f0))
    end
    for z in n-1:-1:1, x in n-1:-1:2
        coast[x,z]=min(coast[x,z],min(coast[x+1,z],coast[x,z+1])+1,
            min(coast[x-1,z+1],coast[x+1,z+1])+sqrt(2f0))
    end
    coast
end

function terrain_rgb(island,k,weather,season)
    m=island.surface[k]
    h=island.elevation[k]
    base=if m==H.FOREST
        FOREST_COLORS[season]
    elseif m==H.ROCK
        (130.,126.,120.)
    elseif island.marsh[k]
        (73.,148.,137.)
    elseif m==H.BANK
        (111.,169.,118.)
    else
        mixrgb(MEADOW_COLORS[season],(221.,177.,96.),weather.dry)
    end
    highland=Deer.island_ramp(.40,.85,h)
    tone=mixrgb(mixrgb(base,(152.,138.,120.),highland),SNOW,weather.snow)
    # A north-west hillshade combining local texture and broader relief.
    function slope(d)
        dx=island.elevation[k+d]-island.elevation[k-d]
        dz=island.elevation[k+d*island.n]-island.elevation[k-d*island.n]
        (dx-dz)/(hypot(dx,dz)+.016d)
    end
    intensity=clamp(.975+.24slope(1)+.25slope(5),.53,1.32)
    tone .* intensity
end

@inline function pixel!(pixels,i,color)
    for channel in 1:3
        pixels[4-channel,i]=round(UInt8,clamp(color[channel],0.,255.))
    end
end

function render_season(out,pasture,season,coast)
    island=pasture.map
    w=pasture.world
    n=island.n
    day=pasture.first_day+pasture.elapsed_days
    date=Deer.island_date(day)
    grass=Matrix{UInt8}(undef,3,n*n)
    ground=similar(grass)
    zones=Deer.ISLAND_ZONES
    totals=zeros(length(zones))
    temperatures=zero(totals)
    cover=zero(totals)
    cells=zeros(Int,length(zones))
    for row in 1:n, x in 1:n
        k=x+(n-row)*n
        px=x+(row-1)*n
        m=w.material[k]
        if m==H.OCEAN || m==H.WATER
            water=m==H.WATER ? RIVER : mixrgb(SEA,(54.,132.,152.),exp(-coast[k]/18))
            pixel!(grass,px,water)
            pixel!(ground,px,water)
            continue
        end
        local_weather=Deer.island_weather(island,k,date)
        pixel!(ground,px,terrain_rgb(island,k,local_weather,season))
        pixel!(grass,px,grass_rgb(w.grass[k]))
        zone=island.zone[k]
        totals[zone]+=w.grass[k]
        temperatures[zone]+=local_weather.temperature
        cover[zone]+=local_weather.snow
        cells[zone]+=1
    end
    key=SEASON_KEYS[season]
    write(joinpath(out,"terrain-$key.bgr"),ground)
    write(joinpath(out,"grass-$key.bgr"),grass)
    by_region=[(region=zones[j],cells=cells[j],mean_grass=totals[j]/cells[j],
                temperature=temperatures[j]/cells[j],snow=cover[j]/cells[j]) for j in eachindex(zones)]
    @assert isapprox(sum(w.grass),sum(totals);rtol=1e-10)
    (;key,day,mean_grass=sum(totals)/sum(cells),snow=sum(cover)/sum(cells),by_region,
      grass=sum(w.grass),grown=w.grown,unavailable=pasture.unavailable)
end

function island_atlas(out)
    mkpath(out)
    pasture=Deer.island_pasture()
    w=pasture.world
    coast=offshore(pasture.map)
    snapshots=NamedTuple[]
    initial=copy(w.grass)
    for day in 1:Deer.ISLAND_YEAR.days
        season=findfirst(==(day),Deer.ISLAND_YEAR.midpoints)
        if season!==nothing
            row=render_season(out,pasture,season,coast)
            push!(snapshots,row)
            println((;day,mean_grass=row.mean_grass,snow=row.snow))
        end
        Deer.advance_pasture!(pasture)
    end
    @assert all(k->0<=w.grass[k]<=w.capacity[k],eachindex(w.grass))
    @assert w.capacity==initial
    @assert isapprox(w.initial+w.grown,sum(w.grass)+w.eaten+pasture.unavailable;rtol=1e-8)
    report=(side=Deer.ISLAND_TERRAIN.side,pixels=w.nx,seed=Deer.ISLAND_TERRAIN.seed,
            days=pasture.elapsed_days,deer=0,colors=GRASS_COLORS,river=RIVER,
            initial=w.initial,grown=w.grown,unavailable=pasture.unavailable,
            eaten=w.eaten,final=sum(w.grass),snapshots)
    write(joinpath(out,"seasons.json"),JSON3.write(report))
    println("360 days, resource balance passed")
    report
end

if abspath(PROGRAM_FILE)==@__FILE__
    island_atlas(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-seasons") : only(ARGS))
end
