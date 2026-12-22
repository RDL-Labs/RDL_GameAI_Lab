include("life_probe_copy.jl")
function instrument_ground_update!(root)
    path=joinpath(root,"src/lw/perception/ground_continuity.jl")
    code=read(path,String)
    anchor="function update_ground!("
    @assert count(anchor,code)==1
    hook="update_ground!(s,v,r,p=nothing)=Main.compare_ground_update!(s,v,r,p)\n"
    write(path,replace(code,anchor=>hook*"function current_update_ground!("))
end
load_life_probe(();before_load="instrument_ground_update!(trial_root)\n")
include("life_ground_update_checks.jl")
include("life_memory_pair_501.jl")

function compare_ground_update!(state,ob,receipt,patterns)
    match_mode[]===:after && return LW.current_update_ground!(state,ob,receipt,patterns)
    match_mode[]===:before && return OriginalGroundUpdate.update_ground!(state,ob,receipt,patterns)
    prior=get!(prior_memories,state) do
        deepcopy(state)
    end
    # day.jl updates these separately between calls. Retain independent
    # band records, points, events and histories throughout the replay.
    prior["structures"]=state["structures"]
    prior["selections"]=state["selections"]
    old_first=iseven(length(match_pairs))
    if old_first
        before=time_memory_update!(OriginalGroundUpdate.update_ground!,prior,ob,receipt,patterns)
        after=time_memory_update!(LW.current_update_ground!,state,ob,receipt,patterns)
    else
        after=time_memory_update!(LW.current_update_ground!,state,ob,receipt,patterns)
        before=time_memory_update!(OriginalGroundUpdate.update_ground!,prior,ob,receipt,patterns)
    end
    @test isequal(prior,state)
    @test all(zip(prior["models"],state["models"])) do (a,b)
        typeof(a["points"])===typeof(b["points"]) &&
            (a["points"]===a["current_points"])==(b["points"]===b["current_points"])
    end
    push!(match_pairs,(;old_first,before,after))
    state
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_ground_update_live_501.jl OLD_CHECKOUT FIRST5 REFERENCE NEW_JSON")
    @testset "Day 501: ground memory against 9e9aca5a" live_match_day(ARGS[2:end]...)
end
