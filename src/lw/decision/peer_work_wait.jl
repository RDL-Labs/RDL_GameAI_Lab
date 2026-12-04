# Sensory/decision approximation. Only social_sight's current visible cues enter.
# Initial generic processing-duration belief, seconds; no target progress read.
const PEER_WORK_RULE=(prior_seconds=120.,review_us=16_000_000,history_limit=64)
# Midpoint remaining fraction of coarse thirds, not exact target progress.
const PEER_WORK_STAGE_REMAINING=Dict("early"=>5/6,"middle"=>1/2,"late"=>1/6)
peer_work_state!(state)=get!(() -> D("peers"=>D(),"records"=>Any[],"trial"=>nothing),state,"peer_work")
function peer_work_observe!(state,sight,now)
    sight===nothing && return
    memory=peer_work_state!(state)
    for peer in sight["peers"]
        cue=get(peer,"activity",nothing);cue===nothing && continue
        record=get!(()->D("duration"=>PEER_WORK_RULE.prior_seconds,"samples"=>0),memory["peers"],peer["ref"])
        old=get(record,"cue",nothing)
        now-get(record,"us",now)>PEER_WORK_RULE.review_us && (record["complete_onset"]=false)
        if cue=="processing" && old!="processing"
            record["start_us"]=now
            record["complete_onset"]=old=="not_processing" && now-get(record,"us",now)<=PEER_WORK_RULE.review_us
        elseif cue=="not_processing" && old=="processing" && get(record,"complete_onset",false)
            seconds=(now-record["start_us"])/1e6
            record["samples"]+=1
            record["duration"]+=(seconds-record["duration"])/record["samples"]
        end
        stage=get(peer,"work_stage",nothing)
        if cue=="not_processing"
            record["stage"]=nothing
        elseif stage!==nothing && stage!=get(record,"stage",nothing)
            record["stage"]=stage;record["stage_us"]=now
        end
        record["cue"]=cue;record["us"]=now
    end
end
function peer_work_wait_plan!(state,meeting,body,now)
    memory=peer_work_state!(state);peer=meeting["peer"]
    seen=get(memory["peers"],peer,nothing)
    # Out of view is uncertain memory, never proof that work finished.
    seen===nothing && return nothing
    if seen["cue"]!="processing" && get(meeting,"agreement_id",nothing)===nothing
        memory["trial"]=nothing;return nothing
    end
    agreement_id=get(meeting,"agreement_id",nothing)
    trial=memory["trial"]
    if trial===nothing || get(trial,"agreement_id",nothing)!=agreement_id || trial["peer"]!=peer || get(trial,"meeting_expires",nothing)!=get(meeting,"expires_us",nothing)
        pending=get(get(state,"trade_opportunity",D()),"pending",nothing)
        benefit=get(meeting,"wait_benefit",pending===nothing ? 1. : max(0.,pending["benefit"]))
        trial=D("agreement_id"=>agreement_id,"peer"=>peer,"meeting_expires"=>get(meeting,"expires_us",nothing),"start_us"=>now,"expected_seconds"=>max(1.,seen["duration"]),"benefit"=>benefit,"next_us"=>now,"H"=>0.)
        memory["trial"]=trial
    end
    stage=get(seen,"stage",nothing)
    if stage!==nothing && stage!=get(trial,"stage",nothing)
        # Preserve already incurred discrepancy; a new visual cue updates the
        # remaining forecast once. Re-seeing the same stage never slides it.
        prior_seconds=get(trial,"phase_seconds",trial["expected_seconds"])
        prior_start=get(trial,"phase_start_us",trial["start_us"])
        trial["H"]=max(trial["H"],(now-prior_start)/1e6/prior_seconds-1)
        trial["stage"]=stage;trial["phase_start_us"]=get(seen,"stage_us",now)
        trial["phase_seconds"]=max(1.,seen["duration"]*get(PEER_WORK_STAGE_REMAINING,stage,1.))
        trial["next_us"]=now
    end
    now<trial["next_us"] && return D("action"=>"scan","direction"=>0,"method"=>"observe_peer_work","target"=>peer)
    elapsed=(now-trial["start_us"])/1e6
    phase_seconds=get(trial,"phase_seconds",trial["expected_seconds"])
    phase_elapsed=(now-get(trial,"phase_start_us",trial["start_us"]))/1e6
    trial["H"]=max(trial["H"],0.,get(trial,"reported_H_base",0.)+max(0.,phase_elapsed/phase_seconds-1))
    # A reported completion is a subjective readiness expectation, not delivery
    # success. The original deadline and its unresolved H keep running.
    report_is_latest=get(trial,"report_us",-1)>=seen["us"]
    remaining=get(trial,"reported_complete",false) && report_is_latest ? 0. : max(0.,phase_seconds-phase_elapsed)
    evidence_us=max(seen["us"],get(trial,"report_us",seen["us"]))
    confidence=1/(1+max(0.,(now-evidence_us)/1e6)/trial["expected_seconds"])
    wait_score=trial["benefit"]*confidence/(1+remaining/PEER_WORK_RULE.prior_seconds)-body_demand(body)-trial["H"]
    # An agreed action continues within its own forecast, without another draw.
    # Positive discrepancy reopens ordinary H-penalized selection. No success
    # or reward is inferred from merely waiting. Opt-in agreement identifier.
    within_agreement=agreement_id!==nothing && iszero(trial["H"])
    choice=if within_agreement
        D("method"=>"wait")
    else
        loop=get!(() -> BasicLoop(state["actor"]*":peer-work";probabilistic=true,seed=state["loop"].seed),memory,"loop")
        source="peer-work:$(state["actor"]):$now"
        choices=[D("method"=>"wait","priority"=>wait_score,"question"=>"communication_opportunity"),D("method"=>"leave","priority"=>0.,"question"=>"communication_opportunity")]
        if get(meeting,"allow_work_question",false) && trial["H"]>0
            push!(choices,D("method"=>"ask","priority"=>trial["benefit"]/(1+get(trial,"questions",0))-trial["H"],"question"=>"communication_opportunity"))
        end
        choice=choose_method!(loop,choices,source)
        resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        choice
    end
    push!(memory["records"],D("us"=>now,"peer"=>peer,"cue"=>seen["cue"],"stage"=>stage,"remaining_seconds"=>remaining,"phase_seconds"=>phase_seconds,"evidence"=>seen["us"]==now ? "observation" : get(trial,"report_us",nothing)==now ? "report" : "memory","confidence"=>confidence,"expected_seconds"=>trial["expected_seconds"],"elapsed"=>elapsed,"H"=>trial["H"],"wait_score"=>wait_score,"choice"=>choice["method"],"selection"=>within_agreement ? "agreed_within_forecast" : "reconsider"))
    length(memory["records"])>PEER_WORK_RULE.history_limit && popfirst!(memory["records"])
    trial["next_us"]=now+PEER_WORK_RULE.review_us
    if choice["method"]=="ask"
        trial["questions"]=get(trial,"questions",0)+1
        return D("action"=>"ask_work","method"=>"ask_peer_work","target"=>peer)
    end
    if choice["method"]=="wait"
        return D("action"=>"scan","direction"=>0,"method"=>"observe_peer_work","target"=>peer)
    end
    memory["trial"]=nothing
    D("action"=>"continue","method"=>"leave_peer_work")
end

# An already interpreted owner meaning, never a sender's private category.
# Repeated words/synonyms for the same stage cannot extend the waiting deadline.
function peer_work_interpreted_report!(state,peer,outcome,now)
    outcome in ("processing","processed") || return false
    memory=peer_work_state!(state);trial=memory["trial"]
    trial!==nothing && trial["peer"]==peer || return false
    seen=get(memory["peers"],peer,nothing);seen===nothing && return false
    get(trial,"reported_outcome",nothing)==outcome && return false
    phase_seconds=get(trial,"phase_seconds",trial["expected_seconds"])
    phase_start=get(trial,"phase_start_us",trial["start_us"])
    trial["H"]=max(trial["H"],get(trial,"reported_H_base",0.)+
        max(0.,(now-phase_start)/1e6/phase_seconds-1))
    # Keep heard and seen evidence separate. In particular, a misunderstood
    # 'complete' must not fabricate a visual onset for duration learning.
    trial["report_us"]=now;trial["reported_outcome"]=String(outcome)
    trial["reported_complete"]=outcome=="processed"
    trial["next_us"]=now
    true
end
