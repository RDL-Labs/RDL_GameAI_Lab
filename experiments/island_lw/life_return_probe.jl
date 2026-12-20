# Inspect one exploration prefix. Only the temporary four-person copy is
# instrumented. A separate saved day checks that we replayed the same actions.
function instrument_life_choices(root)
    file=joinpath(root,"src/lw/simulation/day.jl")
    code=read(file,String)
    anchor="plan=choose_method!(s,candidates,source)"
    @assert length(findall(anchor,code))==1
    hook="family==\"food\" && Main.life_choice(a,now,s,candidates,mb_maps[a])"
    write(file,replace(code,anchor=>hook*"\n                            "*anchor))
end
roster=joinpath(@__DIR__,"four_actors.jl")
include_string(Main,replace(read(roster,String),"include(joinpath(trial_root,"=>
    "instrument_life_choices(trial_root)\ninclude(joinpath(trial_root,"),roster)
include("window_391.jl")

const link_examples=Dict{String,Any}()
function life_choice(a,now,loop,options,mb)
    haskey(link_examples,a) && return
    i=findfirst(p->p["method"]=="mb_return_link" && p["action"]=="scan",options)
    i===nothing && return
    j=findfirst(p->p["method"]=="step_0",options)
    j===nothing && return
    @assert loop.probabilistic
    probabilities=LW.method_distribution(loop,options)
    function describe(k)
        p=options[k]
        estimate=p["mb_parent_estimate"]
        budget=get(estimate,"planning",nothing)
        (;method=p["method"],priority=p["priority"],score=LW.method_score_parts(loop,p).score,
          probability=probabilities[k],upper=estimate["upper_actions"],
          penalty=budget===nothing ? nothing : budget["penalty"],
          seconds=budget===nothing ? nothing : budget["available_seconds"])
    end
    active=get(mb["parent_mb"]["active"],"food",nothing)
    deadline=active===nothing ? nothing : get(get(active["estimate"],"planning",LW.D()),"deadline_us",nothing)
    link_examples[a]=(;now,deadline,options=length(options),link=describe(i),step=describe(j))
end

struct EndOfExplorationProbe <: Exception end
function life_return_probe(dir,day,seconds)
    @assert 0<seconds<=DAY
    joined=deserialize(joinpath(dir,"joined-$(day-1).jls"))
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    elapsed=LW.island_life_check_resume(joined,input,Deer)
    start_us=elapsed*DAY*1_000_000
    stop_us=start_us+seconds*1_000_000
    function stop(stamp,args...)
        stamp.local_us==(seconds-1)*1_000_000 && throw(EndOfExplorationProbe())
    end
    @test_throws EndOfExplorationProbe LW.island_life_continue!(joined,input;ecology=Deer,observe_tick=stop)
    prefix(s)=[e for e in s[:events] if start_us<=e["us"]<stop_us]
    actual=prefix(joined.state)
    expected=prefix(deserialize(joinpath(dir,"joined-$day.jls")).state)
    @test !isempty(actual) && actual==expected
    println(length(actual)," action transitions. Start us = ",start_us)
    for a in LW.IDS
        example=get(link_examples,a,nothing)
        if example!==nothing
            step=actual[findlast(e->e["actor"]==a && e["us"]<=example.now,actual)]
            example=merge(example,(;action=step["action"],selected=step["method"]))
        end
        println(a," ",JSON3.write(example))
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_return_probe.jl OUTPUT_DIR DAY SECONDS")
    life_return_probe(ARGS[1],parse(Int,ARGS[2]),parse(Int,ARGS[3]))
end
