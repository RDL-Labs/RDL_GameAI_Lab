# Observed transformation learning; ordinary LW's opt-in first-day teaching uses
# this same local prototype. It does not replace all existing recipe priors.
# The learner receives sensory packets, never Foods/World or the recipe table.
# Action labels and discrete appearance matching are provisional perceptual
# capabilities. Seeing a transformation is a hypothesis, not motor mastery,
# taste knowledge or proof of causation. Personal attempts remain separate.
const PROCESSING_OBSERVATION_RULES=(max_gap_us=16_000_000,history_limit=64,
    uncertainty_mass=1.,cost_seconds=1800.)
# Keep simultaneous demonstrations, trials and histories in separate channels.
# Preserve the original food keys, including for existing checkpoints.
processing_observation_key(action)=action=="process_food" ? "processing_mb" : "craft_mb:$action"
processing_observation_state!(map,action="process_food")=get!(() -> D("relations"=>D(),"trace"=>nothing,
    "last_us"=>nothing,"records"=>Any[]),map,processing_observation_key(action))
function processing_observation_record!(state,row)
    push!(state["records"],row)
    length(state["records"])>PROCESSING_OBSERVATION_RULES.history_limit && popfirst!(state["records"])
end
processing_relation_key(input,place,output,action="process_food")=bytes2hex(sha256(join((input,action,place,output),'\0')))
function processing_relation!(state,input,place,output,action="process_food")
    key=processing_relation_key(input,place,output,action)
    relation=get!(() -> D("input"=>input,"action"=>action,"place"=>place,"output"=>output,
        "demonstrations"=>0,"teachers"=>D(),"observed_seconds_sum"=>0.,
        "self_successes"=>0,"self_failures"=>0,"self_seconds_sum"=>0.,"self_duration_samples"=>0,
        "outcome_balance"=>forecast_difference_state()),state["relations"],key)
    key,relation
end
function processing_observe!(map,packet,now;action="process_food")
    if packet!==nothing
        packet["capture_us"]==now || error("processing observation time binding")
        packet["observer"]==map["actor"] || error("processing observation owner binding")
        packet["source"]=="ob:$now:$(map["actor"])" || error("processing observation source binding")
        packet["activity"] in ("processing","not_processing") || error("processing observation activity")
    end
    state=processing_observation_state!(map,action)
    old_us=state["last_us"]
    old_us!==nothing && now<old_us && error("processing observation time rewind")
    old_us==now && return nothing # A repeated frame is not another experience.
    state["last_us"]=now
    if packet===nothing
        state["trace"]=nothing # Lost sight is unknown, not completion.
        return nothing
    end
    activity=packet["activity"]
    trace=state["trace"]
    continuous=trace!==nothing && trace["peer"]==packet["peer"] && trace["place"]==packet["place"] &&
        now-trace["last_us"]<=PROCESSING_OBSERVATION_RULES.max_gap_us
    if !continuous
        trace=nothing;state["trace"]=nothing
    end
    if activity=="processing"
        if trace!==nothing && trace["input"]==packet["appearance"]
            trace["working"]=true;trace["last_us"]=now
            trace["work_source"]=packet["source"];trace["work_us"]=now
        else
            state["trace"]=nothing # No observed onset, or material switched.
        end
        return nothing
    end
    learned_key=nothing
    if trace!==nothing && trace["working"] && trace["input"]!=packet["appearance"]
        seconds=(now-trace["before_us"])/1e6
        learned_key,relation=processing_relation!(state,trace["input"],trace["place"],packet["appearance"],action)
        relation["demonstrations"]+=1;relation["observed_seconds_sum"]+=seconds
        teachers=relation["teachers"];teachers[trace["peer"]]=get(teachers,trace["peer"],0)+1
        processing_observation_record!(state,D("event"=>"observed_transformation","us"=>now,
            "relation"=>learned_key,"peer"=>trace["peer"],"seconds"=>seconds,
            "input"=>trace["input"],"output"=>packet["appearance"],"source"=>packet["source"],
            "before_source"=>trace["before_source"],"work_source"=>trace["work_source"],"work_us"=>trace["work_us"]))
    end
    # An idle visible frame can begin the next episode, but does not itself
    # produce a recipe or add another sample to the completed episode.
    state["trace"]=D("peer"=>packet["peer"],"input"=>packet["appearance"],"place"=>packet["place"],
        "before_us"=>now,"before_source"=>packet["source"],"last_us"=>now,"working"=>false)
    learned_key
end
# Known product and first observed change use the same personal duration sample.
function processing_self_success!(relation, elapsed; duration_observed=true)
    duration_samples = get(relation, "self_duration_samples", relation["self_successes"])
    relation["self_successes"] += 1
    relation["self_duration_samples"] = duration_samples + Int(duration_observed)
    duration_observed && (relation["self_seconds_sum"] += elapsed)
    nothing
end
function processing_relation_forecast(relation)
    successes=relation["demonstrations"]+relation["self_successes"]
    probability=successes/(successes+relation["self_failures"]+PROCESSING_OBSERVATION_RULES.uncertainty_mass)
    # Personal execution time replaces the demonstration timing when available.
    duration_samples=get(relation,"self_duration_samples",relation["self_successes"])
    seconds=duration_samples>0 ? relation["self_seconds_sum"]/duration_samples :
        relation["observed_seconds_sum"]/max(1,relation["demonstrations"])
    (;probability,seconds=max(1.,seconds),H=relation["outcome_balance"]["H"])
end
