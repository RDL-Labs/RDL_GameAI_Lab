module LW
include("world/plant_traits.jl")
include("world/materials.jl")
include("simulation/integrated.jl")
include("world/generation.jl")
include("world/branch_wind.jl")
include("world/clay_sites.jl")
include("world/island_settlement.jl")
include("world/island_window.jl")
include("perception/island_encounters.jl")
include("world/island_acorns.jl")
include("simulation/island_day.jl")
include("world/sap_collection.jl")
include("world/adhesion.jl")
include("world/binding.jl")
include("world/fibers.jl")
include("simulation/policies.jl")
export run_integrated, lw_day, StatelessPolicy, StatefulPolicy, step_policies!
end
