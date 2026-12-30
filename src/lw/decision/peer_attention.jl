# Local decision for an outstanding contact, e.g. "I need to find Haru".
# The question is whether this silhouette is the intended recipient. No world
# key, future position or detailed observation is available in the forecast.
struct PeerLookPlan
    rho::Symbol
    reason::Symbol
    candidates::Int
    avoided_loss::Float64
    cost::Float64
end
peer_hold(reason, candidates=0) = PeerLookPlan(:coarse, reason, candidates, 0., 0.)

# One observer and one task. The recalled roster is a snapshot. Rebuild the
# focus when the recipient, appearance memory, stakes or costs change.
mutable struct PeerFocus
    target::String
    memory::Dict{String,NTuple{5,Float64}}
    loss::Float64
    cost::Float64
    plans::Dict{Tuple{NTuple{5,Bool},Int},PeerLookPlan}
    previous::Vector{Union{Nothing,PeerGlance}}
    checked::Vector{Union{Nothing,PeerGlance}}
    decisions::Vector{PeerLookPlan}
    last_us::Int
end

function PeerFocus(memory, target; loss, cost)
    haskey(memory,target) || throw(ArgumentError("unremembered contact"))
    all(x->isfinite(x) && x>=0,(loss,cost)) || throw(ArgumentError("invalid attention values"))
    PeerFocus(target,copy(memory),loss,cost,Dict{Tuple{NTuple{5,Bool},Int},PeerLookPlan}(),
              Union{Nothing,PeerGlance}[],Union{Nothing,PeerGlance}[],PeerLookPlan[],-1)
end

function peer_focus_plan(focus, seen)
    seen.bins == peer_identity_bins(seen.far,"coarse") || error("expected a coarse observation")
    target = focus.memory[focus.target]
    visible = map(!isnothing,seen.features)
    count(visible) >= PEER_IDENTITY_RULES.minimum || return peer_hold(:insufficient_view)
    for i in eachindex(visible)
        visible[i] && peer_identity_code(target[i],seen.bins) != seen.features[i] &&
            return peer_hold(:other)
    end
    # At this point every observed bin matches the target. Only the visibility
    # mask and distance cap affect the predicted split of these memory rows.
    cap = peer_identity_bins(seen.far,"fine")
    get!(focus.plans,(visible,cap)) do
        function matching(bins)
            count(values(focus.memory)) do profile
                all(i->!visible[i] || peer_identity_code(profile[i],bins) ==
                                      peer_identity_code(target[i],bins), eachindex(visible))
            end
        end
        n = matching(seen.bins)
        n == 1 && return peer_hold(:already_distinct,n)
        (cap == seen.bins || matching(cap) > 1) && return peer_hold(:no_split,n)
        # With equal prior weight among n lookalikes, the chance of missing
        # this intended contact is 1/n. A finer look resolves that question
        # if its predicted signature separates the target from all the others.
        avoided = focus.loss / n
        choice = relational_best((:coarse,:medium,:fine)) do rho
            rho === :coarse && return relational_transition(0.,0.)
            bins = peer_identity_bins(seen.far,String(rho))
            bins < cap && matching(bins) > 1 && return nothing
            cost = focus.cost * log2(bins/seen.bins)
            relational_transition(0.,avoided;cost)
        end
        choice.candidate === :coarse && return peer_hold(:too_costly,n)
        PeerLookPlan(choice.candidate,:inspect,n,avoided,choice.field.cost)
    end
end

# Refining a visible patch cannot expose the hidden side of the person,
# or change what one already saw at lower resolution.
function peer_refines(seen, detail, rho)
    detail.heading == seen.heading && detail.near == seen.near && detail.far == seen.far &&
        detail.bins == peer_identity_bins(seen.far,String(rho)) || return false
    scale = div(detail.bins,seen.bins)
    all(eachindex(seen.features)) do i
        code = detail.features[i]
        (code === nothing ? nothing : div(code,scale)) === seen.features[i]
    end
end

"""The callback refines just the chosen anonymous slot in this same frame.
Each fresh observation is committed to the tracker once. Repeated, unchanged
evidence maintains a tentative track without issuing another confirmation."""
function attend_peers!(tracker, focus::PeerFocus, glances, now_us, refine;
                       motion, complete=true, continuous=true, support=nothing)
    now_us > tracker.last_us || error("peer tracking requires a fresh observation")
    uninterrupted = continuous && focus.last_us == tracker.last_us
    focus.previous, focus.checked = focus.checked, focus.previous
    fill!(resize!(focus.checked,length(glances)),nothing)
    empty!(focus.decisions)
    function inspect(j, seen, link)
        if uninterrupted && link != 0 && focus.previous[link] === seen
            focus.checked[j] = seen
            push!(focus.decisions,peer_hold(:unchanged))
            return seen,false
        end
        plan = peer_focus_plan(focus,seen)
        push!(focus.decisions,plan)
        if plan.reason === :inspect
            detail = refine(j,plan.rho)
            peer_refines(seen,detail,plan.rho) ||
                error("inspection changed silhouette or resolution")
            return detail,true
        end
        # At this resolution several people fit. A past encounter can
        # suggest one of them, but cannot confirm the person or raise rho.
        # Let a continuous track carry its own hypothesis until contradicted.
        if plan.reason === :no_split && support !== nothing &&
           (link == 0 || tracker.previous[link].guess === nothing)
            evidence = support[j]
            return seen,evidence !== nothing && !isempty(evidence)
        end
        seen,plan.reason === :already_distinct
    end
    rows = track_peers!(tracker,focus.memory,glances,now_us;motion,complete,continuous,support,inspect)
    for (j,row) in pairs(rows)
        # A failed lookup after a finer look is also evidence. Don't pay to
        # see the same unknown face until the view or the memory changes.
        if confirmed_peer(row) !== nothing || row.status === :unknown
            focus.checked[j] = glances[j]
        end
    end
    focus.last_us = now_us
    rows
end
