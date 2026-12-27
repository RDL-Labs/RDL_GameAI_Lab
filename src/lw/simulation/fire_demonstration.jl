# Local projection of one attended hearth. Neither the fuel counters nor a
# simulator success flag are copied into the observation.
function visible_work_point(world,actor,yaw,illumination,q;target=nothing)
    p = world.positions[actor]
    dx, dz = q .- p
    sn, cs = sincosd(yaw)
    0 < hypot(dx,dz) <= local_visual_range(nothing,q,illumination,PEER_WORK_STAGE_SIGHT.near) ||
        return false
    dx*sn + dz*cs >= 0 && !any(o -> o !== target && segment_hit(p,q,o,0.),world.obstacles)
end

function fire_bundle_appearance(fire, world, actor, yaw, illumination)
    visible_work_point(world,actor,yaw,illumination,fire.position) || return nothing
    lamp = fire_visual(fire)
    if lamp !== nothing
        return isempty(light_fan([lamp],world.positions[actor],yaw)) ? nothing : FIRE_GLOW
    end
    (fire.dry_wood > 0 || !isempty(fire.drying)) ? FIRE_STICKS : nothing
end

function fire_moisture_cue(fire, appearance, rho)
    appearance == FIRE_STICKS && rho != :coarse || return nothing
    Moisture.appearance(fire_water(fire).fraction, rho)
end

function fire_work_view(fire, world, items, actor, yaw; illumination=1., rho=:coarse)
    appearance = fire_bundle_appearance(fire,world,actor,yaw,illumination)
    held = [(ref=row["ref"], feature=craft_item_appearance(row))
            for row in item_inventory(items,actor)["held"]]
    (;actor, appearance, held, moisture=fire_moisture_cue(fire,appearance,rho))
end

function observe_fire_work!(memory, fire, world, items, home, actor, yaw, now;
                            display=nothing, illumination=1., rho=:coarse)
    observer = memory["actor"]
    sight = social_sight(world,observer,yaw,now; illumination,peer_ids=(actor,))
    appearance = fire_bundle_appearance(fire,world,observer,yaw,illumination)
    missed() = craft_observe!(memory,nothing,now; action=FIRE_WORK)
    appearance === nothing && return missed()
    any(p -> p["ref"] == actor && p["contact"], sight["peers"]) || return missed()
    hypot((world.positions[actor] .- fire.position)...) <= HEARTH_RULES.handoff_radius ||
        return missed()

    used_items = motion = nothing
    if display !== nothing
        visible = item_visible(items,world,home,observer,yaw,now; illumination)["visible"]
        index = findfirst(r -> r["ref"] == display.ref && r["holder"] == actor, visible)
        index === nothing && return missed()
        used_items = (visible[index],)
        motion = display.motion
    end
    packet = D("observer"=>observer, "peer"=>actor, "capture_us"=>now, "source"=>sight["source"],
               "place"=>FIRE_PLACE, "appearance"=>appearance,
               "activity"=>display === nothing ? "not_processing" : "processing")
    state = processing_observation_state!(memory,FIRE_WORK)
    state["last_us"] == now && return nothing
    previous = state["trace"]
    learned = craft_observe!(memory,packet,now; used_items,motion,action=FIRE_WORK)
    if display !== nothing && state["trace"] !== nothing && state["trace"]["working"]
        state["trace"]["cue"] = fire_moisture_cue(fire,appearance,rho)
    elseif learned !== nothing
        cue = get(previous,"cue",nothing)
        if cue !== nothing
            context = fire_condition!(state["relations"][learned],cue)
            context["demonstrations"] += 1
            context["observed_seconds_sum"] += (now-previous["before_us"])/1e6
        end
    end
    learned
end

# One local opportunity, three sampled frames at caller-provided times. The
# witnesses supply their own headings at onset, during work and at the end.
# A learner and a teacher go through the exact same inventory and world checks.
function fire_practice!(spec, items, world, fire, memory, yaw, work_s, end_s;
                        settings=(;), witnesses=(), selected_ref=nothing, illumination=1., rho=:coarse)
    actor = memory["actor"]
    item_can_use_body(world.bodies[actor]) || return nothing
    fire.now_s < work_s < end_s || throw(ArgumentError("fire observation order"))
    fire.now_s >= cld(items["clock_us"],1_000_000) || throw(ArgumentError("fire predates items"))
    work_view = fire_work_view(fire,world,items,actor,yaw; illumination,rho)
    plans = configured_fire_plans!(settings,memory,work_view,fire.now_s*1_000_000)
    selected_ref === nothing || filter!(p -> p.ref == selected_ref, plans)
    length(plans) == 1 || return nothing # This probe needs an unambiguous or explicitly chosen tool.
    plan = only(plans)
    function sample!(frame, display=nothing)
        for w in witnesses
            observe_fire_work!(w.memory,fire,world,items,spec.home,actor,w.yaws[frame],
                               fire.now_s*1_000_000; display,illumination,rho=get(w,:rho,:coarse))
        end
    end
    sample!(1)
    advance_fire!(fire,work_s)
    trial = fire_trial!(memory,plan,work_s*1_000_000)
    sample!(2, (;ref=plan.ref, motion=plan.motion))
    # No implicit substitution of the real starter for a similar-looking tool.
    if plan.motion == FIRE_START_MOTION && plan.ref == item_field(spec,:fire_starter_item_id,nothing)
        ignite!(fire,spec,items,world,actor)
    end
    advance_fire!(fire,end_s)
    sample!(3)
    after = fire_bundle_appearance(fire,world,actor,yaw,illumination)
    finish_fire_trial!(memory,trial,after,end_s*1_000_000)
end
