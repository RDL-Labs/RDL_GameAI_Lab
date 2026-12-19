# Match the ordinary four-person tests, without changing the default roster.
const trial_root=mktempdir(;prefix="island-lw-")
cp(normpath(joinpath(@__DIR__,"../../src")),joinpath(trial_root,"src"))
write(joinpath(trial_root,"src/data/lw_actor_ids.jl"),
    "const IDS=(\"npc_a\",\"npc_b\",\"npc_c\",\"npc_d\")\n")
include(joinpath(trial_root,"src/lw/LW.jl"))
