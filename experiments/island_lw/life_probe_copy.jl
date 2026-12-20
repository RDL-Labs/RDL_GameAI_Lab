# Insert a probe before a unique anchor in the disposable source tree
# that four_actors.jl prepares for island experiments.
function instrument_life_copy(root,anchor,hook)
    file=joinpath(root,"src/lw/simulation/day.jl")
    code=read(file,String)
    @assert length(findall(anchor,code))==1
    write(file,replace(code,anchor=>hook*"\n"*anchor))
end
load_life_probe(anchor,hook)=load_life_probe((anchor=>hook,))
# Load only trusted local snapshots. The waking driver is the last function
# in mb_map.jl in both reference revisions.
function wake_source(root)
    code=read(joinpath(root,"src/lw/learning/mb_map.jl"),String)
    code[first(only(findall("function mb_simulate!(",code))):end]
end
function load_life_probe(hooks;before_load="")
    roster=joinpath(@__DIR__,"four_actors.jl")
    source=read(roster,String)
    start="include(joinpath(trial_root,"
    @assert length(findall(start,source))==1
    insert=join(("instrument_life_copy(trial_root,$(repr(anchor)),$(repr(hook)))\n"
        for (anchor,hook) in hooks))
    include_string(Main,replace(source,start=>insert*before_load*start),roster)
end
