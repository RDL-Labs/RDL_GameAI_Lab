# Local probe only. One tracker per observer. No world refs, raw positions, or
# exact range: heading is the observer's yaw plus the visual bearing bin.
struct PeerGlance
    heading::Float64
    near::Float64
    far::Float64
    features::NTuple{5,Union{Int,Nothing}}
    bins::Int
end

# Only this adapter can dereference a visible silhouette. Keep range bands,
# never its exact distance, and correct rotations using the observer's own yaw.
function peer_glance(silhouette, positions, observer, yaw, roster, rho)
    ref = silhouette["ref"]
    p, q = positions[observer], positions[ref]
    angle = atand(p[1]-q[1], p[2]-q[2]) - yaw[ref]
    patch = peer_identity_patch(roster[ref]["features"], hypot(q[1]-p[1], q[2]-p[2]), angle, rho)
    PeerGlance(wrap_angle(yaw[observer]+silhouette["angle"]), silhouette["range_lower"],
               silhouette["range_upper"], patch.features, patch.bins)
end

struct PeerTrack
    glance::PeerGlance
    angular_speed::Float64
    guess::Union{Nothing,String}  # key in the observer's appearance memory
    status::Symbol
    rejected_H::Float64          # belongs to the old association, never the new person
end

confirmed_peer(track::PeerTrack) = track.status === :recognized ? track.guess : nothing

# Explicit encounter events, not per-tick contact duration. Keep this local to
# the observer. Do not reinforce a prediction by observing the prediction again.
struct PeerEncounters
    counts::Dict{Tuple{String,String},Dict{String,Int}}
end
PeerEncounters() = PeerEncounters(Dict{Tuple{String,String},Dict{String,Int}}())
function record_peer_encounter!(history::PeerEncounters, place, activity, track)
    key = confirmed_peer(track)
    (key === nothing || place === nothing || activity === nothing) && return false
    counts = get!(Dict{String,Int}, history.counts, (place,activity))
    counts[key] = get(counts, key, 0) + 1
    true
end
peer_support(history::PeerEncounters, place, activity) = get(history.counts, (place,activity), nothing)

# Mutual unique nearest neighbours. A tie is evidence for neither assignment.
struct PeerNearest
    cost::Float64
    index::Int
end
const NO_PEER_LINK = PeerNearest(Inf, 0)
function peer_nearer(best, cost, index)
    cost < best.cost && return PeerNearest(cost, index)
    cost == best.cost ? PeerNearest(cost, 0) : best
end

mutable struct PeerTracker
    previous::Vector{PeerTrack}
    current::Vector{PeerTrack}
    forward::Vector{PeerNearest}
    backward::Vector{PeerNearest}
    last_us::Int
    scans::Int
    scanned_rows::Int
    prediction_checks::Int
    continuations::Int
    conflicts::Int
end
PeerTracker() = PeerTracker(PeerTrack[], PeerTrack[], PeerNearest[], PeerNearest[], -1, 0, 0, 0, 0, 0)

function peer_motion_links!(tracker, glances, elapsed, motion)
    fill!(resize!(tracker.forward, length(tracker.previous)), NO_PEER_LINK)
    fill!(resize!(tracker.backward, length(glances)), NO_PEER_LINK)
    for (i, track) in pairs(tracker.previous)
        old = track.glance
        predicted = old.heading + track.angular_speed * elapsed
        for (j, seen) in pairs(glances)
            # Overlapping range bands give no evidence of radial movement.
            gap = max(0., old.near - seen.far, seen.near - old.far)
            lateral = abs(wrap_angle(seen.heading - predicted))
            lateral <= motion.bearing_margin && gap <= motion.range_speed * elapsed || continue
            cost = (lateral / motion.bearing_margin)^2 + (gap / (motion.range_speed * elapsed))^2
            tracker.forward[i] = peer_nearer(tracker.forward[i], cost, j)
            tracker.backward[j] = peer_nearer(tracker.backward[j], cost, i)
        end
    end
end

# A previous encounter in the observed place/activity can suggest a candidate
# among lookalikes. It cannot turn ambiguous visual evidence into confirmation.
function likely_peer(candidates, support)
    support === nothing && return nothing
    best, guess = 0, nothing
    for key in candidates
        evidence = get(support, key, 0)
        if evidence > best
            best, guess = evidence, key
        elseif evidence == best
            guess = nothing
        end
    end
    guess
end

function peer_prediction_H(expected, seen)
    observed = mismatched = 0
    for i in eachindex(seen.features)
        value = seen.features[i]
        value === nothing && continue
        observed += 1
        mismatched += peer_identity_code(expected[i],seen.bins) != value
    end
    mismatched == 0 && return 0.
    # A contradicted hypothesis ends here. Reuse the common difference rule
    # once for that hypothesis; an occluded feature is never a failed forecast.
    balance = forecast_difference_state()
    forecast_difference!(balance, 1., (observed-mismatched)/observed)
    balance["H"]::Float64
end

function peer_read!(tracker, memory, seen, prior, identify, support, full_scan)
    # Full scan is a comparison path. It tests the same prediction against all
    # memory rows, including the predicted key, at the SAME observed resolution.
    known = prior !== nothing && haskey(memory, prior)
    verdict = nothing
    if identify || (known && full_scan)
        verdict = peer_identity_match(memory, seen)
    end
    rejected_H = 0.
    if known
        if verdict === nothing || !(prior in verdict.candidates)
            tracker.prediction_checks += 1
            rejected_H = peer_prediction_H(memory[prior], seen)
        end
        if rejected_H > 0
            tracker.conflicts += 1
            prior = nothing
        end
    else
        prior = nothing
    end
    if rejected_H > 0 && verdict === nothing
        verdict = peer_identity_match(memory, seen)
    end
    if verdict !== nothing
        tracker.scans += 1
        tracker.scanned_rows += length(memory)
    end
    if !identify && rejected_H == 0
        prior !== nothing && (tracker.continuations += 1)
        return prior, prior === nothing ? :unidentified : :tracked, rejected_H
    end
    verdict.peer !== nothing && return verdict.peer, :recognized, rejected_H
    if verdict.status == "ambiguous" && prior === nothing
        prior = likely_peer(verdict.candidates, support)
    end
    prior, Symbol(verdict.status), rejected_H
end

"""Step one fresh frame. Returned scratch vector is valid until the next call.
Pass an empty frame after losing sight, or continuous=false at reacquisition.
memory uses observer-local keys. support, if provided, holds observer-local
encounter counts for the currently observed context, per silhouette."""
function track_peers!(tracker::PeerTracker, memory, glances::Vector{PeerGlance}, now_us;
                      motion, identify=false, support=nothing, complete=true, continuous=true, full_scan=false,
                      inspect=nothing)
    now_us >= 0 && now_us > tracker.last_us || error("peer tracking requires a fresh observation")
    motion.range_speed > 0 && motion.bearing_margin > 0 || error("invalid peer motion envelope")
    elapsed = (now_us - tracker.last_us) / 1e6
    tracker.last_us = now_us
    tracker.previous, tracker.current = tracker.current, tracker.previous
    empty!(tracker.current)
    complete || return tracker.current
    continuous || empty!(tracker.previous)
    peer_motion_links!(tracker, glances, elapsed, motion)
    for (j, seen) in pairs(glances)
        i = tracker.backward[j].index
        linked = i != 0 && tracker.forward[i].index == j
        previous = linked ? tracker.previous[i] : nothing
        prior = linked ? previous.guess : nothing
        evidence = support === nothing ? nothing : support[j]
        # Associate motion once. Refinement of this silhouette is part of the
        # same observation, never another step of motion or another H update.
        seen, check_identity = inspect === nothing ? (seen,identify) : inspect(j,seen,linked ? i : 0)
        guess, status, rejected_H = peer_read!(tracker, memory, seen, prior, check_identity, evidence, full_scan)
        speed = linked && rejected_H == 0 ? wrap_angle(seen.heading - previous.glance.heading) / elapsed : 0.
        push!(tracker.current, PeerTrack(seen, speed, guess, status, rejected_H))
    end
    # Two observations cannot both identify the same memory. Do not break a
    # conflict by source order, even if one of them is only a continuation.
    for j in eachindex(tracker.current)
        row = tracker.current[j]
        row.guess === nothing && continue
        duplicate = false
        for k in j+1:length(tracker.current)
            other = tracker.current[k]
            other.guess == row.guess || continue
            duplicate = true
            tracker.current[k] = PeerTrack(other.glance, other.angular_speed, nothing, :ambiguous, other.rejected_H)
        end
        duplicate && (tracker.current[j] = PeerTrack(row.glance, row.angular_speed, nothing, :ambiguous, row.rejected_H))
    end
    tracker.current
end
