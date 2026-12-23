# Local-only summer run. This adapter is loaded only by this experiment.
# Keep original cell IDs for tree appearance and simultaneous pickup lotteries.
# No full-island arrays, deer or recorded human outcomes enter the saved district.
isdefined(@__MODULE__, :summer_life) || include("life_summer.jl")

mutable struct DistrictVegetation{M}
    map::M
    land::Vector{Int}
    capacity::Dict{Int,Float64}
    cells::Dict{Int,Deer.MeadowCell}
    day::Int
end

struct DistrictForage{V}
    vegetation::V
    acorns::Deer.AutumnForage
end
Deer.ground_forage(forage::DistrictForage)=forage

mutable struct DistrictClock
    tick::Int
end
struct DistrictIsland{W,P}
    window::W
    pasture::P
    herd::DistrictClock
end
mutable struct DistrictRun{T,S}
    trial::T
    skies::S
    elapsed::Int
end

function LW.island_observation_window(island::DistrictIsland,forage::DistrictForage;
        deer_enabled,anchor=SUMMER_CAMPS.east)
    @assert !deer_enabled && island.window.day==forage.vegetation.day
    Tuple(island.window.landscape.origin).+LW.ISLAND_DISTRICT.local_home==anchor ||
        throw(ArgumentError("camp does not match the saved district"))
    island.window
end

# Preserve the existing LW tick loop including the ordering of harvest, stock
# and cognition. Only the land updated at the day boundary is different.
function LW.island_day!(run::DistrictRun,model;day,acorn_decay,place_checks,whole_herd,
        joined_day,human_day,deer_enabled,ecology)
    island=run.trial.island_run
    ground=model.forage
    vegetation=ground.vegetation
    clock=LW.native_clock()
    @assert !deer_enabled && ecology===Deer && clock.day_us==DAY*1_000_000
    @assert day-1==run.elapsed==vegetation.day==ground.acorns.day
    @assert joined_day==island.window.day+1 && island.herd.tick==run.elapsed*DAY
    # New falls consume draws by global patch order. This archive is only
    # for the summer interval before the next fall.
    @assert mod1(day,Deer.ISLAND_YEAR.days) ∉ Deer.DEER_AUTUMN.fall_days
    sky,clouds=run.skies[day-joined_day+1]
    Deer.apply_sky!(vegetation,sky,clouds,nothing)
    Deer.age_acorns!(ground.acorns,acorn_decay,vegetation,sky)
    picked=human_day((;metabolism=model),clock,(joined_day-1)*clock.day_us)
    @assert island.herd.tick==day*DAY && day==vegetation.day==ground.acorns.day
    # No grazing: the day's grass remains at its post-growth amount.
    Deer.reconcile_acorn_falls!(ground.acorns,acorn_decay)
    acorns=(;Deer.acorn_balance(ground.acorns;picked)...,picked)
    run.elapsed=day
    (;day,tick=island.herd.tick,alive=0,nutrition=nothing,acorns,deer_enabled=false)
end

function district_archive(saved,days;anchor=SUMMER_CAMPS.east)
    (;run,model,acorn_decay)=saved
    @assert saved.version==VERSION && run.elapsed==495 && saved.layout==:zones
    island=run.trial.island_run
    ground=Deer.ground_forage(model.forage)
    full=ground.vegetation
    window=LW.island_observation_window(island,model.forage;anchor,deer_enabled=false)
    ids=[c.world_id for c in window.cells]
    @assert length(ids)==4096 && allunique(ids)
    select(field)=Dict(k=>field[k] for k in ids)
    terrain=(n=full.map.n,surface=select(full.map.surface),climate=select(full.map.climate))
    land=filter(k->terrain.surface[k] ∉ (H.WATER,H.OCEAN),ids)
    vegetation=DistrictVegetation(terrain,land,select(full.capacity),select(full.cells),full.day)
    kept=findall(k->haskey(terrain.surface,k),acorn_decay.cells)
    patches=acorn_decay.cells[kept]
    falls=[Deer.AcornFall(f.day,f.quantity[kept],f.life[kept]) for f in acorn_decay.falls]
    decay=Deer.AcornDecay(patches,falls)
    # Start a local mass ledger at the actual remaining fractional stock.
    nuts=Deer.AutumnForage(patches=Dict(k=>deepcopy(ground.acorns.patches[k]) for k in patches),
        day=ground.acorns.day,fallen=sum(k->ground.acorns.patches[k].remaining,patches;init=0.))
    forage=DistrictForage(vegetation,nuts)
    @assert sum(f->sum(f.quantity),falls;init=0.)≈Deer.acorn_balance(nuts).remaining
    # Rain clouds lose moisture crossing ridges beyond the district. Export
    # just the weather forcing, never vegetation, stock or future actions.
    motion=deepcopy(full.clouds)
    rng=copy(full.rng)
    skies=map(run.elapsed+1:run.elapsed+days) do day
        sky=Deer.vegetation_sky!(motion,full.map,day,rng)
        (sky,deepcopy(motion))
    end
    local_island=DistrictIsland(window,(map=terrain,),DistrictClock(island.herd.tick))
    local_run=DistrictRun((island_run=local_island,),skies,run.elapsed)
    (;version=VERSION,layout=saved.layout,whole_herd=saved.whole_herd,
        run=local_run,model=(;forage),acorn_decay=decay,place_checks=nothing)
end

function prepare_district(source,reference,dest)
    ispath(dest) && error("new destination required")
    header=JSON3.read(read(joinpath(reference,"started.json"),String))
    @assert !header.deer_enabled && header.days==10 && header.firstday==496
    @assert header.source_sha==bytes2hex(open(sha256,source))
    saved=deserialize(source)
    district=district_archive(saved,header.days;anchor=Tuple(get(header,:anchor,SUMMER_CAMPS.east)))
    # Advance a separate object. Compare the full initial packet
    # and every daily soil/vegetation value with the source before timing.
    check=deepcopy(district)
    local_ground=check.model.forage
    full_ground=Deer.ground_forage(saved.model.forage)
    days=header.firstday:header.firstday+header.days-1
    for day in days
        Deer.prepare_forage_day!(full_ground,day;acorn_decay=saved.acorn_decay)
        function verify(settings,clock,joined_us)
            @test all(k->isequal(full_ground.vegetation.cells[k],local_ground.vegetation.cells[k]),
                local_ground.vegetation.land)
            @test all(k->full_ground.acorns.patches[k].remaining==local_ground.acorns.patches[k].remaining,
                check.acorn_decay.cells)
            if day==first(days)
                scene=LW.island_life_scene(check.run.trial.island_run.window,local_ground,Deer,LIFE_STARTS,LIFE_COURSE).scene
                input=JSON3.read(JSON3.write((config=LIFE_CONFIG,clock=clock,scene=scene)))
                @test isequal(input,JSON3.read(read(joinpath(reference,"input.json"),String)))
            end
            check.run.trial.island_run.herd.tick+=DAY
            0.
        end
        LW.island_day!(check.run,check.model;day,acorn_decay=check.acorn_decay,place_checks=nothing,
            whole_herd=check.whole_herd,joined_day=first(days),human_day=verify,deer_enabled=false,ecology=Deer)
        Deer.reconcile_acorn_falls!(full_ground.acorns,saved.acorn_decay)
    end
    @assert district.run.elapsed==495
    serialize(dest,district)
    println("Local cells ",length(district.model.forage.vegetation.cells),
        ", land ",length(district.model.forage.vegetation.land),", archive bytes ",filesize(dest))
end

if abspath(PROGRAM_FILE)==@__FILE__
    if length(ARGS)==4 && ARGS[1]=="prepare"
        @testset "Prepare and verify saved district" prepare_district(ARGS[2:4]...)
    elseif length(ARGS)==2
        district=deserialize(ARGS[1]).run
        @assert district isa DistrictRun
        anchor=Int.(Tuple(district.trial.island_run.window.landscape.origin).+LW.ISLAND_DISTRICT.local_home)
        println("Local only: ",anchor," 128 LW, days 496-505, 4 humans, seed 20261007, deer off, summer lessons on.")
        flush(stdout)
        summer_life(ARGS...;deer_enabled=false,anchor)
    else
        error("life_district_only.jl [prepare SOURCE_495 REFERENCE_DIR] LOCAL_495 [OUTPUT_DIR]")
    end
end
