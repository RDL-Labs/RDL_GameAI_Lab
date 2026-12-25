# Replay one day from a trusted summer checkpoint. No additional draws or policy changes.
# The warm-up mode differs from the original summer run only in its stop day.
if length(ARGS)==3 && ARGS[1]=="prepare" && abspath(PROGRAM_FILE)==@__FILE__
    let file=joinpath(@__DIR__,"life_summer.jl")
        program=read(file,String)
        @assert count("    days=10",program)==1
        include_string(Main,replace(program,"    days=10"=>"    days=5"),file)
    end
    summer_life(ARGS[2],ARGS[3];deer_enabled=false)
    exit()
end

include("life_probe_copy.jl")
include("life_camp_controls.jl")
const CAMP_ACTOR="npc_b"
const camp_streams=Dict{String,IO}()
const camp_stock=Ref{Any}(nothing)
load_life_probe([
    "route_review=mb_simulation ? mb_route_observer(mb_maps[a],now) : nothing" =>
        """Main.camp_arm[]!==:normal && a==Main.CAMP_ACTOR && family=="food" &&
           phase=="exploration" && target===nothing && Main.configured_camp_contrast!(s,candidates)""",
    "if haskey(plan,\"social_peer\")" =>
        """Main.camp_arm[]===:normal && a==Main.CAMP_ACTOR && family=="food" &&
           Main.camp_draw(now,s,candidates,plan,mb_maps[a],target,moves[a],w.positions[a],yaw[a])""",
    "s.h_mode==:forecast_difference && (completion_reward=goal ? last(s.events).reward : nothing)" =>
        """Main.camp_arm[]===:normal && a==Main.CAMP_ACTOR && t.family=="food" &&
           Main.camp_result(t.source,last(s.events),mb_maps[a])""",
    "island_life.observe_tick(tick_time,w,previous," =>
        "Main.camp_arm[]===:normal && Main.camp_supply(tick_time,food,stock)"
])
include("life_continue.jl")

camp_emit(name,row)=println(camp_streams[name],JSON3.write(row))

# This is a world-side check only, never part of the actor's evidence.
function camp_supply(stamp,food,stock)
    occupied=findall(>(0),stock)
    state=[(;ref=i-1,n=stock[i],x=food[i].x,z=food[i].z) for i in occupied]
    if !isequal(camp_stock[],state)
        camp_emit("supply",(;after=stamp.local_us÷1_000_000+1,sites=state))
        camp_stock[]=state
    end
end

function camp_option(loop,p,prob)
    method=p["method"]
    node=loop.methods[method]
    parts=LW.method_score_parts(loop,p)
    place=get(p,"mb_search_resistance",nothing)
    estimate=get(p,"mb_parent_estimate",nothing)
    budget=estimate===nothing ? nothing : get(estimate,"planning",nothing)
    (;method,action=p["action"],priority=p["priority"],prior=get(p,"observation_log_prior",0.),
      cell=place===nothing ? nothing : get(place,"cell",nothing),
      learned=parts.learned,H=node.H,forecast_H=get(p,"forecast_H",nothing),penalty=parts.penalty,
      score=parts.score,prob,place_H=place===nothing ? nothing : place["effort"],
      unknown=place===nothing ? nothing : get(place,"unknown",nothing),
      place_cost=place===nothing ? 0. : place["penalty"],
      bonus=place===nothing ? 0. : get(place,"bonus",0.),
      budget_cost=budget===nothing ? 0. : budget["penalty"],
      return_cost=haskey(p,"mb_return_outlook") ? p["mb_return_outlook"]["pressure"] : 0.)
end

function camp_draw(now,loop,candidates,plan,memory,target,move,actor_position,yaw)
    @assert loop.probabilistic && loop.h_mode==:forecast_difference
    probs=LW.method_distribution(loop,candidates)
    selected=only(findall(c->c["method"]==plan["method"],candidates))
    @assert probs[selected]≈plan["selection_probability"]
    options=[camp_option(loop,p,q) for (p,q) in zip(candidates,probs)]
    acquisition=get(memory,"acquisition",nothing)
    choice=acquisition===nothing ? nothing : acquisition["choice"]
    technique=choice===nothing ? nothing : choice["technique"]
    summary=technique===nothing ? nothing : get(acquisition["methods"],technique,nothing)
    frame=memory["current"]
    resistance=get(memory,"food_search_resistance",nothing)
    grid=resistance===nothing ? nothing : get(resistance,"frontier",nothing)
    cell=grid===nothing ? nothing : LW.mb_search_cell(grid)
    effort=grid!==nothing ? LW.mb_search_cell_effort(get(grid["cells"],cell,nothing)) :
        frame===nothing || resistance===nothing ? nothing : get(resistance["effort"],frame.key,0.)
    sec=mod(now÷1_000_000,DAY)
    latest=acquisition===nothing || isempty(acquisition["records"]) ? nothing : last(acquisition["records"])
    review=latest===nothing || latest["us"]!=now ? nothing :
        (;reason=latest["review_reason"],choice=latest["choice"],
          alternatives=[(;method=p["method"],prob=q) for (p,q) in zip(latest["candidates"],latest["probabilities"])])
    camp_emit("draws",(;sec,source=loop.trial.source,position=actor_position,yaw,parent=loop.H,threshold=loop.threshold,review,
        technique,technique_H=summary===nothing ? nothing : summary["H"],
        acquisition=choice===nothing ? nothing : choice["method"],
        target=target!==nothing,visible=length(move["visible"]),cell,effort,selected,options))
end

function camp_result(source,event,memory)
    @assert event.source==source
    records=memory["parent_mb"]["records"]
    observed=!isempty(records) && last(records)["source"]==source
    evidence=observed ? last(records) : nothing
    camp_emit("results",(;source,method=event.method,before=event.H_before,after=event.H_after,
        parent_before=event.goal_H_before,parent_after=event.goal_H_after,increment=event.goal_H_increment,
        forecast=event.method_forecast,goal=event.goal_E,
        causes=observed ? (;delay=evidence["delay"],stagnation=evidence["stagnation"],
            energy=evidence["energy_excess"],budget=evidence["planning_pressure"],child=evidence["child_debt"]) : nothing))
end

function camp_trace(prefix,reference,out)
    digest(file)=bytes2hex(open(sha256,file))
    archive=joinpath(prefix,"joined-500.jls")
    input_path=joinpath(prefix,"input.json")
    source_sha=digest(archive)
    @test digest(input_path)==digest(joinpath(reference,"input.json"))
    readrow(dir,d)=JSON3.read(read(joinpath(dir,"day-$d.json"),String),Dict{String,Any})
    for d in 496:500
        left=readrow(prefix,d);right=readrow(reference,d)
        pop!(left,"elapsed_s");pop!(right,"elapsed_s")
        @test isequal(left,right)
    end
    joined=deserialize(archive)
    input=JSON3.read(read(input_path,String))
    @assert LW.island_life_check_resume(joined,input,Deer)==5 && !joined.island.deer_enabled
    torches=LW.camp_torches(input.scene,LW.personal_houses(input.scene,LW.IDS))
    beacons=[(;x=o.x,z=o.z,intensity=o.light_source) for o in
        Iterators.flatten((input.scene.obstacles,input.scene.visual_landmarks,torches))
        if hasproperty(o,:light_source) && o.light_source>0]
    stats=Dict(a=>life_day_metrics() for a in LW.IDS)
    trips=joined.trips
    mkdir(out)
    camp_stock[]=nothing
    function observe_tick(stamp,w,previous,receipts,activity,cargo)
        life_measure!(stats,trips,stamp,w,previous,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000
        sig=previous[CAMP_ACTOR]
        camp_emit("steps",(;sec,position=w.positions[CAMP_ACTOR],sig))
        if (sec+1)%1200==0
            foreach(flush,values(camp_streams))
            println("501: ",sec+1);flush(stdout)
        end
    end
    result=try
        for stream in ("draws","steps","results","supply")
            camp_streams[stream]=open(joinpath(out,stream*".jsonl"),"w")
        end
        LW.island_life_continue!(joined,input;ecology=Deer,observe_tick)
    finally
        foreach(close,values(camp_streams))
    end
    @test result.island.day==501 && !result.island.deer_enabled
    actual=life_row(result,stats,trips,joined.local_food,0.)
    row=JSON3.read(JSON3.write(actual),Dict{String,Any})
    daily=readrow(reference,501)
    for (k,v) in row
        k=="elapsed_s" && continue
        @test isequal(daily[k],v)
    end
    # The ten-day archive has a full action history, but not the day-six RNG state.
    original=deserialize(joinpath(reference,"joined-505.jls")).state
    cutoff=6DAY*1_000_000
    recorded=filter(e->e["us"]<cutoff,original[:events])
    @test !isempty(recorded) && isequal(recorded,result.state[:events])
    for day in 1:6, k in ("physical","counts","home_activity")
        @test isequal(original[:daily][day][k],result.state[:daily][day][k])
    end
    @test source_sha==digest(archive)
    life_write(joinpath(out,"completed.json"),(;day=501,actor=CAMP_ACTOR,events=length(recorded),
        source_sha,input_sha=digest(input_path),reference_sha=digest(joinpath(reference,"joined-505.jls")),
        home=LW.ISLAND_DISTRICT.local_home,inner=LW.HOME_ACTIVITY_RADIUS,outer=LW.ISLAND_DISTRICT.clearing,beacons))
end
if abspath(PROGRAM_FILE)==@__FILE__
    controls=length(ARGS)==4 && ARGS[4]=="--controls"
    length(ARGS)==3 || controls || error("life_camp_trace.jl FIVE_DAY_DIR TEN_DAY_DIR NEW_TRACE_DIR [--controls]")
    println("501, four people, deer off, seed 20261007. B food choices and feedback, unchanged.")
    controls && println("Additional temporary controls: first ",camp_duration,
        " s, B only, exploration phase without a target. Group worn scans, omit dim walks, both.")
    flush(stdout)
    @testset "Summer camp: unchanged food choices and outcomes" camp_trace(ARGS[1:3]...)
    controls && @testset "Separate local controls" camp_contrasts(ARGS[1],ARGS[3])
end
