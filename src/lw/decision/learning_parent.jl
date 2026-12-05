# Owner-local retained goal: learn a relation by personally using it and observing
# the response. The caller supplies the adopted task, forecast and initial value;
# this module does not enrol actors, choose a lesson or grant vocabulary.
# Active work uses the shared trial/commitment contract. Pauses consume no trial
# time, and seeing/approaching a teacher is not evidence of parent achievement.
function learning_parent_record!(state,event,now;details=nothing)
    item_push!(state["records"],D("event"=>event,"us"=>now,"details"=>deepcopy(details)),
        PROCESSING_OBSERVATION_RULES.history_limit)
end

function learning_parent_active(map)
    state=get(map,"social_learning_parent",nothing)
    state===nothing && return nothing
    active=get(state,"active",nothing)
    active!==nothing && active["status"]=="active" ? active : nothing
end

function learning_parent_time(active,now)
    now isa Integer && !(now isa Bool) && now>=active["last_us"] || error("learning parent time")
    nothing
end

function learning_parent_begin!(map,key,now;forecast_seconds,strength)
    key isa AbstractString && !isempty(key) || error("learning parent target required")
    now isa Integer && !(now isa Bool) && now>=0 || error("learning parent time")
    all(value->value isa Real && !(value isa Bool) && isfinite(value),
        (forecast_seconds,strength)) && forecast_seconds>0 && strength>=0 || error("learning parent forecast/value")
    active=learning_parent_active(map)
    if active!==nothing
        active["key"]==key || error("close previous learning parent before changing its target")
        active["trial"]["forecast"]==max(1.,Float64(forecast_seconds)) && active["strength"]==strength ||
            error("learning parent forecast is frozen")
        learning_parent_time(active,now)
        return active
    end
    trial=action_trial("learn:$key:$now",String(key),"personally_used_and_understood",forecast_seconds)
    active=D("key"=>String(key),"goal"=>"learn","started_us"=>Int(now),"last_us"=>Int(now),
        "trial"=>trial,"execution"=>execution_commitment(String(key),now,forecast_seconds),
        "status"=>"active","mode"=>"active","stage"=>"attend","strength"=>Float64(strength),
        "confirmed"=>false,"confirmation"=>nothing,"pause_reason"=>nothing)
    state=get!(() -> D("active"=>nothing,"records"=>Any[]),map,"social_learning_parent")
    state["active"]=active
    learning_parent_record!(state,"begun",now;details=D("key"=>String(key),
        "forecast"=>trial["forecast"],"strength"=>Float64(strength)))
    active
end

function learning_parent_step!(map,key,now;elapsed=1.,energy=0.,stage="listen")
    active=learning_parent_active(map);active===nothing && return false
    active["key"]==key || error("learning parent execution target mismatch")
    learning_parent_time(active,now)
    all(value->value isa Real && !(value isa Bool) && isfinite(value) && value>=0,
        (elapsed,energy)) || error("learning parent work cost")
    stage isa AbstractString && !isempty(stage) || error("learning parent stage")
    # After actual self-use confirmation, further work can support the next
    # learner. Account that work, but do not reopen this achieved learning gap.
    # The shared step still owns timestamp deduplication and cost accounting.
    action_trial_step!(active["trial"],elapsed,energy;now,
        sensitivity=active["confirmed"] ? 0. : 1.) || return false
    if active["mode"]=="paused"
        learning_parent_record!(map["social_learning_parent"],"resumed",now;
            details=D("key"=>key,"after"=>active["pause_reason"]))
    end
    active["last_us"]=Int(now);active["mode"]="active";active["stage"]=String(stage)
    active["pause_reason"]=nothing
    true
end

function learning_parent_pause!(map,now,reason)
    active=learning_parent_active(map);active===nothing && return false
    learning_parent_time(active,now)
    reason isa AbstractString && !isempty(reason) || error("learning parent pause reason")
    active["last_us"]=Int(now)
    active["mode"]=="paused" && active["pause_reason"]==reason && return false
    active["mode"]="paused";active["pause_reason"]=String(reason)
    learning_parent_record!(map["social_learning_parent"],"paused",now;
        details=D("key"=>active["key"],"reason"=>String(reason)))
    true
end

function learning_parent_confirm!(map,key,now,evidence)
    active=learning_parent_active(map);active===nothing && return false
    active["key"]==key || error("learning parent confirmation target mismatch")
    learning_parent_time(active,now)
    active["confirmed"] && return false
    # These flags must come from a new self-use/peer interpretation receipt. No
    # access to the peer's private vocabulary or intent is made here.
    evidence isa AbstractDict || return false
    source=get(evidence,"source",nothing)
    source isa AbstractString && !isempty(source) && get(evidence,"self_use",false)===true &&
        get(evidence,"understood",false)===true || return false
    released_H=active["trial"]["H"]
    active["confirmed"]=true;active["confirmation"]=deepcopy(evidence);active["last_us"]=Int(now)
    # Only this parent's own unmet learning gap is resolved. Release is an audit
    # quantity, not a new reward or a change to another parent/child relation.
    active["trial"]["H"]=0.
    learning_parent_record!(map["social_learning_parent"],"confirmed",now;
        details=D("key"=>key,"evidence"=>evidence,"released_H"=>released_H))
    true
end

function learning_parent_review!(map,now;interrupt=false)
    active=learning_parent_active(map)
    active===nothing && return (H=0.,score=0.,needs_review=false,reason="inactive",confirmed=false,elapsed=0.,forecast=0.)
    learning_parent_time(active,now)
    interrupt isa Bool || error("learning parent interruption flag")
    trial=active["trial"]
    # Commitment's clock represents work on this goal, not wall time during a
    # meal/sleep/safety interruption. Its selected forecast remains unchanged.
    work_now=active["started_us"]+floor(Int,trial["elapsed"]*1_000_000)
    reason=execution_review_reason(active["execution"],work_now;pressure=trial["H"],
        completed=active["confirmed"],interrupted=interrupt)
    # Reaching the estimated duration exactly is still within estimate.
    reason=="forecast_elapsed" && trial["H"]==0 && (reason=nothing)
    (;H=trial["H"],score=active["strength"]-trial["H"],needs_review=reason!==nothing,
        reason,confirmed=active["confirmed"],elapsed=trial["elapsed"],forecast=trial["forecast"])
end

function learning_parent_close!(map,now,reason)
    active=learning_parent_active(map);active===nothing && return false
    learning_parent_time(active,now)
    reason isa AbstractString && !isempty(reason) || error("learning parent close reason")
    status=active["confirmed"] ? "achieved" : "interrupted"
    evidence=D("reason"=>String(reason),"confirmation"=>active["confirmation"])
    action_trial_close!(active["trial"],status,evidence) || return false
    active["status"]=status;active["last_us"]=Int(now)
    state=map["social_learning_parent"]
    learning_parent_record!(state,"closed",now;details=active)
    state["active"]=nothing
    true
end
