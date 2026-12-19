# Stage 1. Use a trusted six-zone day-390 checkpoint from the original module.
include("window_391.jl")

# One stationary instrument, no body, action, MB or day-one supplies.
function sensor_probe(saved,clock)
    island=saved.run.trial.island_run
    ground=saved.model.forage.ground
    window=LW.island_observation_window(island,saved.model.forage)
    position=LW.ISLAND_DISTRICT.local_home
    eye=(positions=Dict("probe"=>position),obstacles=window.obstacles)
    yaw=Dict("probe"=>90.)
    wear=LW.GroundWear(clock.day_us)
    dry=p->LW.landscape_material(window.landscape,p)!="water"
    samples=NamedTuple[]
    cuts=div.(clock.phase_boundaries_us,1_000_000)
    seconds=sort!(unique([0;1;cuts[1:3].-1;cuts[1:3];DAY-2;DAY-1]))
    n=Ref(0)
    function observe(stamp)
        sec=stamp.local_us÷1_000_000
        # The same day has been prepared but no animal has acted this second.
        @assert sec==n[] && stamp.world_us==island.herd.tick*1_000_000
        @assert stamp.world_day==ground.vegetation.day==ground.acorns.day==391
        @assert stamp.first_day && stamp.now_us==stamp.local_us && stamp.participant_days==0
        @assert stamp.opens_day==(sec==0) && stamp.closes_day==(sec==DAY-1)
        @assert stamp.illumination==LWGrazing.AmbientVision.illumination(island.herd.tick)
        n[]+=1
        sec in seconds || return
        reading=LW.ground_appearance(eye,"probe",yaw,wear,stamp.now_us;dry,illumination=stamp.illumination)
        sampled=count(c->c["status"]=="sampled",reading["cells"])
        push!(samples,(;sec,stamp.phase,stamp.illumination,sampled))
    end
    (;observe,n,samples,seconds)
end

function shared_replay(source,control;observe)
    saved=deserialize(source)
    clock=LW.native_clock()
    probe=observe ? sensor_probe(saved,clock) : nothing
    options=(;day=391,clock,ecology=Deer,acorn_decay=saved.acorn_decay,
        place_checks=saved.place_checks,whole_herd=saved.whole_herd)
    run=saved.run
    model=saved.model
    # The stage-0 control read the very same file with the old entry point.
    result=LW.island_day!(run,model;options...,joined_day=observe ? 391 : nothing,
        observe=observe ? probe.observe : nothing)
    @test result.day==control.row.day==391 && result.tick==391DAY
    @test result.alive==control.row.alive && result.nutrition==control.row.nutrition
    @test result.acorns==control.row.acorns
    @test herd_site_observations(run,model,saved.place_checks)==control.sites
    herd=run.trial.island_run.herd
    vegetation=model.forage.ground.vegetation
    @test (herd.rng,run.rng,run.calendar_rng,vegetation.rng,
        vegetation.clouds.spell_rng,vegetation.clouds.storms.motion_rng)==control.streams
    @test all(i->control.row.bodies[i].alive==herd.alive[i] &&
        control.row.locations[i].point==Deer.position(herd.animals,i),eachindex(herd.alive))
    @test_throws ArgumentError LW.island_day!(run,model;options...)
    @test_throws ArgumentError Deer.finish_breeding_day!(run,model)
    digest=state_digest(saved)
    @test digest==control.digest
    observe || return digest
    @test probe.n[]==DAY && getfield.(probe.samples,:sec)==probe.seconds
    @test getfield.(probe.samples,:phase)==["orientation","orientation","orientation",
        "exploration","exploration","return","return","night","night","night"]
    @test all(p->p.sampled==(p.phase=="night" ? 0 : 15),probe.samples)
    next=LW.lw_tick_time(clock,herd.tick*1_000_000,390clock.day_us)
    @test next.world_day==392 && next.opens_day && next.participant_days==1 && !next.first_day
    @test next.now_us==clock.day_us && next.phase=="orientation" && next.illumination==1.
    (;digest,seconds=probe.n[],samples=probe.samples,next_clock_only=next)
end

function compare_clock(source)
    original_sha=bytes2hex(open(sha256,source))
    println("Day 390 -> 391 | six zones, seasonal weather, plant digestion, acorn ageing, ",
        "breeding and feeding H | original, shared, shared + passive ground sensor | ",
        "no people, actions, teaching, structures, local replenishment or harvest")
    flush(stdout)
    control=replay(source,nothing;observe=false)
    previous=JSON3.read(read(joinpath(@__DIR__,"window_391.json"),String))
    if original_sha==previous.input_sha && VERSION==v"1.13.1"
        @test control.digest==previous.baseline
    end
    GC.gc()
    shared=shared_replay(source,control;observe=false)
    GC.gc()
    passive=shared_replay(source,control;observe=true)
    @test original_sha==bytes2hex(open(sha256,source))
    (;input_sha=original_sha,baseline=control.digest,shared,passive,day=control.row.day,
        alive=control.row.alive,deaths=control.row.deaths,acorns=control.row.acorns)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("clock_391.jl DAY_390_JLS NEW_OUTPUT")
    ispath(ARGS[2]) && error("choose a new output directory")
    comparison=Ref{NamedTuple}()
    @testset "Seasonal world clock / day 391" begin
        comparison[]=compare_clock(ARGS[1])
    end
    mkpath(ARGS[2])
    write(joinpath(ARGS[2],"comparison.json"),JSON3.write(comparison[]))
    println(JSON3.write(comparison[]))
end
