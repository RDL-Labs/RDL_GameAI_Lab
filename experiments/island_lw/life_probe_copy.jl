# Insert one read-only trace hook before the anchor, in the same disposable
# source tree that four_actors.jl prepares for all island experiments.
function instrument_life_copy(root,anchor,hook)
    file=joinpath(root,"src/lw/simulation/day.jl")
    code=read(file,String)
    @assert length(findall(anchor,code))==1
    write(file,replace(code,anchor=>hook*"\n"*anchor))
end
function load_life_probe(anchor,hook)
    roster=joinpath(@__DIR__,"four_actors.jl")
    source=read(roster,String)
    start="include(joinpath(trial_root,"
    @assert length(findall(start,source))==1
    insert="instrument_life_copy(trial_root,$(repr(anchor)),$(repr(hook)))\n"
    include_string(Main,replace(source,start=>insert*start),roster)
end
