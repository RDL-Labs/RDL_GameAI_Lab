# Local materials trial: one shared world per tree state, one vessel per tree.
const SAP_DAYS_PER_UNIT = 1
sap_site(tree::Int) = Symbol("sap_tree_",tree)

# As for basket transport, the caller supplies the destination after a completed trip.
function carry_vessel!(world::Materials.World, id::Int, destination::Symbol)
    piece = world.pieces[id]
    Materials.properties(piece).retains_water || return :not_a_vessel
    piece.collecting && return :installed
    world.transport.piece_sites[id] = destination
    :arrived
end

function install_sap_vessel!(state::TreeResources, world::Materials.World, tree::Int, id::Int, day::Int)
    day >= state.last_harvest_day || throw(ArgumentError("past tree state unavailable"))
    state.trees[tree].kind == TREE_EXUDATES.sap.kind || return :no_sap
    piece = world.pieces[id]
    Materials.properties(piece).retains_water || return :not_a_vessel
    piece.collecting && return :installed
    piece.contents == 0 || return :not_empty
    haskey(state.sap_vessels, tree) && return :occupied
    world.transport.piece_sites[id] == sap_site(tree) || return :out_of_reach
    state.sap_vessels[tree] = (id,day)
    piece.collecting = true
    state.last_harvest_day = day
    :installed
end

# Resolve elapsed flow at pickup only. A slot starts renewing when it drips,
# even if the vessel is left in place for several weeks.
function retrieve_sap_vessel!(state::TreeResources, world::Materials.World, tree::Int, id::Int, day::Int)
    day >= state.last_harvest_day || throw(ArgumentError("past tree state unavailable"))
    installation = get(state.sap_vessels,tree,nothing)
    installation === nothing && return :not_installed
    id == first(installation) || return :wrong_vessel
    piece = world.pieces[id]
    piece.collecting && world.transport.piece_sites[id] == sap_site(tree) || return :not_installed
    slots = 1:exudate_capacity(state.trees[tree],TREE_EXUDATES.sap)
    ready = [get(state.ready,(tree,:sap,i),0) for i in slots]
    time = last(installation)
    capacity = Materials.properties(piece).capacity
    amount = 0
    while amount < capacity && day-time >= SAP_DAYS_PER_UNIT
        i = argmin(ready)
        time = max(time + SAP_DAYS_PER_UNIT,ready[i])
        time > day && break
        ready[i] = Base.Checked.checked_add(time,TREE_EXUDATES.sap.days)
        amount += 1
    end
    amount == 0 && return :pending
    for i in slots
        ready[i] > 0 && (state.ready[(tree,:sap,i)] = ready[i])
    end
    state.last_harvest_day = day
    piece.contents = amount
    piece.liquid = :sap
    piece.collecting = false
    delete!(state.sap_vessels,tree)
    :collected
end
