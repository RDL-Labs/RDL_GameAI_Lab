# Local sampling only, in LW seconds. One second separates the onset, the
# hand movement and the result, as in the earlier ignition demonstration.
const BRANCH_FRAME_S = 1

# One attended cold hearth and a neighbouring visible fire. Proximity to
# light suggests a place to try; the actual heat received is world-only.
function drying_scene(pile, heater, world, actor, yaw, rho, illumination)
    sticks = fire_bundle_appearance(pile,world,actor,yaw,illumination)
    moisture = fire_moisture_cue(pile,sticks,rho)
    lamp = fire_bundle_appearance(heater,world,actor,yaw,illumination)
    (;actor, surface=sticks, moisture, place=lamp == FIRE_GLOW ? DRY_PLACE : nothing)
end

function branch_work_view(pile, heater, world, items, actor, yaw; rho=:coarse, illumination=1.)
    pile.now_s == heater.now_s || throw(ArgumentError("drying scene clock"))
    work = fire_work_view(pile,world,items,actor,yaw;rho,illumination)
    lamp = fire_bundle_appearance(heater,world,actor,yaw,illumination)
    (;work..., surface=work.appearance, place=lamp == FIRE_GLOW ? DRY_PLACE : nothing)
end

function observe_drying!(w, pile, heater, world, actor, working, illumination)
    observer = w.memory["actor"]
    now = pile.now_s*1_000_000
    scene = drying_scene(pile,heater,world,observer,w.yaw,w.rho,illumination)
    sight = social_sight(world,observer,w.yaw,now;illumination,peer_ids=(actor,))
    input = dry_input(scene.moisture)
    if input === nothing || scene.place === nothing ||
       !any(p -> p["ref"] == actor && p["contact"],sight["peers"])
        return craft_observe!(w.memory,nothing,now;action=DRY_WORK)
    end
    packet = D("peer"=>actor,"observer"=>observer,"capture_us"=>now,"source"=>sight["source"],
        "place"=>scene.place,"appearance"=>input,"activity"=>working ? "processing" : "not_processing")
    craft_observe!(w.memory,packet,now;action=DRY_WORK,
        used_items=working ? () : nothing, motion=working ? DRY_MOTION : nothing)
end

# The observation window caps only the local probe. Each individual judges
# the change from the visible bundle, with no access to a drying deadline.
function drying_practice!(pile, heater, world, memory, yaw, limit_s;
                          settings=(;), witnesses=(), rho=:coarse, illumination=1.)
    start_s = pile.now_s
    start_s == heater.now_s && start_s < limit_s || throw(ArgumentError("drying interval"))
    actor = memory["actor"]
    item_can_use_body(world.bodies[actor]) || return nothing
    observe() = drying_scene(pile,heater,world,actor,yaw,rho,illumination)
    scene = observe()
    plan = configured_drying_plan!(settings,memory,scene,start_s*1_000_000)
    plan === nothing && return nothing
    expose!(until_s) = spread_branches!(pile,until_s;heater)
    sample!(working) = foreach(w -> observe_drying!(w,pile,heater,world,actor,working,illumination),witnesses)
    drying_trial!(memory,plan,start_s,limit_s,observe,expose!,sample!)
end

# Both the original and transferred motions use this observation loop. The
# adapter advances one material and its heat source; its status stays private.
function drying_trial!(memory,plan,start_s,limit_s,observe,expose!,sample!)
    plan.motion == DRY_MOTION || return nothing
    actor = memory["actor"]
    plan.actor == actor || throw(ArgumentError("drying trial owner"))
    state = processing_observation_state!(memory,DRY_WORK)
    start_s < limit_s && start_s >= get(state,"last_drying_s",-1) &&
        start_s*1_000_000 >= something(state["last_us"],-1) ||
        throw(ArgumentError("stale drying interval"))
    action = drying_action(plan.surface)
    key = processing_relation_key(plan.input,plan.place,plan.output,action)
    get(plan,:key,key) == key || throw(ArgumentError("drying target"))
    trial = action_trial("dry:$actor:$start_s",key,plan.output,plan.seconds)
    trial["source"] = String(plan.source)
    trial["motion"] = plan.motion
    trial["surface"] = plan.surface
    trial["basis"] = get(plan,:basis,nothing)
    trial["expected"] = plan.expected
    sample!(false)
    # Show the onset after one LW second, then keep continuity at the existing
    # maximum observation gap. Appearance is checked before another interval.
    gap_s = max(BRANCH_FRAME_S,PROCESSING_OBSERVATION_RULES.max_gap_us ÷ 1_000_000)
    next_s = min(limit_s,start_s+BRANCH_FRAME_S)
    current_s = start_s
    while current_s < limit_s
        elapsed = next_s-current_s
        expose!(next_s)
        current_s = next_s
        action_trial_step!(trial,elapsed,0.;now=next_s*1_000_000)
        after = observe()
        result = after.surface == plan.surface ? dry_input(after.moisture) : nothing
        stop = result === nothing || result == plan.output || after.place === nothing || next_s == limit_s
        sample!(!stop)
        if stop
            status = result == plan.output ? "achieved" : "interrupted"
            action_trial_close!(trial,status,result)
            if status == "achieved"
                # Only a witnessed result creates a relation for this surface.
                _, relation = processing_relation!(state,plan.input,plan.place,plan.output,action)
                processing_self_success!(relation,trial["elapsed"])
                forecast_difference!(relation["outcome_balance"],plan.expected,1.)
                craft_witness!(relation,(;items=(),motion=plan.motion,motion_source=trial["id"],
                    self_trial=true,peer=nothing,before=start_s*1_000_000,work=trial["id"],after=next_s*1_000_000))
            end
            state["last_drying_s"] = next_s
            processing_observation_record!(state,
                D("event"=>"drying_trial","us"=>next_s*1_000_000,"trial"=>trial))
            return trial
        end
        next_s = min(limit_s, next_s < start_s+gap_s ? start_s+gap_s : next_s+gap_s)
    end
end

# Local opportunity to choose a step. Reobserve and compare again after the
# child operation. No automatic retry or transfer of embers on drying.
function branch_work_step!(spec, items, world, pile, heater, memory, yaw, loop, limit_s;
                           rho=:coarse, illumination=1.)
    scene = branch_work_view(pile,heater,world,items,memory["actor"],yaw;rho,illumination)
    offers = branch_work_candidates(memory,scene)
    selected = method_choice(loop,offers)
    work_s = pile.now_s + BRANCH_FRAME_S
    end_s = work_s + BRANCH_FRAME_S
    trial = if selected["action"] == "ignite" && end_s <= limit_s
        result = fire_practice!(spec,items,world,pile,memory,yaw,work_s,end_s;
                                selected_ref=selected["ref"],rho,illumination)
        advance_fire!(heater,pile.now_s)
        result
    elseif selected["action"] == "spread"
        drying_practice!(pile,heater,world,memory,yaw,limit_s;rho,illumination)
    end
    (;offers, selected, trial)
end
