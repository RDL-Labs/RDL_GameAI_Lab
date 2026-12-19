# Run only with a trusted, matching six-zone checkpoint and its days.jsonl.
using Test, SHA
include("../deer_herd/island_forage.jl")
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

# Compare fresh serialisations in THIS Julia process. The original file may
# have been written with different dictionary layouts in another process.
function state_digest(state)
    mktemp() do _,io
        serialize(io,state)
        seekstart(io)
        bytes2hex(sha256(io))
    end
end

function check_window(state,row)
    island=state.run.trial.island_run
    herd=island.herd
    world=herd.world
    forage=state.model.forage
    ground=forage.ground
    window=LW.island_observation_window(island,forage;seed=RUT_YEARS.terrain)
    land=window.landscape
    @test window.day==state.run.elapsed==row.day==land.first_day-1
    @test window.tick==DAY*window.day
    @test length(window.cells)==length(land.surface)==4096
    @test length(unique(c.world_id for c in window.cells))==4096
    @test all(eachindex(window.cells)) do k
        p=LW.district_center(land,k)
        c=window.cells[k]
        j=c.world_id
        q=H.center(world,j)
        m=ground.vegetation.cells[j]
        r=c.plants
        patch=get(ground.acorns.patches,j,nothing)
        H.cell(world,(p .+ land.origin)...)==j && LW.district_cell(land,q .- land.origin)==k &&
            Tuple(p .+ land.origin)==q && land.surface[k]==world.material[j]==island.pasture.map.surface[j] &&
            LW.landscape_material(land,p)==LW.district_material(world.material[j]) &&
            c.elevation==island.pasture.map.elevation[j] && c.zone==island.pasture.map.zone[j] &&
            (r.snow_water_mm,r.soil,r.young,r.mature,r.dry)==(m.snow,m.soil,m.young,m.mature,m.dry) &&
            r.grass_exposed==world.grass[j] && (r.sasa,r.twigs,r.bark)==Deer.exposed_browse(forage,j) &&
            r.has_patch==!isnothing(patch) && r.acorns==(isnothing(patch) ? 0. : patch.remaining)
    end
    @test [(o.x+land.origin[1],o.z+land.origin[2],o.radius,
        LW.island_cell_from_district(land,(o.x,o.z))) for o in window.obstacles]==
        [(o.x,o.z,o.radius,H.cell(world,o.x,o.z)) for o in world.obstacles if
            window_contains(land,o.x,o.z)]
    @test length(row.locations)==length(row.bodies)==length(herd.alive)==length(state.run.life)
    @test all(i->row.bodies[i].alive==herd.alive[i] &&
        Tuple(row.locations[i].point)==Deer.position(herd.animals,i),eachindex(herd.alive))
    @test [d.id for d in window.deer]==[i for i in eachindex(herd.alive) if
        herd.alive[i] && window_contains(land,Deer.position(herd.animals,i)...)]
    @test all(d->d.species==:deer && (d.x+land.origin[1],d.z+land.origin[2])==
        Deer.position(herd.animals,d.id),window.deer)
    window
end

function window_contains(land,x,z)
    half=land.n*land.cell/2
    cx,cz=LW.ISLAND_DISTRICT.anchor
    cx-half<=x<cx+half && cz-half<=z<cz+half
end

function window_summary(window)
    plants=[c.plants for c in window.cells]
    stock=[p.acorns for p in plants if p.has_patch]
    materials=LW.district_material.(window.landscape.surface)
    (day=window.day,tick=window.tick,geometry=length(window.obstacles),
        terrain=Dict(m=>count(==(m),materials) for m in unique(materials)),
        deer=[d.id for d in window.deer],grass=sum(p->p.grass_exposed,plants),
        snowy=count(p->p.snow_water_mm>0,plants),patches=length(stock),
        positive=count(>(0),stock),acorns=sum(stock;init=0.))
end

# A recorded positive case, evaluated separately. No transfer of historical
# animals, stock, velocities or weather to the running world.
function historical_probe(window,history)
    land=window.landscape
    row=JSON3.read(history[354])
    @test row.day==354
    animals=(x=[p.point[1] for p in row.locations],z=[p.point[2] for p in row.locations])
    nearby=LW.district_deer(land,animals,[b.alive for b in row.bodies])
    @test [d.id for d in nearby]==[13,14,15]
    @test all(d->(d.x+land.origin[1],d.z+land.origin[2])==Tuple(row.locations[d.id].point),nearby)
    # At a day-end point there is no velocity measurement. Test range and
    # occlusion alone, with no speed requirement or semantic label.
    target=only(d for d in nearby if d.id==14)
    probe=(x=target.x,z=target.z,vx=0.,vz=0.)
    home=LW.ISLAND_DISTRICT.local_home
    function inspect(pos)
        LW.task_motion_notice(pos,90.,(probe,);min_speed=0.,occluders=window.obstacles)
    end
    @test isnothing(inspect(home))
    near=inspect(home .+ (4.,0.))
    @test !isnothing(near)
    (;day=row.day,nearby,range=LW.TASK_ATTENTION.motion_range,
        distance=hypot(target.x-home[1],target.z-home[2]),near_distance=near["distance"])
end

function replay(source,out;observe)
    saved=deserialize(source)
    saved.layout==:zones && saved.whole_herd && saved.version==VERSION && saved.run.elapsed==390 &&
        saved.search_config==Deer.DEER_PLACE_SEARCH && saved.decay_config==Deer.ACORN_DECAY &&
        saved.model.forage.digestion==Deer.plant_diet(Deer.PlantTraits.FORAGE) &&
        saved.model.forage.supply==Deer.DEER_BROWSE || error("expected matching --zones day 390")
    @test issetequal(keys(saved.place_checks),eachindex(saved.run.life))
    Deer.deer_body_balance(saved.run,saved.model)
    Deer.acorn_balance(saved.model.forage.ground.acorns)
    samples=Ref(0)
    occupied=Ref(0)
    seen=Set{Int}()
    if observe
        history=readlines(joinpath(dirname(source),"days.jsonl"))
        initial=check_window(saved,JSON3.read(history[390]))
        reference=historical_probe(initial,history)
        write(joinpath(out,"window390.json"),JSON3.write(initial))
        println("390 ",window_summary(initial)," | reference ",reference)
        flush(stdout)
        land=initial.landscape
        function sample(herd)
            nearby=LW.district_deer(land,herd.animals,herd.alive)
            samples[]+=1
            occupied[]+=!isempty(nearby)
            for animal in nearby
                push!(seen,animal.id)
            end
        end
    end
    row=climate_herd_day!(saved.run,saved.model,saved.acorn_decay;place_checks=saved.place_checks,
        after_tick=observe ? sample : nothing)
    register_herd_sites!(saved.place_checks,saved.run.life)
    @test row.day==391
    sites=herd_site_observations(saved.run,saved.model,saved.place_checks)
    if observe
        @test samples[]==DAY
        final=check_window(saved,row)
        write(joinpath(out,"window391.json"),JSON3.write(final))
        summary=(life_ids=length(saved.run.life),initial=window_summary(initial),
            final=window_summary(final),reference,
            samples=samples[],occupied=occupied[],seen=sort!(collect(seen)))
    end
    herd_state=saved.run.trial.island_run.herd
    vegetation=saved.model.forage.ground.vegetation
    streams=(herd_state.rng,saved.run.rng,saved.run.calendar_rng,vegetation.rng,
        vegetation.clouds.spell_rng,vegetation.clouds.storms.motion_rng)
    (;row,sites,streams,digest=state_digest(saved),summary=observe ? summary : nothing)
end

function compare_windows(source,out)
    ispath(out) && error("choose a new output directory")
    mkpath(out)
    println("Six zones, day 390 -> 391, no humans, structures or harvest. ",
        "Seasonal forage, digestion, acorn decay, feeding H. ",
        "Baseline then eastern LW window, per-second positions. ",source)
    flush(stdout)
    input_sha=bytes2hex(open(sha256,source))
    baseline=replay(source,out;observe=false)
    println("Baseline complete ",baseline.digest)
    flush(stdout)
    GC.gc()
    observed=replay(source,out;observe=true)
    @test observed.row==baseline.row
    @test observed.sites==baseline.sites
    @test observed.streams==baseline.streams
    @test observed.digest==baseline.digest
    @test input_sha==bytes2hex(open(sha256,source))
    result=(;input_sha,baseline=baseline.digest,observed=observed.digest,
        alive=observed.row.alive,deaths=observed.row.deaths,observed.summary...)
    println(JSON3.write(result))
    write(joinpath(out,"comparison.json"),JSON3.write(result))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("window_391.jl DAY_390_JLS NEW_OUTPUT")
    @testset "Six-zone LW observation window" begin
        compare_windows(ARGS...)
    end
end
