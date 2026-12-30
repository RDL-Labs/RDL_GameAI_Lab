# Local probe. No speaker, style, emotion, cause or person key in a patch.
# Only pass the precision of *visible* features, never exact viewing geometry.
struct PeerFacePatch
    visible::Bool
    deviation::Union{Nothing,Float64}
    features::NTuple{6,Union{Nothing,Float64}}
    steps::Int
end

function peer_face_patch(observed)
    features = values(observed["features"])
    steps = if any(!isnothing,features)
        max(1,round(Int,COMMUNICATION_FACE_RULES.maximum_steps*observed["effective_resolution"]))
    else
        0
    end
    PeerFacePatch(observed["visible"],observed["shape_deviation"],features,steps)
end

# The same continuous shape can round differently at non-nested resolutions.
# Keep a hypothesis while the two half-step intervals overlap. Missing parts
# supply no evidence. The coarse deviation is a constraint, not a second vote.
function compatible_peer_face(recalled::PeerFacePatch, seen::PeerFacePatch)
    recalled.deviation == seen.deviation || return false
    seen.steps == 0 && return true
    tolerance = .5/recalled.steps + .5/seen.steps
    for i in eachindex(seen.features)
        observed = seen.features[i]
        observed === nothing && continue
        abs(recalled.features[i] - observed) <= tolerance || return false
    end
    true
end

function peer_face_match(memory, seen::PeerFacePatch)
    seen.visible || return (status=:unseen,candidates=Int[])
    seen.deviation === nothing && return (status=:unresolved,candidates=Int[])
    candidates = findall(row->compatible_peer_face(row,seen),memory)
    status = isempty(candidates) ? :unfamiliar : length(candidates)>1 ? :ambiguous :
             seen.steps == 0 ? :coarse_only : :distinct
    (;status,candidates)
end

# Store a whole observed example under an observer-local index. A partial
# observation can be compared with it, not silently filled in as a new example.
function remember_peer_face!(memory, sample::PeerFacePatch)
    sample.visible && sample.deviation !== nothing && sample.steps > 0 &&
        all(!isnothing,sample.features) || return nothing
    index = findfirst(==(sample),memory)
    index !== nothing && return index
    push!(memory,sample)
    length(memory)
end
