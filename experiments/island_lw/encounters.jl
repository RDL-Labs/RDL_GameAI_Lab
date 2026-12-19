# Stage 2. Trusted six-zone archive only. Reuse the real clock, herd, gaze
# and second-by-second motion. Keep the historical static probe separate.
include("encounter_checks.jl")
include("window_391.jl")

function historical_sight(camp,history)
    row=JSON3.read(history[354])
    point=Tuple(row.locations[14].point).-Tuple(camp.land.origin)
    observer=camp.people.positions["npc_a"]
    @test row.day==354 && row.bodies[14].alive
    # The history lacks headings and previous-second displacements.
    a=LW.island_deer_view(camp,observer,WATCH_YAWS["npc_a"],point,nothing,1.)
    b=LW.island_person_view(camp,point,pi,observer,nothing,1.)
    @test !isnothing(a) && !isnothing(b) && a["moving"]===b.moving===nothing
    (;day=row.day,deer=14,point,actor="npc_a",assumed_deer_gaze="west",
        assumed_light=1.,human_view=a,deer_view=b)
end

function encounter_day(saved,day,history)
    island=saved.run.trial.island_run
    herd=island.herd
    window=check_window(saved,JSON3.read(history[day-1]))
    camp=LW.island_encounter_camp(window,WATCH_POSITIONS)
    @test all(i->(camp.people.obstacles[i+1].x,camp.people.obstacles[i+1].z,
        camp.people.obstacles[i+1].radius)==(window.obstacles[i].x,window.obstacles[i].z,
        window.obstacles[i].radius),eachindex(window.obstacles))
    @test length(camp.people.bodies)==length(camp.houses)==4
    layout=(;window.landscape.origin,camp.people.positions,yaw=WATCH_YAWS,
        camp.fire,camp.houses,camp.torches,camp.facilities,camp.tower,original_solids=length(window.obstacles))
    ticks=Ref(0)
    occupied=Ref(0)
    previous=Ref{Union{Nothing,NamedTuple}}(nothing)
    nearby=NamedTuple[]
    function observe(stamp)
        sec=stamp.local_us÷1_000_000
        @assert stamp.world_day==day && ticks[]==sec && stamp.world_us==herd.tick*1_000_000
        frame=LW.island_encounters(camp,herd,WATCH_YAWS,stamp.illumination;previous=previous[])
        previous[]=frame.positions
        ticks[]+=1
        occupied[]+=!isempty(frame.positions.deer)
        isempty(frame.pairs) && return
        @assert sum(length,values(frame.human_views))==count(p->p.human_sees,frame.pairs)
        @assert sum(length,values(frame.deer_views))==count(p->p.deer_sees,frame.pairs)
        for pair in frame.pairs
            push!(nearby,(;sec,pair...,point=frame.positions.deer[pair.deer],
                gaze=herd.gaze[pair.deer],stamp.illumination))
        end
    end
    result=LW.island_day!(saved.run,saved.model;day,ecology=Deer,acorn_decay=saved.acorn_decay,
        place_checks=saved.place_checks,whole_herd=saved.whole_herd,joined_day=day,observe)
    @test result.day==day && ticks[]==DAY
    by_pair=map(unique(p->(p.actor,p.deer),nearby)) do first_sample
        samples=filter(p->p.actor==first_sample.actor && p.deer==first_sample.deer,nearby)
        mutual=filter(p->p.human_sees && p.deer_sees,samples)
        (;first_sample.actor,first_sample.deer,near=length(samples),
            human_sees=count(p->p.human_sees,samples),deer_sees=count(p->p.deer_sees,samples),
            visible_motion=count(p->p.visible_motion,samples),mutual=length(mutual),
            first_mutual=isempty(mutual) ? nothing : first(mutual).sec,
            last_mutual=isempty(mutual) ? nothing : last(mutual).sec,
            nearest=argmin(p->p.gap,samples))
    end
    # Distinguish pair-seconds from elapsed time with at least one mutual view.
    mutual_at=zeros(Int,DAY)
    for p in nearby
        p.human_sees && p.deer_sees && (mutual_at[p.sec+1]+=1)
    end
    summary=(;day,result.alive,ticks=ticks[],occupied=occupied[],near=length(nearby),
        human_sees=count(p->p.human_sees,nearby),deer_sees=count(p->p.deer_sees,nearby),
        mutual=sum(mutual_at),mutual_seconds=count(>(0),mutual_at),peak_pairs=maximum(mutual_at),
        visible_motion=count(p->p.visible_motion,nearby),by_pair)
    (;summary,layout,nearby,camp)
end

function encounter_replay(folder,initial_day,day,history,out)
    source=joinpath(folder,"day-$initial_day.jls")
    input_sha=bytes2hex(open(sha256,source))
    saved=deserialize(source)
    @test saved.run.elapsed==initial_day && saved.layout==:zones && saved.whole_herd &&
        saved.version==VERSION && saved.search_config==Deer.DEER_PLACE_SEARCH &&
        saved.decay_config==Deer.ACORN_DECAY
    # Advance before joining. No prior presence, altered release or stimulus.
    for warm_day in initial_day+1:day-1
        LW.island_day!(saved.run,saved.model;day=warm_day,ecology=Deer,acorn_decay=saved.acorn_decay,
            place_checks=saved.place_checks,whole_herd=saved.whole_herd)
    end
    trial=encounter_day(saved,day,history)
    if day==391
        reference=JSON3.read(read(joinpath(@__DIR__,"clock_391.json"),String))
        @test input_sha==reference.input_sha
        digest=state_digest(saved)
        @test digest==reference.baseline
        @test trial.summary.near==0 && trial.summary.occupied==0
    else
        check_window(saved,JSON3.read(history[day]))
        digest=nothing
        @test trial.summary.mutual>0 && trial.summary.visible_motion>0
    end
    @test input_sha==bytes2hex(open(sha256,source))
    open(joinpath(out,"pairs-$day.jsonl"),"w") do io
        for sample in trial.nearby
            println(io,JSON3.write(sample))
        end
    end
    println("Day ",day," ",JSON3.write(trial.summary))
    flush(stdout)
    (;trial.summary,trial.layout,input_sha,digest,
        static_probe=day==391 ? historical_sight(trial.camp,history) : nothing)
end

function compare_encounters(folder,out)
    ispath(out) && error("choose a fresh output directory")
    mkpath(out)
    println("Six zones | 390 -> 391 and 360 -> 364 | four fixed human positions, outward gaze, ",
        "saved deer movement, contact-world structures and lighting, one sample per second. ",
        "No role labels, reaction, food, replenishment, training or action. Day 354 static test only.")
    flush(stdout)
    history=readlines(joinpath(folder,"days.jsonl"))
    late=encounter_replay(folder,390,391,history,out)
    GC.gc()
    early=encounter_replay(folder,360,364,history,out)
    @test early.layout==late.layout
    (;layout=late.layout,late.static_probe,attention_run=false,species_recognition_run=false,
        runs=[(;trial.input_sha,trial.digest,trial.summary...)
        for trial in (early,late)])
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("encounters.jl SIX_ZONE_RUN_DIR NEW_OUTPUT")
    result=Ref{NamedTuple}()
    @testset "Seasonal island encounters" begin
        result[]=compare_encounters(ARGS...)
    end
    open(joinpath(ARGS[2],"comparison.json"),"w") do io
        JSON3.pretty(io,result[])
    end
end
