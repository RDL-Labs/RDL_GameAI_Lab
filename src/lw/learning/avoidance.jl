# Local clearance MB. One actor owns one ledger per movement variant.
# A touch says something about this manoeuvre, never who caused it.
include("action_trial.jl")
avoidance_memory()=(balances=Dict{Tuple,D}(),pending=Ref{Any}(nothing),events=NamedTuple[])
avoidance_key(action,option)=(action,option...)
function avoidance_H(memory,key)
    balance=get(memory.balances,key,nothing)
    balance===nothing ? 0. : balance["H"]
end

function begin_avoidance!(memory,t,action,option,tracks,step,rules)
    @assert memory.pending[]===nothing && !isempty(tracks)
    key=avoidance_key(action,option)
    trial=action_trial(t,key,"clearance",1.)
    estimates=map(tracks) do track
        forecast=relative_approach(track.position,track.velocity,step,rules.diameter,rules.step,rules.lookahead)
        (;track.id,forecast.closest,forecast.finish)
    end
    memory.pending[]=(;trial,estimates,diameter=rules.diameter)
end

# Only clearances outside the observed distance band supply a signed
# difference. Never use a visual 'contact' band as physical touch evidence.
function close_avoidance!(memory,source,evidence;expected=nothing,observed=nothing,band=nothing)
    pending=memory.pending[]
    (pending===nothing || pending.trial["id"]!=source) && return false
    trial=pending.trial
    key=trial["key"]
    before=avoidance_H(memory,key)
    known=expected!==nothing && observed!==nothing
    # The goal here is the clearance forecast for one step. Reaching
    # the route goal, or having passed the other body, is separate.
    status=!known ? "interrupted" : (evidence==:touch || observed<expected ? "failed" : "achieved")
    action_trial_close!(trial,status,evidence) || return false
    if known
        # Bounded room in body diameters. A better result releases only
        # this method's residual, without banking credit for future misses.
        room(d)=1-pending.diameter/max(d,pending.diameter)
        predicted=room(expected)
        balance=get!(() -> forecast_difference_state(),memory.balances,key)
        forecast_difference!(balance,predicted,min(room(observed),predicted+before))
    end
    after=avoidance_H(memory,key)
    push!(memory.events,(;source,key,status,evidence,expected,observed,band,before,after))
    memory.pending[]=nothing
    true
end

function avoidance_receipt!(memory,t,action,status,touched)
    pending=memory.pending[]
    (pending===nothing || pending.trial["id"]!=t) && return false
    trial=pending.trial
    if first(trial["key"])!=action || status!="performed"
        return close_avoidance!(memory,t,:unexecuted)
    end
    action_trial_step!(trial,1.,0.;now=t) || return false
    # An anonymous touch during the step tests the closest predicted
    # approach. Do not also charge its endpoint or infer a peer identity.
    touched || return false
    close_avoidance!(memory,t,:touch;expected=minimum(x->x.closest,pending.estimates),
        observed=pending.diameter)
end

function avoidance_sight!(memory,t,sight)
    pending=memory.pending[]
    pending===nothing && return false
    source=pending.trial["id"]
    t<=source && return false
    if sight===nothing || t!=source+1 || pending.trial["last_us"]!=source
        return close_avoidance!(memory,source,:missing)
    end
    # Compare like with like: the nearest endpoint among the same tracks.
    # If a track disappeared it cannot establish a safe passage.
    expected=lo=hi=Inf
    missing_track=false
    for estimate in pending.estimates
        i=findfirst(p->p["ref"]==estimate.id,sight["peers"])
        if i===nothing
            missing_track=true
            continue
        end
        peer=sight["peers"][i]
        expected=min(expected,estimate.finish)
        lo=min(lo,peer["range_lower"])
        hi=min(hi,peer["range_upper"])
    end
    isfinite(expected) || return close_avoidance!(memory,source,:missing)
    observed=clamp(expected,lo,hi)
    missing_track && observed>=expected && return close_avoidance!(memory,source,:missing)
    close_avoidance!(memory,source,:sight;expected,observed,band=(lo,hi))
end
