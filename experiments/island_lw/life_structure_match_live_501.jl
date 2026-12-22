# Paired diagnostic in a disposable LW, followed by two whole-day replays
# in reverse order. The ordinary measurements have no dispatch or clocks here.
include("life_probe_copy.jl")
function instrument_matching!(root)
    path=joinpath(root,"src/lw/perception/local_structures.jl")
    code=read(path,String)
    anchor="function update_structures!("
    @assert count(anchor,code)==1
    hook="update_structures!(s,ob,r)=Main.compare_live_update!(s,ob,r)\n"
    write(path,replace(code,anchor=>hook*"function current_update_structures!("))
end
load_life_probe(();before_load="instrument_matching!(trial_root)\n")
include("life_structure_match_checks.jl")
include("life_memory_pair_501.jl")

function compare_live_update!(state,ob,receipt)
    match_mode[]===:after && return LW.current_update_structures!(state,ob,receipt)
    match_mode[]===:before && return OriginalStructureUpdate.update_structures!(state,ob,receipt)
    # Keep an independent copy of each actor's structure memory across ticks.
    # Only the current observation and the movement receipt are shared inputs.
    prior=get!(prior_memories,state) do
        deepcopy(state)
    end
    old_first=iseven(length(match_pairs))
    if old_first
        before=time_memory_update!(OriginalStructureUpdate.update_structures!,prior,ob,receipt)
        after=time_memory_update!(LW.current_update_structures!,state,ob,receipt)
    else
        after=time_memory_update!(LW.current_update_structures!,state,ob,receipt)
        before=time_memory_update!(OriginalStructureUpdate.update_structures!,prior,ob,receipt)
    end
    @test isequal(prior,state)
    push!(match_pairs,(;old_first,before,after))
    state
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_structure_match_live_501.jl OLD_CHECKOUT FIRST5 REFERENCE NEW_JSON")
    @testset "Day 501: structure memory against eaeeeeef" live_match_day(ARGS[2:end]...)
end
