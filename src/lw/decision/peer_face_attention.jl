# Estimate which remembered shapes a closer look could separate. Only the
# current range band and observed bearing are available. Assume a lit frontal
# face at the far edge of the band, so the forecast may be wrong.
function peer_face_forecast(recalled, range_upper, bearing, rho)
    rules = COMMUNICATION_FACE_RULES
    resolution = max(0.,cosd(bearing)) / (1+(range_upper/rules.distance_scale)^2) *
                 (rules.rho_base+(1-rules.rho_base)*rho)
    steps = max(1,round(Int,rules.maximum_steps*resolution))
    features = ntuple(length(recalled.features)) do i
        resolution >= rules.feature_thresholds[i] ?
            round(steps*recalled.features[i])/steps : nothing
    end
    PeerFacePatch(true,recalled.deviation,features,any(!isnothing,features) ? steps : 0)
end

# One silhouette and one instant. Identity attention may already have paid
# for a finer look. An expression can change even if a person's outline has
# not moved. Do not reuse the previous expression or feed it into identity.
function attend_peer_face(read_patch, memory, levels, initial, range_upper, bearing; loss, cost)
    all(x->isfinite(x) && x>=0,(loss,cost)) || throw(ArgumentError("invalid face attention values"))
    seen = read_patch(levels[initial])
    before = peer_face_match(memory,seen)
    pool = before.candidates
    selected = relational_best(initial:length(levels)) do level
        level == initial && return relational_transition(0.,0.)
        (iszero(loss) || length(pool)<2) && return nothing
        # With equal support, the chance of choosing the correct example
        # among k compatible examples is 1/k. Average over the recalled set.
        expected = 0.
        for id in pool
            projected = peer_face_forecast(memory[id],range_upper,bearing,levels[level])
            remaining = count(i->compatible_peer_face(memory[i],projected),pool)
            expected += 1/remaining
        end
        gain = loss*(expected-1)/length(pool)
        relational_transition(0.,gain;cost=(level-initial)*cost)
    end
    level = selected.candidate
    observed = level == initial ? seen : read_patch(levels[level])
    after = level == initial ? before : peer_face_match(memory,observed)
    (;before,after,observed,rho=levels[level],inspected=level!=initial,
      cost=selected.field.cost,net=selected.field.expected)
end
