include("../configured_paths/parameters.jl")
include("../decision/relational_gradient.jl")
include("../perception/home_distance.jl")
include("../decision/goal_arrival.jl")
include("../decision/gradient_roll.jl")
include("../decision/fatigue_forecast.jl")
include("../../body/load.jl")
const ActivityWear=RDLBody.ActivityWear
const ActivityCapacity=RDLBody.ActivityCapacity
include("../configured_paths/return_rest_local.jl")
include("../configured_paths/sleep_repair_local.jl")
include("../configured_paths/body_appraisal_local.jl")
include("../configured_paths/activity_capacity_lw.jl")
include("checkpoint.jl")
include("clock.jl")
include("../observation/home_activity.jl")
include("../observation/predictability_activity.jl")
include("physiology.jl")
include("../configured_paths/sleep_gate.jl")
include("../configured_paths/collapse_gate.jl")
include("../configured_paths/assisted_feeding.jl")
include("../configured_paths/acorn_quest.jl")
include("../configured_paths/fishing_training.jl")
include("../../ecology/lw_grazing/LWGrazing.jl")
include(joinpath(@__DIR__, "../configured_paths/daily_delivery.jl"))
include(joinpath(@__DIR__, "../configured_paths/post_return_idle.jl"))
include(joinpath(@__DIR__, "../configured_paths/personal_house_idle.jl"))
include(joinpath(@__DIR__, "../configured_paths/house_entry.jl"))
include(joinpath(@__DIR__, "../decision/approach_route.jl"))
include(joinpath(@__DIR__, "../configured_paths/house_route.jl"))
include(joinpath(@__DIR__, "../configured_paths/house_lesson.jl"))
include(joinpath(@__DIR__, "../perception/entry_depth.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_meeting.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_consensus_meeting.jl"))
include(joinpath(@__DIR__, "../decision/short_rest.jl"))
include(joinpath(@__DIR__, "../configured_paths/fire_rest.jl"))
include(joinpath(@__DIR__, "../configured_paths/trade_idle.jl"))
include(joinpath(@__DIR__, "../configured_paths/trade_work_wait.jl"))
include(joinpath(@__DIR__, "../configured_paths/trade_daily_limit.jl"))
include(joinpath(@__DIR__, "../perception/hazard.jl"))
include(joinpath(@__DIR__, "../perception/orientation.jl"))
include(joinpath(@__DIR__, "../world/world_hazards.jl"))
include(joinpath(@__DIR__, "../world/ground.jl"))
include(joinpath(@__DIR__, "../decision/reposition.jl"))
include(joinpath(@__DIR__, "../perception/skyline.jl"))
include(joinpath(@__DIR__, "../world/landscape.jl"))
include(joinpath(@__DIR__, "../world/island_district.jl"))
include(joinpath(@__DIR__, "../world/ground_wear.jl"))
include(joinpath(@__DIR__, "../perception/ground_pattern.jl"))
include(joinpath(@__DIR__, "../perception/local_structures.jl"))
include(joinpath(@__DIR__, "../perception/rho_map.jl"))
include(joinpath(@__DIR__, "../perception/ground_continuity.jl"))
include(joinpath(@__DIR__, "../decision/climbing.jl"))
include(joinpath(@__DIR__, "../world/dropped_cargo.jl"))
include(joinpath(@__DIR__, "../configured_paths/return_purpose.jl"))
include(joinpath(@__DIR__, "../configured_paths/routine_actions.jl"))
include(joinpath(@__DIR__, "../decision/food_approach.jl"))
include(joinpath(@__DIR__, "../configured_paths/food_route.jl"))
include(joinpath(@__DIR__, "../configured_paths/trade_living.jl"))
include(joinpath(@__DIR__, "../configured_paths/peer_identity_memory.jl"))
include(joinpath(@__DIR__, "../perception/peer_identity.jl"))
include(joinpath(@__DIR__, "../configured_paths/identity_call.jl"))
include(joinpath(@__DIR__, "../configured_paths/meeting_call_local.jl"))
include(joinpath(@__DIR__, "../configured_paths/personal_food_supply.jl"))
include(joinpath(@__DIR__, "../configured_paths/tasting_training.jl"))
include(joinpath(@__DIR__, "../configured_paths/one_day_tasting.jl"))
include(joinpath(@__DIR__, "../learning/social_relations.jl"))
include(joinpath(@__DIR__, "../decision/social_response.jl"))
include(joinpath(@__DIR__, "../decision/food_body.jl"))
include(joinpath(@__DIR__, "../decision/embedded_rest.jl"))
include(joinpath(@__DIR__, "../configured_paths/include.jl"))
include(joinpath(@__DIR__, "../learning/experience_bundles.jl"))
include(joinpath(@__DIR__, "../learning/selection_trail.jl"))
include(joinpath(@__DIR__, "../learning/general_sleep.jl"))
include(joinpath(@__DIR__, "../learning/sleep_action_model.jl"))
include(joinpath(@__DIR__, "../learning/sleep_maintenance.jl"))
include(joinpath(@__DIR__, "moving.jl"))
include(joinpath(@__DIR__, "../../body/load.jl"))
include(joinpath(@__DIR__, "../game_rules/proficiency.jl"))
include(joinpath(@__DIR__, "../game_rules/fishing.jl"))
include(joinpath(@__DIR__, "../world/food_quality.jl"))
include(joinpath(@__DIR__, "../world/food_resources.jl"))
include(joinpath(@__DIR__, "../world/fishing.jl"))
include(joinpath(@__DIR__, "../world/river_fishing.jl"))
include(joinpath(@__DIR__, "../world/food_expiry.jl"))
include(joinpath(@__DIR__, "../world/food_facilities.jl"))
include(joinpath(@__DIR__, "../world/personal_houses.jl"))
include(joinpath(@__DIR__, "../world/village_obstacles.jl"))
include(joinpath(@__DIR__, "../world/camp_torches.jl"))
include(joinpath(@__DIR__, "../world/seasonal_food.jl"))
include(joinpath(@__DIR__, "../world/food_exchange.jl"))
include(joinpath(@__DIR__, "../world/portable_items.jl"))
include(joinpath(@__DIR__, "../world/fishing_tool.jl"))
include(joinpath(@__DIR__, "../configured_paths/fishing_tool.jl"))
include(joinpath(@__DIR__, "../world/item_tasting.jl"))
include(joinpath(@__DIR__, "../configured_paths/item_actions.jl"))
include(joinpath(@__DIR__, "../decision/basic_loop.jl"))
include(joinpath(@__DIR__, "../decision/navigation_forecast.jl"))
include(joinpath(@__DIR__, "../learning/food_condition.jl"))
include(joinpath(@__DIR__, "../decision/food_desire.jl"))
include(joinpath(@__DIR__, "../decision/fishing.jl"))
include(joinpath(@__DIR__, "../decision/task_focus.jl"))
include(joinpath(@__DIR__, "../perception/wildlife.jl"))
include(joinpath(@__DIR__, "../decision/acquisition.jl"))
include(joinpath(@__DIR__, "../decision/harvest_intake.jl"))
include(joinpath(@__DIR__, "../decision/prediction_result.jl"))
include(joinpath(@__DIR__, "../decision/incidental_items.jl"))
include(joinpath(@__DIR__, "../decision/trade_necessity.jl"))
include(joinpath(@__DIR__, "../decision/item_social.jl"))
include(joinpath(@__DIR__, "../decision/trade_request.jl"))
include(joinpath(@__DIR__, "../configured_paths/camp_trade_calls.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_repair_local.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_requested_meeting.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_requested_runtime.jl"))
include(joinpath(@__DIR__, "../learning/symbol_diary.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_diary_runtime.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_teacher_api.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_diary_meeting.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_diary_combinations.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_diary_revision.jl"))
include(joinpath(@__DIR__, "../configured_paths/symbol_minutes_records.jl"))
include(joinpath(@__DIR__, "../configured_paths/trade_opportunity.jl"))
include(joinpath(@__DIR__, "../configured_paths/camp_surplus_local.jl"))
include(joinpath(@__DIR__, "../configured_paths/camp_trade_processing.jl"))
include(joinpath(@__DIR__, "../learning/social_aid.jl"))
include(joinpath(@__DIR__, "../configured_paths/legacy_trade_evaluation.jl"))
include(joinpath(@__DIR__, "../decision/food_exchange.jl"))
include(joinpath(@__DIR__, "../decision/food_security.jl"))
include(joinpath(@__DIR__, "../decision/aid_deliberation.jl"))
include(joinpath(@__DIR__, "../configured_paths/aid_deliberation.jl"))
include(joinpath(@__DIR__, "../decision/gradient_trace.jl"))
include(joinpath(@__DIR__, "../perception/social_sight.jl"))
include("../decision/peer_work_wait.jl")
include("../configured_paths/camp_future_products.jl")
include(joinpath(@__DIR__, "../decision/visual_aid.jl"))
include(joinpath(@__DIR__, "../decision/social_approach.jl"))
include(joinpath(@__DIR__, "../decision/approach.jl"))
include(joinpath(@__DIR__, "../decision/local_descent.jl"))
include(joinpath(@__DIR__, "../decision/repetition_pressure.jl"))
include(joinpath(@__DIR__, "../decision/safety_methods.jl"))
include(joinpath(@__DIR__, "../decision/movement_inertia.jl"))
include(joinpath(@__DIR__, "../decision/exploration_horizon.jl"))
include(joinpath(@__DIR__, "../learning/landmark_routes.jl"))
include(joinpath(@__DIR__, "../perception/observed_cues.jl"))
include(joinpath(@__DIR__, "../decision/relation_field.jl"))
include(joinpath(@__DIR__, "../learning/mb_recognition.jl"))
include(joinpath(@__DIR__, "../learning/mb_map.jl"))
include(joinpath(@__DIR__, "../learning/mb_transfer.jl"))
include(joinpath(@__DIR__, "../learning/mb_local_repair.jl"))
include(joinpath(@__DIR__, "../learning/mb_routes.jl"))
include(joinpath(@__DIR__, "../learning/mb_censored.jl"))
include(joinpath(@__DIR__, "../learning/mb_parent.jl"))
include(joinpath(@__DIR__, "../learning/mb_return_outlook.jl"))
include(joinpath(@__DIR__, "../learning/mb_chunks.jl"))
include(joinpath(@__DIR__, "../learning/mb_daily_plan.jl"))
include(joinpath(@__DIR__, "../decision/predictability.jl"))
include(joinpath(@__DIR__, "../learning/mb_search_resistance.jl"))
include(joinpath(@__DIR__, "../learning/mb_goal_cues.jl"))
include(joinpath(@__DIR__, "../learning/mb_exploration_relations.jl"))
include(joinpath(@__DIR__, "../learning/mb_cue_activation.jl"))
include(joinpath(@__DIR__, "../learning/mb_relation_compression.jl"))
include(joinpath(@__DIR__, "../learning/mb_place.jl"))
include(joinpath(@__DIR__, "../learning/mb_sleep.jl"))
include(joinpath(@__DIR__, "../learning/processing_observation.jl"))
include(joinpath(@__DIR__, "../decision/observed_processing.jl"))
include(joinpath(@__DIR__, "../configured_paths/processing_demonstration.jl"))
include(joinpath(@__DIR__, "../configured_paths/processing_teacher_station.jl"))
include(joinpath(@__DIR__, "../configured_paths/processing_teaching.jl"))
include(joinpath(@__DIR__, "../configured_paths/camp_guide.jl"))
include(joinpath(@__DIR__, "../configured_paths/food_spoilage_training.jl"))
include(joinpath(@__DIR__, "../configured_paths/social_vocabulary_runtime.jl"))
include(joinpath(@__DIR__, "../decision/learning_parent.jl"))
include(joinpath(@__DIR__, "../configured_paths/social_teaching_runtime.jl"))
include(joinpath(@__DIR__, "../configured_paths/trade_success_runtime.jl"))
include(joinpath(@__DIR__, "../configured_paths/facial_communication_runtime.jl"))
include(joinpath(@__DIR__, "../decision/lateral_bias.jl"))
include(joinpath(@__DIR__, "../perception/district_windows.jl"))
include(joinpath(@__DIR__, "../learning/harvest_learning.jl"))
include(joinpath(@__DIR__, "../learning/harvest_field.jl"))
include(joinpath(@__DIR__, "../learning/harvest_review.jl"))
include(joinpath(@__DIR__, "../learning/harvest_relearn.jl"))

# B0 lifecycle scaffold. Current observed relative beacon only; no stored home coordinate in policy.
function home_observation(w,a,yaw,home;visual_obstacles=w.obstacles,range=60,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    p=w.positions[a];dx,dz=home[1]-p[1],home[2]-p[2]
    s,c=sincos(deg2rad(yaw[a]));f,r=dx*s+dz*c,dx*c-dz*s
    d=hypot(dx,dz)
    if d<=local_visual_range(lighting,home,illumination,range) && (f>=0 || d<=1.25) && !any(o->segment_hit(p,(Float64(home[1]),Float64(home[2])),o,0.),visual_obstacles)
        return D("forward"=>f,"right"=>r,"distance"=>d)
    end
    nothing
end

function replenish_food!(stock,food;capacity=0)
    added=0
    for (i,f) in enumerate(food)
        get(f,:renewable,true) || continue # Finite placed provisions are not vegetation.
        amount=max(0,(capacity>0 ? capacity : Int(f.stock))-stock[i]);stock[i]+=amount;added+=amount
    end
    added
end

function lw_day(spec,clock;days=1,island_life=nothing,basic_loop=false,landmark_routes=false,harvest_sleep=false,model_field=false,model_review=false,model_relearn=false,renewable_food=false,hazard_mode=false,ground_mode="flat",running=false,climbing=false,low_obstacles=false,dropping=false,social_response=false,general_sleep=false,sleep_actions=false,sleep_retention=false,sleep_maintenance=false,ground_wear=false,ground_perception=false,ground_continuity=false,food_body=false,dynamic_hazard_mode="off",continuous_safety=false,orientation=false,relation_field=false,body_field=false,movement_inertia=false,exploration_horizon=false,experience_bundles=false,bundle_credit=false,selection_trails=false,reposition=false,skyline_mode="off",shared_stores=false,regrowth_days=1,regrowth_capacity=0,goal_switch_threshold=2,lateral_side="off",parent_breadth=false,repetition_pressure=false,adaptive_approach=false,continuous_descent=false,rho_profile="off",rho_opening_candidates_enabled=true,digestion_mode="off",choice_seed=0,general_landmarks=false,body_purpose=false,mb_simulation=false,mb_chunks=false,mb_sleep=false,configured_observation_enabled=false,configured_home_rest_enabled=false,embedded_rest_enabled=false,night_fear_enabled=false,daily_delivery_enabled=false,camp_safe_zone=false,mb_sensitivities=D(),mb_similarity_learning=true,checkpoint_dir=nothing,resume_from=nothing,checkpoint_identity="")
    # Compatibility only: the former night-fear intervention has been removed.
    night_fear_enabled === false || throw(ArgumentError("night_fear_enabled is retired; only false is supported. Use frozen source to reproduce historical night-fear runs."))
    check(goal_switch_threshold isa Integer && !(goal_switch_threshold isa Bool) && 1<=goal_switch_threshold<=30,"goal_switch_threshold")
    check(days isa Int && 1<=days<=180,"lw_days")
    check(get(spec,:collapse_cognition_gate,true) isa Bool,"collapse_cognition_gate_bool")
    check(get(spec,:assisted_feeding,CONFIGURED_ASSISTED_FEEDING.enabled) isa Bool,"assisted_feeding_bool")
    check(!landmark_routes || basic_loop,"landmark_loop_required")
    check(!general_landmarks || landmark_routes,"general_landmarks_requires_routes")
    check(!mb_simulation || (basic_loop && landmark_routes),"mb_simulation_requires_observed_loop")
    check(!mb_sleep || (mb_simulation && general_sleep),"mb_sleep_requires_map_and_sleep")
    # Shared MB search replaces the old local performed/blocked priority model in this mode.
    if mb_sleep;sleep_actions=false;sleep_maintenance=false;end
    check(!mb_chunks || mb_simulation,"mb_chunks_require_map")
    check(!configured_observation_enabled || mb_simulation,"observation_requires_mb_map")
    # Retired flags are accepted for historical input compatibility, not executed.
    # Record requested/effective settings rather than silently reviving old paths.
    retired_action_paths=D("home_rest_reward"=>D("requested"=>configured_home_rest_enabled,"effective"=>false),
        "movement_inertia"=>D("requested"=>movement_inertia,"effective"=>false))
    check(!embedded_rest_enabled || (mb_simulation && basic_loop),"embedded_rest_requires_mb_loop")
    mb_maps=Dict(a=>mb_map_state(a;chunks=mb_chunks,sensitivity=get(mb_sensitivities,a,D())) for a in IDS)
    navigation_mode=get(spec,:mb_navigation_mode,"explicit_join")
    check(navigation_mode in ("explicit_join","goal_cues"),"mb_navigation_mode")
    check(navigation_mode!="goal_cues" || (mb_simulation && mb_chunks && general_landmarks),"goal_cues_requires_observed_mb")
    for a in IDS;mb_maps[a]["navigation_mode"]=navigation_mode;end
    scene_abstraction=get(spec,:mb_scene_abstraction,"standard")
    check(scene_abstraction in MB_SCENE_ABSTRACTIONS,"mb_scene_abstraction")
    for a in IDS;mb_maps[a]["scene_abstraction"]=scene_abstraction;end
    exploration_relations=get(spec,:mb_exploration_relations,false)
    check(!exploration_relations || (mb_simulation && general_landmarks),"exploration_relations_requires_mb")
    for a in IDS;mb_maps[a]["exploration_relations_enabled"]=exploration_relations;end
    for a in IDS;mb_maps[a]["food_search_resistance_enabled"]=get(spec,:mb_food_search_resistance,true);end
    inherited_mb=get(spec,:learned_mb_transfer,nothing)
    if inherited_mb!==nothing
        check(mb_simulation && basic_loop,"transfer_requires_mb_loop")
        inherited_mb=JSON3.read(JSON3.write(inherited_mb),Dict{String,Any})
        check(all(a->a in IDS,keys(inherited_mb["maps"])),"transfer_roster")
        for a in keys(inherited_mb["maps"]);mb_transfer!(mb_maps[a],inherited_mb["maps"][a],inherited_mb["ended_us"]);end
    end
    embedded_rest_enabled && foreach(m->m["embedded_rest"]=embedded_rest_state(),values(mb_maps))
    for m in values(mb_maps);m["recognition"]["metric"]["enabled"]=mb_similarity_learning;end
    rho_profile=="home-distance" && foreach(m->m["home_distance"]=home_distance_state(),values(mb_maps))
    check(rho_profile!="home-distance" || mb_simulation,"home_distance_requires_mb")
    cue_states=Dict(a=>cue_stats() for a in IDS)
    check(!model_field || (harvest_sleep && basic_loop),"harvest_field_requires_learning_loop")
    check(!model_review || harvest_sleep,"harvest_review_requires_learning")
    check(!model_relearn || model_review,"harvest_relearn_requires_review")
    check(lateral_side in ("off","left","right"),"lateral_side")
    repetitions=Dict(a=>repetition_state() for a in IDS)
    breadth_stats=Dict(a=>D("decisions"=>0,"offered"=>0,"admitted"=>0,"restricted"=>0,"levels"=>[0,0,0]) for a in IDS)
    lateral_stats=Dict(a=>D("evaluations"=>0,"applied"=>0,"records"=>Any[]) for a in IDS)
    # Visual-only markers (e.g. flames) are perceived but do not block movement or home sightlines.
    land=get(spec,:landscape,nothing)
    district=is_island_district(land)
    district && validate_district(spec,renewable_food,regrowth_days,regrowth_capacity)
    facilities=food_facilities(spec)
    houses=personal_houses(spec,IDS)
    camp_torch_objects=camp_torches(spec,houses)
    # First validate plots against the island, then put their own walls on
    # those plots. Only the standalone local trial supplies this overlay.
    village_geometry=get(spec,:village_geometry,nothing)
    if village_geometry!==nothing
        check(district && low_obstacles && !isempty(houses) && island_life===nothing &&
            checkpoint_dir===nothing && resume_from===nothing && get(spec,:world_history,nothing)===nothing,
            "village_geometry_requires_local_district")
    end
    village_layers=village_geometry===nothing ? nothing : village_obstacle_layers(spec,village_geometry)
    high_objects=village_layers===nothing ? spec.obstacles : village_layers.high
    visual_objects=hasproperty(spec,:visual_landmarks) ? vcat(collect(high_objects),collect(spec.visual_landmarks)) : high_objects
    visual_objects=vcat(collect(visual_objects),food_facility_visuals(facilities),personal_house_visuals(houses),camp_torch_objects)
    # Static world light is prepared once, never passed into actor memory.
    # Moving carried lights remain beacons; their area lighting is not modelled.
    local_lighting=prepare_local_lighting(visual_objects;enabled=get(spec,:local_lighting,true),
        settings=get(spec,:local_lighting_settings,(;)))
    tree_resources=get(spec,:tree_resources,nothing)
    if landmark_routes && tree_resources===nothing && hasproperty(spec,:tree_visual_seed)
        tree_resources=scene_tree_resources(spec,spec.tree_visual_seed)
    end
    seasonal_trees=landmark_routes && district && tree_resources!==nothing
    refresh_crowns=seasonal_trees
    landmark_objects=landmark_routes && !seasonal_trees ? prepare_landmark_objects(visual_objects,tree_resources) : nothing
    skyline_objects=skyline_mode=="off" ? nothing : prepare_skyline_objects(visual_objects)
    history=get(spec,:world_history,nothing)
    history!==nothing && (get(history,:portable_items,nothing)!==nothing || !isempty(get(spec,:portable_items,Any[])) || !isempty(get(spec,:loose_items,Any[]))) && error("portable item world transfer requires daily checkpoints")
    history!==nothing && get(history,:food_exchange,nothing)!==nothing && error("food exchange world transfer requires daily checkpoints")
    history!==nothing && get(history,:food_resources,nothing)!==nothing && error("typed food world transfer requires daily checkpoints")
    history!==nothing && get(history,:wildlife,nothing)!==nothing && error("grazing world transfer requires daily checkpoints")
    wildlife=LWGrazing.build(spec,clock;low_obstacles)
    world_offset=history===nothing ? 0 : Int(history.next_us)
    if island_life!==nothing
        check(district && history===nothing && wildlife===nothing &&
            checkpoint_dir===nothing && resume_from===nothing && !renewable_food && !dropping &&
            get(spec,:typed_food,false),"island_life_requires_joint_district")
        previous_days=haskey(island_life,:prior) ? length(island_life.prior[:daily]) : 0
        check(days==1+previous_days,"island_life_day_sequence")
        world_offset=island_life.joined_us
    end
    if history!==nothing
        check(history.rule=="native-cohort-world-v1" && history.day_us==clock.day_us,"world_history_rule")
        check(history.renewable==renewable_food && history.hazard_mode==dynamic_hazard_mode && history.dropping==dropping && history.wear_enabled==ground_wear,"world_history_modes")
        check(get(spec,:landscape,nothing)==get(history,:landscape,nothing),"world_history_landscape")
        check(spec.obstacles==history.obstacles && spec.food==history.renewal_targets && spec.ground_patches==history.ground_patches,"world_history_geometry")
        check(world_offset>=0 && mod(world_offset,clock.day_us)==0,"world_history_clock")
        check((history.ground!==nothing)==ground_wear,"world_history_ground")
        ground_wear && check(history.ground.now_us==world_offset,"world_history_ground_clock")
        check((history.hazards!==nothing)==(dynamic_hazard_mode!="off"),"world_history_hazards")
        dynamic_hazard_mode!="off" && check(world_offset-1_000_000<=history.hazards.last_us<=world_offset,"world_history_hazard_clock")
        check(length(history.food)>=length(spec.food) && length(history.food)==length(history.stock),"world_history_food")
        check(all(x->x isa Integer && !(x isa Bool) && x>=0,history.stock),"world_history_stock")
        check(all(history.food[i]==spec.food[i] for i in eachindex(spec.food)),"world_history_resource_geometry")
        cargo_ids=[Int(item.index) for item in history.cargo]
        check(length(cargo_ids)<=256 && length(unique(cargo_ids))==length(cargo_ids) && sort(cargo_ids)==collect(length(spec.food)+1:length(history.food)),"world_history_cargo_indices")
        check(dropping || isempty(cargo_ids),"world_history_cargo_mode")
    end
    w=moving_world(spec);w.capacity=100_000
    if village_layers!==nothing
        w.obstacles=[RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in high_objects]
    end
    high=copy(w.obstacles);low=low_obstacles ? spec.low_obstacles : Any[]
    village_layers===nothing || (low=village_layers.low)
    append!(w.obstacles,[RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in low])
    # Only static district geometry. Never narrow the authoritative world,
    # social sight, actual movement or the mobile light list.
    district_windows=district && get(spec,:district_windows,true) ?
        prepare_district_windows(land,high_objects,w.obstacles,landmark_routes ? visual_objects : ()) : nothing
    climb_stats=Dict(a=>D("attempts"=>0,"performed"=>0,"distance"=>0.,"delta_mismatches"=>0,"records"=>Any[]) for a in IDS)
    hazard_world=dynamic_hazards()
    if history!==nothing && dynamic_hazard_mode!="off"
        old=history.hazards
        for key in ("territory","patrol")
            for (k,v) in pairs(getproperty(old,Symbol(key)))
                hazard_world[key][String(k)]=k in (:position,:home,:center) ? Tuple(Float64.(v)) : v
            end
        end
        hazard_world["last_us"]=Int(old.last_us)
        if hazard_world["territory"]["target"]!==nothing
            hazard_world["territory"]["target"]=nothing;hazard_world["territory"]["mode"]="returning"
        end
    end
    sky=Dict(a=>orientation_state(a) for a in IDS)
    safety_loops=Dict(a=>BasicLoop(a*":safety";parent=a*":life",probabilistic=true,seed=choice_seed) for a in IDS)
    safety=Dict(a=>safety_state() for a in IDS)
    horizons=Dict(a=>horizon_state(a) for a in IDS)
    check(!exploration_horizon || landmark_routes,"horizon_requires_observed_fan")
    inertia=nothing # Reserved checkpoint slot; old observations/receipts are no longer produced.
    check(!experience_bundles || (food_body && general_sleep),"bundles_require_hunger_sleep")
    check(!bundle_credit || experience_bundles,"credit_requires_bundles")
    check(!selection_trails || food_body,"trails_require_food_body")
    check(!(selection_trails && bundle_credit),"trail_bundle_credit_conflict")
    trails=Dict(a=>selection_trail_state(a) for a in IDS)
    bundles=Dict(a=>bundle_state(a) for a in IDS)
    check(!body_purpose || food_body,"body_purpose_requires_hunger")
    check(!daily_delivery_enabled || (mb_simulation && basic_loop),"daily_delivery_requires_mb_loop")
    provision_enabled=get(spec,:food_security_provision,daily_delivery_enabled && get(spec,:typed_food,false))
    check(provision_enabled isa Bool && (!provision_enabled || (daily_delivery_enabled && get(spec,:typed_food,false))),"food_security_provision_requires_typed_daily_plan")
    acorn_quest=get(spec,:configured_acorn_quest,false)
    one_day_tasting=get(spec,:configured_tasting_one_day,false)
    check(one_day_tasting isa Bool,"one_day_tasting_flag")
    check(!one_day_tasting || (mb_simulation && basic_loop && get(spec,:typed_food,false) && !shared_stores &&
        !get(spec,:configured_tasting_training,false) && !acorn_quest),"one_day_tasting_requires_personal_mb_without_other_tasting_course")
    processing_teaching=get(spec,:configured_processing_teaching,false)
    check(processing_teaching isa Bool && (!processing_teaching || (one_day_tasting && get(spec,:food_processing,true))),"processing_teaching_requires_one_day_tasting_processing")
    spoilage_teaching=get(spec,:configured_food_spoilage_teaching,false)
    check(spoilage_teaching isa Bool && (!spoilage_teaching || processing_teaching),"spoilage_teaching_requires_processing_teacher")
    one_day_tasting && foreach(m->configured_one_day_tasting_begin!(m,0;any_quality=processing_teaching),values(mb_maps))
    processing_teaching && foreach(m->configured_processing_teaching_begin!(m,0),values(mb_maps))
    tasting_pending(a)=(one_day_tasting && configured_one_day_tasting_active(mb_maps[a])) ||
        (processing_teaching && configured_processing_teaching_engaged(mb_maps[a]))
    quest_release=get(spec,:configured_quest_release,false)
    check(quest_release isa Bool && (!quest_release || (acorn_quest && daily_delivery_enabled)),"quest_release_requires_quest_daily_plan")
    acorn_tasting=get(spec,:configured_acorn_tasting,false)
    check(acorn_tasting isa Bool && (!acorn_tasting || (acorn_quest && get(spec,:food_processing,true))),"acorn_tasting_requires_quest_processing")
    check(acorn_quest isa Bool,"acorn_quest_flag")
    check(!acorn_quest || (get(spec,:configured_camp_landmark,false) && get(spec,:configured_camp_experience,false)),"acorn_quest_requires_camp_learning")
    check(!acorn_quest || (mb_simulation && basic_loop && configured_observation_enabled && (!daily_delivery_enabled || quest_release) && get(spec,:typed_food,false)),"acorn_quest_requires_observation_mb_typed_food_without_daily_goal")
    if acorn_quest
        for a in IDS;mb_maps[a]["training_quest"]=configured_acorn_quest_state(;tasting=acorn_tasting);end
    end
    food_processing_enabled=get(spec,:food_processing,true)
    food_kitchen(actor)=(;actor,foods,facilities,position=w.positions[actor],processing=food_processing_enabled)
    food_desire=get(spec,:food_desire,mb_simulation && get(spec,:typed_food,false))
    check(food_desire isa Bool && (!food_desire || (mb_simulation && basic_loop && get(spec,:typed_food,false))),"food_desire_requires_typed_mb")
    check(food_processing_enabled isa Bool,"food_processing_must_be_bool")
    check(get(spec,:food_owned_outlook,true) isa Bool,"food_owned_outlook_must_be_bool")
    check(get(spec,:harvest_intake_forecast,true) isa Bool,"harvest_intake_forecast_must_be_bool")
    post_return_idle=get(spec,:post_return_idle,false)
    post_return_meal=get(spec,:post_return_meal,false)
    house_idle_enabled=get(spec,:personal_house_idle,false)
    check(house_idle_enabled isa Bool && (!house_idle_enabled || (!isempty(houses) && !post_return_idle)),"house_idle_requires_houses_without_legacy_idle")
    house_by_actor=Dict(h.owner=>h for h in houses)
    trade_idle=get(spec,:configured_trade_idle,false)
    check(trade_idle isa Bool && (!trade_idle || (post_return_idle && post_return_meal && get(spec,:incidental_items,false) && get(spec,:item_exchange,true))),"trade_idle_requires_return_meal_and_exchange")
    check(post_return_meal isa Bool && (!post_return_meal || (post_return_idle && get(spec,:typed_food,false))),"post_return_meal_requires_typed_idle")
    check(post_return_idle isa Bool,"post_return_idle_must_be_bool")
    check(!post_return_idle || daily_delivery_enabled,"post_return_idle_requires_daily_plan")
    check(!post_return_idle || ((!get(spec,:social_relationships,false) || trade_idle) && !get(spec,:food_exchange,false)),"post_return_idle_requires_social_wakeup")
    if daily_delivery_enabled
        for a in IDS
            mb_maps[a]["configured_daily_delivery"]=configured_daily_delivery_state()
            mb_maps[a]["daily_plan"]=mb_daily_plan_state(a,choice_seed)
            post_return_idle && (mb_maps[a]["configured_post_return_idle"]=configured_post_return_idle_state())
        end
    end
    predictability_enabled=get(spec,:predictability_forecast,false)
    check(predictability_enabled isa Bool && (!predictability_enabled || (mb_simulation && daily_delivery_enabled && provision_enabled)),"predictability_requires_daily_provision_mb")
    predictability_enabled && foreach(m->predictability_state!(m),values(mb_maps))
    predictability_diagnostics=get(spec,:predictability_diagnostics,false)
    check(predictability_diagnostics isa Bool,"predictability_diagnostics_bool")
    configured_body_states=Dict(a=>configured_body_state(a) for a in IDS)
    hunger=Dict(a=>hunger_state(a) for a in IDS)
    check(digestion_mode in ("off","ordinary","meat"),"digestion_mode")
    guts=if digestion_mode=="off"
        nothing
    else
        Dict(a=>begin
            # Stable actor identity, independent of action RNG and roster order.
            bytes=sha256("lw-taste:"*a)
            preference=ntuple(i->0.6*(2Int(bytes[i])/255-1),3)
            Digestion(;taste_preference=preference,macronutrients=get(spec,:macronutrient_body,true),
                reserve=spec.reserve[actor_index],day_seconds=clock.day_us/1e6)
        end for (actor_index,a) in enumerate(IDS))
    end
    meal_kind=digestion_mode=="meat" ? 2 : 1
    metabolism=Dict(a=>0. for a in IDS)
    check(!body_field || food_body,"body_field_requires_hunger")
    body_fields=Dict(a=>D("applied"=>0,"changed"=>0) for a in IDS)
    response_stats=Dict(a=>D("decisions"=>0,"request_decisions"=>0,"requests"=>0,"withheld"=>0,"give"=>0,"refuse"=>0,"experienced"=>0,"records"=>Any[]) for a in IDS)
    check(ground_mode in ("flat","patches","shadow"),"ground_mode")
    patches=ground_mode=="flat" ? Any[] : spec.ground_patches
    check(!ground_continuity || ground_perception,"ground_continuity_requires_perception")
    check(rho_profile in ("off","coarse","fine","home-distance"),"rho_profile")
    check(rho_profile=="off" || (ground_continuity && continuous_descent),"rho_requires_structure_and_descent")
    check(skyline_mode in ("off","rays","subrays"),"skyline_mode")
    skyline_states=Dict(a=>skyline_state() for a in IDS)
    reposition_states=Dict(a=>reposition_state(a) for a in IDS)
    ground_models=Dict(a=>ground_memory(a) for a in IDS);ground_receipts=Dict{String,Any}()
    ground_method_indices=ground_continuity ? Dict(a=>GroundMethodIndex() for a in IDS) : nothing
    inherited_ground=history===nothing ? get(spec,:ground_history,nothing) : history.ground
    check(inherited_ground===nothing || ground_wear,"ground_history_requires_wear")
    wear=inherited_ground===nothing ? GroundWear(Int(clock.day_us)) : restore_wear(inherited_ground,Int(clock.day_us))
    artificial_roads=get(spec,:artificial_roads,Any[])
    check(isempty(artificial_roads) || ground_wear,"artificial_roads_require_ground_wear")
    # An inherited world already owns its aged roads; never rebuild on resume.
    inherited_ground===nothing && place_roads!(wear,artificial_roads)
    wear_offset=wear.now
    ground_views=Dict(a=>D("observations"=>0,"counts"=>D(),"records"=>Any[]) for a in IDS)
    if land!==nothing && !district
        check(land.rule=="lw-riparian-base-v1" && isfinite(land.phase) && -.4<=land.phase<=.4,"landscape_rule")
    end
    ground_land=prepare_ground_lookup(land)
    dry=p->ground_land===nothing || !(landscape_material(ground_land,p) in ("water","outside"))
    base_ground=p->ground_land===nothing ? ground_resistance(p,patches) : landscape_resistance(ground_land,p)
    worn_ground=p->1+(base_ground(p)-1)*(ground_wear && dry(p) ? wear_factor(wear,p) : 1.)
    district_sea=district ? district_coast(ground_land) : nothing
    base_resistance_at=district ? DistrictGround(base_ground,ground_land.extent,district_sea) : base_ground
    resistance_at=district ? DistrictGround(worn_ground,ground_land.extent,district_sea) : worn_ground
    ground_stats=Dict(a=>D("walks"=>0,"high_resistance_walks"=>0,"projection_decisions"=>0,"delta_mismatches"=>0,"records"=>Any[]) for a in IDS)
    food=Any[f for f in spec.food];dropped=cargo_ground()
    village_layers===nothing || (food=village_food_sites(food,village_layers.trunks))
    observation_states=Dict(a=>configured_observation_state(w.positions[a]) for a in IDS)
    configured_camp_landmark=get(spec,:configured_camp_landmark,false)
    configured_camp_experience=get(spec,:configured_camp_experience,false)
    goal_arrival_enabled=get(spec,:goal_arrival,false)
    house_entry_enabled=get(spec,:house_entry_focus,false)
    check(house_entry_enabled isa Bool && (!house_entry_enabled ||
        (village_layers!==nothing && house_idle_enabled && ground_perception && ground_continuity &&
         goal_arrival_enabled && rho_profile!="off")),"house_entry_requires_local_village_and_rho")
    house_lesson_actors=configured_house_lesson_roster(spec,house_entry_enabled)
    house_stores=configured_house_stores(spec,house_by_actor,house_entry_enabled,shared_stores)
    check(!get(spec,:rho_box_boundaries,false) || (goal_arrival_enabled && ground_continuity && rho_profile!="off"),"rho_boxes_require_goal_arrival_structure_and_rho")
    check(!goal_arrival_enabled || mb_simulation,"goal_arrival_requires_mb")
    goal_arrival_enabled && foreach(a->(mb_maps[a]["goal_arrival"]=D(g=>goal_arrival_state() for g in ("home","food"))),IDS)
    check(!configured_camp_experience || configured_camp_landmark,"camp_experience_requires_landmark")
    configured_camp_experience && foreach(a->(mb_maps[a]["place_mb"]=mb_place_state()),IDS)
    check(!configured_camp_landmark || (configured_observation_enabled && landmark_routes),"camp_landmark_requires_observation")
    configured_camp_landmark && foreach(a->(observation_states[a]["camp_landmark"]=configured_camp_landmark_state()),IDS)
    yaw=Dict(a=>0. for a in IDS);stock=Int[f.stock for f in food]
    if history!==nothing
        food=Any[f for f in history.food];stock=Int[v for v in history.stock]
        check(length(food)==length(stock) && all(>=(0),stock),"world_history_food")
        for item in history.cargo
            index=Int(item.index);check(1<=index<=length(stock),"world_history_cargo")
            dropped["origins"][index]=(source=item.source.source,dropper=occursin('/',String(item.source.dropper)) ? String(item.source.dropper) : "inherited/"*String(item.source.dropper),drop_operation=item.source.drop_operation)
            stock[index]==0 && (dropped["empty_at"][index]=0)
        end
    end
    check(regrowth_days isa Integer && regrowth_days>=1 && regrowth_capacity isa Integer && regrowth_capacity>=0,"regrowth_config")
    food_season=seasonal_food_config(spec,renewable_food,regrowth_days)
    history!==nothing && check(seasonal_food_config((food_season=get(history,:food_season,nothing),),renewable_food,regrowth_days)==food_season,"world_history_food_season")
    shared=history===nothing ? get(spec,:initial_shared_stock,0) : get(history,:shared_stock,0)
    check(shared isa Integer && !(shared isa Bool) && shared>=0 && (shared_stores || shared==0),"shared_stock")
    history!==nothing && check(get(history,:shared_stores,false)==shared_stores && get(history,:regrowth_days,1)==regrowth_days && get(history,:regrowth_capacity,0)==regrowth_capacity,"world_history_store_regrowth")
    storage_stats=D("deposited"=>0,"taken"=>0,"records"=>Any[])
    stores=Dict(a=>0 for a in IDS);states=Dict(a=>social_initial() for a in IDS)
    live=Dict(a=>live_aid(a) for a in IDS);results=Dict(a=>D() for a in IDS)
    answered=Dict(a=>Set{String}() for a in IDS);learning=Dict(a=>sleeper(0) for a in IDS)
    counts=Dict(a=>Dict{String,Int}() for a in IDS);events=Any[];previous=Dict{String,Any}()
    distance=Dict(a=>0. for a in IDS)
    run_stats=Dict(a=>D("attempts"=>0,"performed"=>0,"distance"=>0.,"delta_mismatches"=>0,"records"=>Any[]) for a in IDS)
    routes=Dict(a=>route_memory() for a in IDS)
    relation_fields=Dict(a=>relation_field_state() for a in IDS)
    check(!relation_field || landmark_routes,"relation_requires_routes")
    harvest=Dict(a=>harvest_state(a) for a in IDS);harvest_pending=Dict{String,Any}()
    model_relearn && foreach(a->(harvest[a]["relearn_enabled"]=true),IDS)
    field_stats=Dict(a=>D("applied"=>0,"selection_changes"=>0,"examples"=>Any[],"by_model"=>D()) for a in IDS)
    cargo=Dict(a=>Union{Nothing,String}[] for a in IDS)
    max_radius=Dict(a=>0. for a in IDS)
    loops=Dict(a=>Dict(f=>BasicLoop(a*":"*f;parent=a*(body_purpose ? ":energy-maintenance" : ":food-security"),threshold=Int(goal_switch_threshold),probabilistic=true,seed=choice_seed) for f in ("food","home")) for a in IDS)
    processing_teaching && foreach(a->(loops[a]["observed_processing"]=BasicLoop(a*":observed_processing";probabilistic=true,seed=choice_seed)),IDS)
    processing_teacher=processing_teaching ? configured_processing_teacher_for_camp(spec,facilities;day_us=clock.day_us) : nothing
    configured_camp_guide_setup!(processing_teacher,spec,configured_camp_experience)
    guided_course=get(spec,:configured_camp_guide,false)
    if inherited_mb!==nothing
        for a in keys(inherited_mb["maps"]),f in ("food","home");mb_transfer_methods!(loops[a][f],inherited_mb["methods"][a][f]);end
    end
    check(!sleep_maintenance || sleep_actions,"maintenance_needs_sleep_actions")
    check(!sleep_actions || general_sleep,"sleep_actions_need_review")
    action_models=Dict(a=>sleep_action_state(a) for a in IDS)
    general=Dict(a=>general_sleep_state() for a in IDS)
    purposes=Dict(a=>return_purpose() for a in IDS)
    pending=Dict{String,Any}();daily=Any[];day_starts=Any[]
    physical()=D(a=>D("position"=>collect(w.positions[a]),"yaw"=>yaw[a],"body"=>bodydict(w.bodies[a]),
        "activity_capacity_plan"=>haskey(mb_maps[a],"activity_capacity_plan") ? deepcopy(D(k=>v for (k,v) in mb_maps[a]["activity_capacity_plan"] if k!="loop")) : nothing,
        "personal_house"=>personal_house_presence(houses,a,w.positions[a]),
        "house_attention"=>house_idle_enabled ? deepcopy(configured_house_state!(mb_maps[a])) : nothing,
        "fire_rest"=>haskey(mb_maps[a],"configured_fire_rest") ? deepcopy(D(k=>v for (k,v) in mb_maps[a]["configured_fire_rest"] if k!="rng")) : nothing,
        "body_purpose"=>body_purpose ? deepcopy(configured_body_states[a]) : nothing,"return_purpose"=>deepcopy(purposes[a]),"inventory"=>w.inventory[a],"personal_stock"=>stores[a],"social_count"=>length(states[a]["records"]),
        "social_model"=>deepcopy(states[a]["model"]),"loops"=>D(f=>loop_snapshot(s) for (f,s) in loops[a]),
        "routes"=>landmark_routes ? deepcopy(routes[a]) : nothing,"max_radius_observer_only"=>max_radius[a],
        "harvest"=>harvest_sleep ? deepcopy(harvest[a]) : nothing) for a in IDS)
    for (i,a) in enumerate(IDS)
        w.inventory[a]=spec.initial_inventory[i];w.bodies[a]=guts!==nothing && guts[a].macro_body!==nothing ? HumanBody(guts[a].macro_body.body,guts[a].macro_body.hours_per_second) : Body(10.,0.,spec.reserve[i],0.)
        append!(cargo[a],fill(nothing,w.inventory[a]))
        hasproperty(spec,:initial_personal_stock) && (stores[a]=spec.initial_personal_stock[i])
    end
    check(!shared_stores || all(v==0 for v in values(stores)),"shared_personal_conflict")
    foods=food_resources(spec,w,food,stock,shared,stores)
    # Unharvested sites have no expiry clock. Regrowth adds world stock only;
    # carried/stored/dropped batches retain their own harvest deadlines.
    salt_training=get(spec,:configured_salt_tasting,false)
    check(salt_training isa Bool && (!salt_training || get(spec,:configured_fishing_training,false)),"salt_requires_fishing_training")
    visual_training=get(spec,:configured_salted_fish_sample,false)
    check(visual_training isa Bool && (!visual_training || (get(spec,:configured_fishing_training,false) && !salt_training)),"visual_fish_lesson_conditions")
    fishing_training=get(spec,:configured_fishing_training,false)
    check(fishing_training isa Bool,"fishing_training_flag")
    validate_river_fishing(food)
    fishing_enabled=any(fishing_site,food)
    # Exploration and gathering also produce acquisition evidence on maps
    # without fishing sites. Use the same scope for selection and feedback.
    acquisition_enabled=mb_simulation && !acorn_quest
    search_patch_enabled=acquisition_enabled && basic_loop && ground_continuity && continuous_descent &&
        get(spec,:search_patch_goal,false)
    visible_approach_enabled=acquisition_enabled && goal_arrival_enabled && get(spec,:configured_visible_food_approach,true)
    harvest_intake_enabled=acquisition_enabled && foods!==nothing && get(spec,:harvest_intake_forecast,true)
    check(!fishing_training || (fishing_enabled && !acorn_quest && !shared_stores),"fishing_training_requires_site_and_separate_personal_training")
    if fishing_training
        for a in IDS
            sample_kind=visual_training ? RDLBody.SALTED_FISH : RDLBody.FISH_FOOD
            check(foods!==nothing && (sample_kind in foods.inventory[a] || foods.personal[a][sample_kind]>=1),"fishing_training_requires_initial_tasting_sample")
            mb_maps[a]["fishing_training"]=configured_fishing_training_state(;salt=salt_training,visual=visual_training)
        end
    end
    check(!fishing_enabled || (foods!==nothing && basic_loop && mb_simulation),"fishing_requires_typed_mb")
    foods!==nothing && (foods.game.fishing["seed"]=choice_seed)
    for f in food
        fishing_site(f) && check(site_food_kind(f)==RDLBody.FISH_FOOD,"fishing_requires_fish_food_pool")
    end
    items=portable_items(spec,w)
    # A food-only scene can leave shells without switching on a new
    # per-tick item observation, choice or trading policy.
    scene_items_enabled=items!==nothing
    fishing_rod_item_id=get(spec,:fishing_rod_item_id,nothing)
    fishing_tool_validate(items,fishing_rod_item_id)
    visual_training && check(items!==nothing && haskey(items["registry"],ROCK_SALT_ITEM),"missing_salt_display")
    salt_training && check(all(a->configured_salt_sample(items,a)!==nothing,IDS),"salt_training_requires_owned_samples")
    item_actions=configured_item_actions(spec,items!==nothing)
    incidental_enabled=get(spec,:incidental_items,false)
    item_exchange_enabled=get(spec,:item_exchange,incidental_enabled)
    observed_work_wait=get(spec,:observed_processing_wait,false)
    trade_work_wait=get(spec,:configured_trade_work_wait,false) && !observed_work_wait
    check(trade_work_wait isa Bool && (!trade_work_wait || item_exchange_enabled),"trade_work_wait_requires_exchange")
    check(item_exchange_enabled isa Bool,"item_exchange_flag")
    check(!item_exchange_enabled || incidental_enabled,"item_exchange_requires_incidental")
    item_attention_enabled=get(spec,:item_attention,false)
    check(item_attention_enabled isa Bool,"item_attention_flag")
    check(!item_attention_enabled || incidental_enabled,"item_attention_requires_incidental")
    check(incidental_enabled isa Bool,"incidental_items_flag")
    check(!incidental_enabled || (items!==nothing && basic_loop),"incidental_items_require_world_and_loop")
    incidental_items=incidental_enabled ? D(a=>incidental_item_state(a,choice_seed) for a in IDS) : nothing
    incidental_snapshot()=D(a=>begin
        symbol_actor_snapshot=configured_symbol_meeting_snapshot_merge!(incidental_item_snapshot(incidental_items[a]),incidental_items[a])
        symbol_consensus_snapshot=configured_symbol_consensus_actor_snapshot(incidental_items[a])
        symbol_consensus_snapshot!==nothing && (symbol_actor_snapshot["symbol_consensus"]=symbol_consensus_snapshot)
        requested_snapshot=configured_symbol_requested_runtime_actor_snapshot(incidental_items[a])
        if requested_snapshot!==nothing
            symbol_actor_snapshot["symbol_requested_meeting"]=requested_snapshot
            symbol_actor_snapshot["symbol_repair"]=configured_symbol_requested_runtime_repair_snapshot(incidental_items[a])
        end
        symbol_actor_snapshot
    end for a in IDS)
    exchange_enabled=get(spec,:food_exchange,false)
    open_stores=get(spec,:open_stores,false)
    check(open_stores isa Bool,"open_stores_flag")
    check(exchange_enabled isa Bool,"food_exchange_flag")
    check(!exchange_enabled || (foods!==nothing && !shared_stores),"food_exchange_requires_personal_typed_food")
    relationship_enabled=get(spec,:social_relationships,false)
    check(relationship_enabled isa Bool,"social_relationships_flag")
    aid_deliberation_enabled=get(spec,:aid_deliberation,false)
    check(aid_deliberation_enabled isa Bool && (!aid_deliberation_enabled ||
        (relationship_enabled && mb_simulation && foods!==nothing && !shared_stores)),"aid_deliberation_requires_owner_food_mb")
    check(get(spec,:meeting_name_calls,false) isa Bool,"meeting_name_calls_flag")
    check(!get(spec,:meeting_name_calls,false) || (relationship_enabled && get(spec,:camp_trade_calls,false) && get(spec,:peer_identity_roster,nothing)!==nothing),"meeting_name_calls_requires_relations_calls_roster")
    # The historical checkpoint slot remains reserved; no food-only controller runs.
    check(!exchange_enabled || item_exchange_enabled,"food_exchange_requires_mixed_item_exchange")
    trades=nothing
    relations=relationship_enabled ? D(a=>social_relations_state(a;relational=true) for a in IDS) : nothing
    if relations!==nothing
        for a in IDS
            relations[a]["aid"]=social_aid_state(a;seed=choice_seed)
            relations[a]["visual_aid"]=visual_aid_state(a;seed=choice_seed)
            relations[a]["aid_deliberation_enabled"]=aid_deliberation_enabled
            relations[a]["gradient_logging"]=get(spec,:gradient_logging,true)
            relations[a]["peer_rho_enabled"]=get(spec,:social_peer_rho,true)
            check(relations[a]["peer_rho_enabled"] isa Bool,"social_peer_rho_flag")
            check(relations[a]["gradient_logging"] isa Bool,"gradient_logging_flag")
            relations[a]["approach"]=D("proposed"=>0,"selected"=>0,"contacts"=>0,"records"=>Any[])
            states[a]["records_pruned"]=0
        end
    end
    aid_view(a)=relations===nothing ? live[a].state : social_aid_pressure(relations[a]["aid"])
    relation_snapshot()=D(a=>social_relations_snapshot(relations[a]) for a in IDS)
    initial=shared+sum(stock)+sum(values(w.inventory))+sum(values(stores));bounds=Int.(clock.phase_boundaries_us)
    replenished=0;replenishments=Any[]
    integrate(a,now,obs)=begin
        before=length(states[a]["records"])
        old_pending=states[a]["pending"]
        if states[a]["pending"]!==nothing
            states[a]=ingest(states[a],D("agent_id"=>a,"capture_us"=>now,
                "observation_id"=>"ob:$now:$a","social"=>obs),results[a])
        end
        relations===nothing && pressure_poll!(live[a],states[a]["records"],before)
        if relations!==nothing && length(states[a]["records"])>before
            r=states[a]["records"][old_pending["message_id"]]
            evidence=social_aid_finish!(relations[a]["aid"],r["message_id"],r["target"],r["outcome"],r["tick"];
                received_kind=get(r,"received_kind",nothing),source=r["source_observation_id"])
            social_relation_event!(relations[a],r["target"],"aid_received",r["message_id"],r["tick"];outcome=r["outcome"],
                value=r["outcome"]=="given" && evidence["actual"]!==nothing ? evidence["actual"] : 0.,
                context=get(old_pending,"social_context",nothing),food_kind=get(r,"received_kind",0))
            # The new MB holds consolidated evidence; the old packet window is
            # only a bounded diagnostic history, not a second lifelong model.
            social_record_window!(states[a])
        end
    end
    # Tick phases: world/clock -> observations -> learning/decision -> actions -> physiology -> daily consolidation.
    checkpoint_code=(checkpoint_dir!==nothing || resume_from!==nothing) ? checkpoint_code_hash() : ""
    start_sec=0
    if island_life!==nothing && haskey(island_life,:prior)
        # Same state graph as a native daily checkpoint. Keep participant time
        # relative to the original entry, including sleep, expiry and training.
        @lw_restore island_life.prior
        start_sec=(days-1)*div(clock.day_us,1_000_000)
    elseif resume_from!==nothing
        saved=checkpoint_load(resume_from,checkpoint_identity,checkpoint_code,days)
        @lw_restore saved.state
        food_restore_kinds!(foods)
        check(trades===nothing,"legacy_food_trade_checkpoint_requires_frozen_source")
        start_sec=saved.day*div(clock.day_us,1_000_000)
    end
    if start_sec>0
        item_restore_food_terms!(items)
        for a in IDS
            retire_food_cue_forecasts!(loops[a]["food"])
        end
        # The trainer owns a separate food ledger in older joint saves too.
        processing_teacher===nothing || food_restore_kinds!(get(processing_teacher,"foods",nothing))
    end
    if relations!==nothing
        for a in IDS
            relations[a]["trade_relationship_investment"]=get(spec,:trade_relationship_investment,false)
            relations[a]["aid_deliberation_enabled"]=aid_deliberation_enabled
        end
    end
    home_activity_attach!(storage_stats,w.positions,spec.home,start_sec*1_000_000)
    for a in IDS;configured_fishing_tool_setup!(mb_maps[a],spec);end
    for a in IDS;mb_maps[a]["trade_use_outlook"]=get(spec,:trade_use_outlook,false);mb_maps[a]["trade_stock_outlook"]=get(spec,:trade_stock_outlook,false);end
    for a in IDS;mb_maps[a]["meal_goal_enabled"]=get(spec,:meal_goal,false);end
    for a in IDS;mb_maps[a]["owned_food_outlook_enabled"]=get(spec,:food_owned_outlook,true);end
    for a in IDS;mb_maps[a]["food_search_resistance_enabled"]=get(spec,:mb_food_search_resistance,true);end
    function process_sleep!(a,now,day,action,status)
                cycle=learning[a]["sleep"]["cycle"]
                harvest_sleep && action=="rest" && freeze_harvest!(harvest[a],cycle,now)
                if general_sleep && cycle["status"]=="pending" && cycle["rest_us"]==0 && action=="rest"
                    freeze_general!(general[a],a,now;retained=sleep_retention)
                    mb_sleep && mb_sleep_freeze!(mb_maps[a],now)
                end
                if relations!==nothing && cycle["status"]=="pending" && cycle["rest_us"]==0 && action=="rest"
                    social_mb_sleep_freeze!(relations[a],day,now)
                end
                callback=(harvest_sleep || general_sleep || relations!==nothing ||
                    (incidental_items!==nothing && configured_symbol_mb_enabled(incidental_items[a]))) ? ((c,t)->begin
                    harvest_sleep && consolidate_harvest!(harvest[a],c,t)
                    general_sleep && review_general!(general[a],a,day,t)
                    mb_simulation && mb_compress_exploration!(mb_maps[a],day,t)
                    mb_simulation && mb_sleep_organize!(mb_maps[a],day,t)
                    mb_sleep && mb_sleep_review!(mb_maps[a],day,t)
                    experience_bundles && sleep_bundles!(bundles[a],day,general[a]["formation_us"])
                    sleep_maintenance && review_sleep_usage!(action_models[a],day,general[a]["formation_us"])
                    sleep_actions && adopt_sleep_actions!(action_models[a],last(general[a]["reviews"]),a,t)
                    sleep_maintenance && enroll_sleep_usage!(action_models[a],t)
                    relations!==nothing && social_mb_sleep_review!(relations[a],day,t;completed=true)
                    relations!==nothing && trade_investment_sleep!(relations[a],day)
                    incidental_items!==nothing && configured_symbol_mb_sleep!(incidental_items[a],day,t;
                        enabled=get(spec,:symbol_unused_name_decay,true))
                end) : nothing
                receipt!(learning[a],now;phase="night",kind=action=="rest" ? "wait" : action,status=action=="rest" ? "waited" : status,on_complete=callback)
    end
    camp_calls=get(spec,:camp_trade_calls,false)
    check(observed_work_wait isa Bool && (!observed_work_wait || (camp_calls && item_exchange_enabled && relations!==nothing)),"observed_work_wait_requires_social_camp_trade")
    capacity_enabled=get(spec,:activity_capacity,false)
    check(capacity_enabled isa Bool && (!capacity_enabled || (house_idle_enabled && all(w.bodies[a] isa HumanBody for a in IDS))),"activity_capacity_requires_human_houses")
    if capacity_enabled
        for a in IDS;w.bodies[a]=configured_capacity_attach(w.bodies[a]);end
    end
    camp_processing=get(spec,:camp_trade_processing,false)
    future_products=get(spec,:camp_future_products,false)
    check(future_products isa Bool && (!future_products || (camp_calls && camp_processing && observed_work_wait)),"future_products_requires_processing_observation")
    camp_open_terms=get(spec,:camp_trade_open_terms,false)
    camp_surplus=get(spec,:camp_trade_surplus,false)
    camp_opportunity=get(spec,:camp_trade_opportunity,false)
    check(camp_opportunity isa Bool && (!camp_opportunity || (camp_calls && house_idle_enabled)),"camp_trade_opportunity_requires_calls_and_house")
    configured_trade_opportunity_setup!(states,incidental_items,camp_opportunity)
    check(camp_open_terms isa Bool && camp_surplus isa Bool && (!(camp_open_terms || camp_surplus) || camp_calls),"camp_trade_extensions_require_calls")
    check(camp_processing isa Bool && (!camp_processing || camp_calls),"camp_trade_processing_requires_calls")
    camp_calls && (incidental_items===nothing || foods===nothing || shared_stores || !item_exchange_enabled) && error("camp_trade_calls requires private typed food and item exchange")
    alphabet_trade_language=get(spec,:alphabet_trade_language,false)
    check(alphabet_trade_language isa Bool && (!alphabet_trade_language || (camp_calls && processing_teaching)),
        "alphabet_trade_language_requires_calls_and_processing_teacher")
    symbol_mb_language=get(spec,:symbol_mb_language,false)
    check(get(spec,:symbol_unused_name_decay,true) isa Bool,"symbol_unused_name_decay_flag")
    check(symbol_mb_language isa Bool && (!symbol_mb_language || alphabet_trade_language),
        "symbol_mb_language_requires_alphabet_trade_language")
    symbol_diary_enabled=get(spec,:symbol_diary,false)
    symbol_diary_naming=get(spec,:symbol_diary_naming,false)
    check(symbol_diary_enabled isa Bool && (!symbol_diary_enabled || symbol_mb_language),
        "symbol_diary_requires_owner_mb_language")
    check(symbol_diary_naming isa Bool && (!symbol_diary_naming || symbol_diary_enabled),
        "symbol_diary_naming_requires_diary")
    symbol_diary_teacher_api=get(spec,:symbol_diary_teacher_api,false)
    check(symbol_diary_teacher_api isa Bool && (!symbol_diary_teacher_api ||
        (symbol_diary_enabled && processing_teacher!==nothing)),"symbol_diary_teacher_requires_diary_and_teacher")
    symbol_diary_combinations=get(spec,:symbol_diary_combinations,false)
    check(symbol_diary_combinations isa Bool && (!symbol_diary_combinations ||
        (symbol_diary_enabled && symbol_diary_teacher_api)),"symbol_diary_combinations_requires_diary_and_teacher")
    symbol_diary_teacher_minutes=get(spec,:symbol_diary_teacher_minutes,false)
    check(symbol_diary_teacher_minutes isa Bool && (!symbol_diary_teacher_minutes ||
        (symbol_diary_enabled && symbol_diary_teacher_api)),"symbol_diary_teacher_minutes_requires_diary_and_teacher")
    symbol_starter_vocabulary=get(spec,:symbol_starter_vocabulary,nothing)
    check((symbol_starter_vocabulary===nothing || symbol_starter_vocabulary isa Bool) &&
        (symbol_starter_vocabulary!==true || symbol_mb_language),"symbol_starter_vocabulary_requires_owner_mb_language")
    symbol_meeting_enabled=get(spec,:symbol_meeting,false)
    check(symbol_meeting_enabled isa Bool && (!symbol_meeting_enabled || symbol_mb_language),
        "symbol_meeting_requires_owner_mb_language")
    symbol_consensus_enabled=get(spec,:symbol_consensus_meeting,false)
    check(symbol_consensus_enabled isa Bool && (!symbol_consensus_enabled || symbol_meeting_enabled),
        "symbol_consensus_requires_symbol_meeting")
    symbol_requested_enabled=get(spec,:symbol_requested_meeting,false)
    check(symbol_requested_enabled isa Bool && (!symbol_requested_enabled || symbol_mb_language),
        "symbol_requested_meeting_requires_owner_mb_language")
    check(!(symbol_requested_enabled && (symbol_meeting_enabled || symbol_consensus_enabled)),
        "symbol_requested_meeting_excludes_daily_meetings")
    symbol_peer_meeting_enabled=symbol_meeting_enabled && !symbol_consensus_enabled
    symbol_meeting_enabled|=symbol_requested_enabled
    symbol_unseeded_actors=get(spec,:symbol_unseeded_actors,String[])
    configured_alphabet_population_setup!(incidental_items,processing_teacher,IDS,choice_seed;
        enabled=alphabet_trade_language,symbol_mb=symbol_mb_language,
        word_profile=get(spec,:symbol_word_profile,nothing),starter_vocabulary=symbol_starter_vocabulary,
        unseeded_actors=symbol_unseeded_actors)
    social_vocabulary_training=get(spec,:social_vocabulary_training,false)
    check(social_vocabulary_training isa Bool && (!social_vocabulary_training ||
        (symbol_mb_language && mb_simulation && processing_teacher!==nothing)),
        "social_vocabulary_training_requires_symbol_mb_map_and_teacher")
    negotiation_observation_learning=get(spec,:negotiation_observation_learning,false)
    check(negotiation_observation_learning isa Bool && (!negotiation_observation_learning || social_vocabulary_training),
        "negotiation_observation_learning_requires_social_vocabulary_training")
    configured_social_runtime_setup!(incidental_items,processing_teacher,spec,clock.day_us)
    spoilage_teaching && configured_food_spoilage_setup!(processing_teacher)
    social_teaching_course=get(spec,:social_teaching_course,false)
    configured_teaching_runtime_setup!(incidental_items,processing_teacher,spec,clock.day_us)
    trade_success_training=get(spec,:configured_trade_success_training,false)
    configured_trade_runtime_setup!(processing_teacher,incidental_items,spec,clock.day_us,spec.home;shared_stores)
    facial_communication_repair=get(spec,:facial_communication_repair,false)
    configured_facial_runtime_setup!(incidental_items,spec)
    incidental_items!==nothing && foreach(a->configured_symbol_diary_setup!(incidental_items[a],
        symbol_diary_enabled;name_missing=symbol_diary_naming),IDS)
    incidental_items!==nothing && foreach(a->configured_symbol_diary_combinations_setup!(
        incidental_items[a],symbol_diary_combinations && !(a in symbol_unseeded_actors)),IDS)
    symbol_diary_teacher_api && configured_symbol_diary_meeting_setup!(processing_teacher,incidental_items,true;
        period_days=get(spec,:symbol_diary_meeting_period_days,SYMBOL_DIARY_MEETING_RULES.period_days),
        max_topics_per_actor=get(spec,:symbol_diary_meeting_topics_per_actor,SYMBOL_DIARY_MEETING_RULES.max_topics_per_actor),
        allow_new_combinations=symbol_diary_combinations)
    if incidental_items!==nothing
        foreach(a->configured_symbol_meeting_setup!(incidental_items[a],symbol_peer_meeting_enabled),IDS)
    end
    symbol_consensus_enabled && configured_symbol_consensus_setup!(processing_teacher,incidental_items,true;
        day_us=clock.day_us,seed=choice_seed)
    incidental_items!==nothing && configured_symbol_requested_runtime_setup!(processing_teacher,incidental_items,
        symbol_requested_enabled;seed=choice_seed)
    for learner in house_lesson_actors
        configured_house_lesson!(mb_maps[learner],house_by_actor[learner],w,base_resistance_at,high_objects,high,clock.day_us)
    end
    camp_radius=maximum([1.25;[hypot(h.x-spec.home[1],h.z-spec.home[2])+h.radius for h in values(house_by_actor)]])
    camp_inside(a)=hypot(w.positions[a][1]-spec.home[1],w.positions[a][2]-spec.home[2])<=camp_radius
    predictability_diagnostics && predictability_activity_attach!(storage_stats,w.positions,spec.home,camp_radius)
    predictability_day_started=time_ns();predictability_day_gc=Base.gc_num()
    focus_enabled=get(spec,:task_focus,true)
    focus_positions=copy(w.positions)
    wildlife_previous_positions=wildlife===nothing ? Tuple{Float64,Float64}[] : collect(zip(wildlife.animals.x,wildlife.animals.z))
    # Rebuild after restore. Dropped cargo can append or reuse a site at a
    # different position. Stock and food condition always come from this tick.
    food_points=dropping ? nothing : prepare_food_points(food)
    for sec in start_sec:days*div(clock.day_us,1_000_000)-1
        tick_time=lw_tick_time(clock,world_offset+sec*1_000_000,world_offset)
        now=tick_time.now_us;w.seconds=sec
        visual_illumination=tick_time.illumination
        if processing_teaching && tick_time.first_day && any(a->configured_processing_teaching_active(mb_maps[a]),IDS)
            now>=PROCESSING_TEACHING_RULES.attention_seconds*1_000_000 && configured_processing_teacher_start!(processing_teacher,now)
            configured_processing_teacher_tick!(processing_teacher,now)
        end
        foods!==nothing && (shared=food_expire_fish!(foods,w,cargo,food,stock,stores,shared,div(now,clock.day_us)))
        capacity_sleep_ids=capacity_enabled ? Set(a for a in IDS if configured_capacity_sleep_active!(mb_maps[a],w.bodies[a],now)) : Set{String}()
        collapsed_ids=Tuple(a for a in IDS if !(a in capacity_sleep_ids) && configured_collapse_active(w.bodies[a];enabled=get(spec,:collapse_cognition_gate,true)))
        for a in IDS
            if !(a in collapsed_ids) && haskey(mb_maps[a],"collapse_gate")
                mb_maps[a]["collapse_gate"]["active"]=false
            end
        end
        paused_ids=post_return_idle ? Set(a for a in IDS if !(a in collapsed_ids) && !tasting_pending(a) && (!trade_idle || configured_trade_idle_ready!(mb_maps[a],incidental_items[a],items,w,a,now,clock.day_us;social_notice=relations!==nothing && (get(relations[a],"aid_delivery",nothing)!==nothing || configured_social_notice(w,a,answered[a])))) && configured_post_return_idle!(mb_maps[a],now,clock.day_us,bounds[3];pending=haskey(pending,a),observing=configured_observation_enabled && tick_time.first_day,require_meal=post_return_meal)) : ()
        if fishing_rod_item_id!==nothing && post_return_idle
            # Returning the borrowed tool is an outstanding home chore, even
            # when an older input enables immediate post-return suspension.
            filter!(a->!configured_fishing_tool_return_pending(mb_maps[a];
                at_home=hypot(w.positions[a][1]-spec.home[1],w.positions[a][2]-spec.home[2])<=1.25,
                returning=true),paused_ids)
        end
        if camp_calls
            # 暫定固定: negotiation_observation_learning=false (既定)。約束の発話は
            # 通常のthinking_ids確定より前なので、現在の睡眠/停止/集中/自宅待機を除外。
            # 後段で起きる人へこの先行発話を遡って見せず、取引処理の順序は変えない。
            # 将来は時刻付きの共通注意観測へ置換する。context/closureは保存stateに置かない。
            future_observation_context=if negotiation_observation_learning
                future_observer_ids=Tuple(a for a in IDS if !(a in paused_ids) && !(a in collapsed_ids) &&
                    !(a in capacity_sleep_ids) && !configured_sleep_gate_active(learning[a],now,clock.day_us) &&
                    !(focus_enabled && get(get(mb_maps[a],"task_focus",D()),"active",false)) &&
                    !(house_idle_enabled && get(get(mb_maps[a],"configured_house",D()),"mode",nothing)=="idle"))
                (;states=incidental_items,maps=mb_maps,yaw,attending=a->a in future_observer_ids,
                    illumination=visual_illumination,lighting=local_lighting,visual_obstacles=high)
            else
                nothing
            end
            configured_camp_trade_tick!(incidental_items,mb_maps,w,foods,guts,relations,now,camp_inside,
                a->configured_sleep_gate_active(learning[a],now,clock.day_us),
                a->tasting_pending(a) || ((haskey(pending,a) || configured_camp_trade_working(mb_maps[a])) && get(foods.progress,a,(0,0))[1]==0) || configured_house_obligation(states[a],incidental_items[a],relations===nothing ? nothing : relations[a],items,a,now;include_camp=false);
                kitchen_for=food_kitchen,processing_requests=camp_processing,items,open_terms=camp_open_terms,
                future_products=get(spec,:camp_future_products,false),observation_context=future_observation_context)
        end
        # 暫定固定会議は昼間の自宅待機だけを起こす。睡眠・未決作業・身体要求は優先。
        meeting_eligible=a->camp_inside(a) && !(a in paused_ids) && !(a in collapsed_ids) &&
                !(a in capacity_sleep_ids) && !configured_sleep_gate_active(learning[a],now,clock.day_us) &&
                !tasting_pending(a) && !configured_symbol_meeting_pending_busy(pending,a) && get(foods.progress,a,(0,0))[1]==0 &&
                !configured_camp_trade_working(mb_maps[a]) &&
                !configured_house_obligation(states[a],incidental_items[a],relations===nothing ? nothing : relations[a],items,a,now)
        meeting_participants=symbol_requested_enabled ? configured_symbol_requested_runtime_prepare!(
            processing_teacher,incidental_items,mb_maps,w,foods,now,clock.day_us;eligible=meeting_eligible,night_start_us=bounds[3]) :
            symbol_consensus_enabled ? configured_symbol_consensus_prepare!(
            processing_teacher,incidental_items,w,now,clock.day_us;eligible=meeting_eligible,night_start_us=bounds[3]) :
            symbol_peer_meeting_enabled ? configured_symbol_meeting_prepare!(
                incidental_items,mb_maps,w,foods,spec.home,now,clock.day_us;eligible=meeting_eligible) : ()
        # 暫定教示の共同注視。日程はconfigured_pathsに隔離し、睡眠や実行中作業は奪わない。
        social_training_frame=social_vocabulary_training ? configured_social_runtime_frame(
            processing_teacher,now,clock.day_us,get(spec,:social_vocabulary_training_days,SOCIAL_VOCABULARY_TRAINING_RULES.days),
            get(spec,:social_vocabulary_camp_name,"ひだまり");night_start_us=bounds[3]) : nothing
        social_training_eligible=a->camp_inside(a) && !(a in paused_ids) && !(a in collapsed_ids) &&
            !(a in capacity_sleep_ids) && !configured_sleep_gate_active(learning[a],now,clock.day_us) &&
            !configured_symbol_meeting_pending_busy(pending,a) &&
            !configured_social_runtime_working(foods,mb_maps[a],a) &&
            !configured_house_obligation(states[a],incidental_items[a],relations===nothing ? nothing : relations[a],items,a,now)
        # 受講目的と今の聴取可能性を分ける。作業/約束/睡眠は奪わず、
        # 拠点外に出ても保持した「習う」から既知教材へ接近できる。
        teaching_awake=a->!(a in paused_ids) && !(a in collapsed_ids) && !(a in capacity_sleep_ids) &&
            !configured_sleep_gate_active(learning[a],now,clock.day_us)
        teaching_available=a->teaching_awake(a) && !configured_symbol_meeting_pending_busy(pending,a) &&
            !configured_social_runtime_working(foods,mb_maps[a],a) &&
            !configured_house_obligation(states[a],incidental_items[a],relations===nothing ? nothing : relations[a],items,a,now)
        teaching_course_participants=social_teaching_course ? configured_teaching_runtime_prepare!(
            processing_teacher,incidental_items,w,social_training_frame,now;
            eligible=teaching_available,awake=teaching_awake,maps=mb_maps,night_start_us=bounds[3]) : Set{String}()
        social_training_participants=social_vocabulary_training ? configured_social_runtime_prepare!(
            incidental_items,w,processing_teacher,social_training_frame,now;eligible=social_training_eligible) : ()
        social_teaching_course && union!(social_training_participants,teaching_course_participants)
        # 交換実習の有限機会。既存の授業/作業/睡眠/援助は奪わず、本人宛ての
        # 実習offerだけを親の継続として扱う。実行・栄養更新は通常経路に一度だけ渡す。
        trade_training_available=a->teaching_awake(a) && !(a in social_training_participants) &&
            !configured_symbol_meeting_pending_busy(pending,a) &&
            !configured_social_runtime_working(foods,mb_maps[a],a) && !tasting_pending(a) &&
            !(processing_teaching && configured_processing_teaching_engaged(mb_maps[a])) &&
            get(states[a],"pending",nothing)===nothing &&
            !configured_camp_trade_busy(incidental_items[a]) &&
            get(get(incidental_items[a],"configured_work_wait",D()),"target",nothing)===nothing &&
            (relations===nothing || get(relations[a],"aid_delivery",nothing)===nothing)
        trade_training_frame=trade_success_training ? configured_trade_runtime_prepare!(
            processing_teacher,incidental_items,w,foods,stores,now;eligible=trade_training_available,
            orientation_end_us=bounds[1],night_start_us=bounds[3],items) :
            (participants=Set{String}(),added=0,supplies=Any[])
        trade_training_participants=trade_training_frame.participants
        replenished+=trade_training_frame.added
        append!(replenishments,trade_training_frame.supplies)
        # 暫定固定の二者予約。身体・睡眠・作業・授業を先に保護し、近接会話の
        # scan/restだけを通常executorへ渡す。意味理解/教示成功は予約では成立しない。
        facial_runtime_eligible=a->teaching_awake(a) &&
            !tasting_pending(a) && !configured_symbol_meeting_pending_busy(pending,a) &&
            !configured_social_runtime_working(foods,mb_maps[a],a) &&
            !(processing_teaching && configured_processing_teaching_engaged(mb_maps[a])) &&
            !(social_teaching_course && configured_teaching_parent_engaged(processing_teacher,mb_maps[a],a,now)) &&
            (relations===nothing || get(relations[a],"aid_delivery",nothing)===nothing)
        facial_runtime_participants=facial_communication_repair ? configured_facial_runtime_prepare!(
            incidental_items,w,yaw,now;eligible=facial_runtime_eligible,
            pair_available=(actor,peer)->configured_facial_runtime_pair_free(incidental_items[actor],peer,now;
                social=states[actor],items),
            occupied=union(Set(meeting_participants),Set(social_training_participants),trade_training_participants),
            visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting) : ()
        house_paused_ids=Set{String}();house_woken_ids=Set{String}()
        house_delivery_interrupts=isempty(house_stores) ? nothing : Set{String}()
        if house_idle_enabled
            for a in IDS
                house_state=configured_house_state!(mb_maps[a]);house=house_by_actor[a]
                if house_state["mode"]=="delivering" && w.inventory[a]==0
                    configured_house_transition!(house_state,"active","cargo_no_longer_held",now)
                end
                house_inside=hypot(w.positions[a][1]-house.x,w.positions[a][2]-house.z)<=house.radius
                house_notice=configured_social_notice(w,a,answered[a]) ||
                    (relations!==nothing && configured_identity_call_notice!(relations[a],now)!==nothing)
                uses_house_store=haskey(house_stores,a)
                house_pending=haskey(pending,a)
                house_busy=(one_day_tasting && configured_one_day_tasting_house_busy(mb_maps[a],now,clock.day_us,bounds[3];sleeping=a in capacity_sleep_ids || configured_sleep_gate_active(learning[a],now,clock.day_us))) ||
                    (!uses_house_store && house_pending) ||
                    configured_house_obligation(states[a],incidental_items===nothing ? nothing : incidental_items[a],relations===nothing ? nothing : relations[a],items,a,now;
                    include_camp=!configured_sleep_gate_active(learning[a],now,clock.day_us))
                house_busy|=processing_teaching && configured_processing_teaching_house_busy(mb_maps[a],now,clock.day_us,bounds[3];
                    sleeping=a in capacity_sleep_ids || configured_sleep_gate_active(learning[a],now,clock.day_us))
                house_busy|=a in meeting_participants
                house_busy|=a in social_training_participants
                house_busy|=a in trade_training_participants
                house_busy|=a in facial_runtime_participants
                # 暫定固定の近接危険センサー。通行人だけでは起こさない。
                house_sources=hazard_mode ? (dynamic_hazard_mode=="off" ? spec.hazards : dynamic_hazard_sources(hazard_world,sec+div(world_offset,1_000_000);patrol=dynamic_hazard_mode=="mixed")) : ()
                house_t=sec+div(world_offset,1_000_000)
                house_danger=any(h->h.start<=house_t<h.stop && hypot(w.positions[a][1]-(h.x+h.vx*(house_t-h.start)),w.positions[a][2]-(h.z+h.vz*(house_t-h.start)))<=TASK_ATTENTION.motion_range,house_sources)
                house_sleeping=configured_sleep_gate_active(learning[a],now,clock.day_us)
                # A pending step prevents sleep. For delivery, check it again
                # after outcome evaluation, keeping external interruptions.
                if uses_house_store && (house_notice || house_busy || house_danger || house_sleeping || house_state["mode"]=="idle")
                    push!(house_delivery_interrupts,a)
                end
                if configured_house_wake!(house_state,now,clock.day_us,body_demand(w.bodies[a]);inside=house_inside,notice=house_notice,busy=house_busy || house_pending,danger=house_danger,sleeping=house_sleeping)
                    push!(house_woken_ids,a)
                    house_sleeping && (learning[a]["sleep"]["external_gate"]["active"]=false)
                elseif house_state["mode"]=="idle" && house_inside && mod(now,clock.day_us)<bounds[3] && !(a in collapsed_ids)
                    push!(house_paused_ids,a)
                end
            end
        end
        sleeping_ids=get(spec,:sleep_external_gate,true) ? Tuple(a for a in IDS if !haskey(pending,a) && configured_sleep_gate_active(learning[a],now,clock.day_us)) : ()
        sleeping_ids=Tuple(a for a in IDS if a in sleeping_ids || a in capacity_sleep_ids)
        focus_phase=tick_time.phase
        focused_ids=String[]
        motion_objects=Any[]
        wildlife_motion_samples=wildlife_motion_objects(wildlife,wildlife_previous_positions)
        island_life!==nothing && island_life_motion!(wildlife_motion_samples,island_life,land,tick_time)
        if focus_enabled
            append!(motion_objects,wildlife_motion_samples)
            for b in IDS
                p=w.positions[b];prior=focus_positions[b]
                push!(motion_objects,(actor=b,x=p[1],z=p[2],vx=p[1]-prior[1],vz=p[2]-prior[2]))
            end
            sources=dynamic_hazard_mode=="off" ? spec.hazards : dynamic_hazard_sources(hazard_world,sec+div(world_offset,1_000_000);patrol=dynamic_hazard_mode=="mixed")
            for h in sources
                t=sec+div(world_offset,1_000_000)
                h.start<=t<h.stop || continue
                push!(motion_objects,(actor="",x=Float64(h.x+h.vx*(t-h.start)),z=Float64(h.z+h.vz*(t-h.start)),vx=Float64(h.vx),vz=Float64(h.vz)))
            end
        end
        for a in IDS
            fs=get!(task_focus_state,mb_maps[a],"task_focus")
            identity_call_notice=(get(spec,:configured_identity_calls,false) || get(spec,:meeting_name_calls,false)) && relations!==nothing ? configured_identity_call_notice!(relations[a],now) : nothing
            item_pending=incidental_items===nothing ? nothing : get(get(incidental_items[a],"social",D()),"pending",nothing)
            trade_notice=item_exchange_enabled ? task_trade_notice!(fs,items,w,a,now;pending_offer=item_pending===nothing ? nothing : item_pending["offer_id"]) : nothing
            notice=get(fs,"active",false) && focus_enabled ? task_motion_notice(w.positions[a],yaw[a],(o for o in motion_objects if o.actor!=a);occluders=w.obstacles,illumination=visual_illumination,lighting=local_lighting) : nothing
            task_focus_continue!(fs,w.bodies[a],w.positions[a],yaw[a],focus_phase,now,notice;
                pending_result=haskey(pending,a),
                wait_notice=trade_notice!==nothing ? trade_notice : identity_call_notice===nothing ? task_wait_notice(fs,w.inbox[a],now) : identity_call_notice,
                shield=get(spec,:task_interrupt_shield,true),
                need=notice===nothing ? 0. : food_anxiety(get(mb_maps[a],"food_security",nothing)),
                progress=notice===nothing ? 0. : configured_task_progress(foods,a,fs["plan"]["action"]),
                enabled=focus_enabled && !(a in meeting_participants) && !(a in social_training_participants) && !(a in trade_training_participants) && !(a in facial_runtime_participants) && !tasting_pending(a) && !(camp_calls && configured_camp_trade_busy(incidental_items[a])) && !(a in paused_ids) && !(a in house_paused_ids) && !(a in house_woken_ids) && !(a in sleeping_ids) && !(a in collapsed_ids)) && push!(focused_ids,a)
        end
        focus_positions=copy(w.positions)
        wildlife!==nothing && (wildlife_previous_positions=collect(zip(wildlife.animals.x,wildlife.animals.z)))
        thinking_ids=Tuple(a for a in IDS if !(a in paused_ids) && !(a in house_paused_ids) && !(a in sleeping_ids) && !(a in collapsed_ids) && !(a in focused_ids))
        if search_patch_enabled
            for a in IDS
                a in thinking_ids || mb_patch_pause!(mb_maps[a])
            end
        end
        # Only actors receiving this tick's external perception can learn from a
        # public negotiation gesture. This context is ephemeral and never saved.
        negotiation_observation_context=negotiation_observation_learning ?
            (;states=incidental_items,maps=mb_maps,yaw,attending=a->a in thinking_ids,
                illumination=visual_illumination,lighting=local_lighting,visual_obstacles=high) : nothing
        if get(spec,:food_aroma,false) && mb_simulation && foods!==nothing
            # One pre-action snapshot: later actors cannot smell earlier actors'
            # current-tick meals. Existing sleep/focus gates remain intact.
            aroma_sources=food_aroma_snapshot(observation_states,w.positions,foods.inventory,now)
            if processing_teaching
                teacher_aroma=configured_processing_teacher_aroma(processing_teacher,now)
                teacher_aroma!==nothing && push!(aroma_sources,teacher_aroma)
            end
            for a in thinking_ids
                food_aroma_observe!(mb_maps[a],a,w.positions[a],aroma_sources,now)
                processing_teaching && configured_processing_teaching_aroma_record!(mb_maps[a],a,aroma_sources,now)
            end
        elseif mb_simulation
            for a in thinking_ids
                haskey(mb_maps[a],"food_aroma") && empty!(mb_maps[a]["food_aroma"]["active"])
            end
        end

        # Both populations sense the pre-action world. Rabbit actions use this
        # frozen perception after human actions, before the common day boundary.
        wildlife!==nothing && LWGrazing.prepare!(wildlife,[w.positions[a] for a in IDS],sec;illumination=visual_illumination)
        (ground_wear || ground_perception) && advance_wear!(wear,wear_offset+now)
        local_windows=district_windows===nothing ? nothing :
            Dict(a=>district_window(district_windows,w.positions[a]) for a in thinking_ids)
        lateral_views=lateral_side!="off" || continuous_descent || ground_continuity || house_idle_enabled ? Dict(
            a=>lateral_obstacles(high_objects,w.positions[a],yaw[a],"ob:$now:$a";illumination=visual_illumination,
                lighting=local_lighting,circles=local_windows===nothing ? lateral_circles(high_objects) : local_windows[a].lateral)
            for a in thinking_ids) : nothing
        rho_baselines=D()
        if ground_perception
            for a in thinking_ids
                view=ground_appearance(w,a,yaw,wear,now;dry=dry,illumination=visual_illumination,lighting=local_lighting,
                    occluders=local_windows===nothing ? w.obstacles : local_windows[a].physical)
                patterns=ground_patterns(view)
                record_ground_patterns!(ground_views[a],view,patterns)
                ground_continuity && update_ground!(ground_models[a],view,get(ground_receipts,a,nothing),patterns)
                if ground_continuity && goal_arrival_enabled
                    # Consume odometry before this tick's home observation anchors the estimate.
                    rho_baselines[a]=rho_profile=="home-distance" ? home_distance_profile!(mb_maps[a]["home_distance"],get(ground_receipts,a,nothing)) : rho_profile
                    if get(spec,:rho_box_boundaries,false) && rho_profile!="off"
                        rho_baselines[a]=rho_box_profile(get(mb_maps[a],"home_distance",D()),get(ground_receipts,a,nothing);explicit_fine=rho_profile=="fine")
                    end
                end
                ground_continuity && !goal_arrival_enabled && update_structures!(ground_models[a]["structures"],(rho_profile=="off" ? local_structures(view,lateral_views[a]) : rho_map(view,lateral_views[a],rho_profile=="home-distance" ? home_distance_profile!(mb_maps[a]["home_distance"],get(ground_receipts,a,nothing)) : rho_profile)),get(ground_receipts,a,nothing))
            end
        end
        day=tick_time.participant_days;local_us=tick_time.local_us
        if tick_time.opens_day
            one_day_tasting && !processing_teaching && tick_time.first_day && (replenished+=configured_one_day_tasting_supply!(mb_maps,foods,stores,replenishments,now;shared_stores))
            processing_teaching && tick_time.first_day && (replenished+=configured_processing_teaching_supply!(foods,w,cargo,replenishments,now))
            get(spec,:configured_tasting_training,false) && configured_tasting_ready!(mb_maps,day,now)
            personal_supply=get(spec,:personal_food_supply,nothing)
            get(spec,:configured_tasting_training,false) && (personal_supply=configured_tasting_supply(personal_supply,day))
            replenished+=configured_personal_food_supply!(foods,stores,replenishments,personal_supply,day,now;shared_stores)
            push!(day_starts,physical())
            if tick_time.world_day>1
                day>0 && (learning=Dict(a=>sleeper(day) for a in IDS))
                if renewable_food && mod(tick_time.world_day-1,regrowth_days)==0
                    old_stock=foods===nothing ? nothing : copy(stock)
                    added=district ? district_replenish!(stock,spec.food,land,tick_time.world_day-1) :
                        food_season===nothing ? replenish_food!(stock,spec.food;capacity=regrowth_capacity) :
                        seasonal_replenish_food!(stock,spec.food,food_season,tick_time.world_day-1;capacity=regrowth_capacity)
                    replenished+=added
                    if foods!==nothing
                        for i in eachindex(stock);foods.added[foods.site_kinds[i]]+=stock[i]-old_stock[i];end
                    end
                    push!(replenishments,D("day"=>day,"us"=>now,"added"=>added))
                end
            end
        end
        # 暫定固定の初日展示。通常の認知対象だけが近接視認し、行動は上書きしない。
        if spoilage_teaching && tick_time.first_day
            for a in thinking_ids
                configured_food_spoilage_tick!(mb_maps[a],processing_teacher["food_spoilage_display"],
                    w,a,yaw,now;visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting)
            end
        end
        teaching_views=processing_teaching ? Dict{String,Any}() : nothing
        if processing_teaching && tick_time.first_day
            teaching_speech=alphabet_trade_language ? configured_alphabet_teacher_emit!(processing_teacher,now) : nothing
            for a in IDS
                if configured_processing_teaching_active(mb_maps[a]) && a in thinking_ids
                    teaching_packet=configured_processing_teacher_view(processing_teacher,w,a,yaw,now;visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting)
                    teaching_views[a]=teaching_packet
                    alphabet_trade_language && !symbol_mb_language && configured_alphabet_teacher_observe!(incidental_items[a],teaching_packet,
                        teaching_speech,w,a,now)
                    configured_processing_teaching_observe!(mb_maps[a],teaching_packet,now;
                        finished=processing_teacher["status"] in ("complete","interrupted"))
                    # 暫定固定: the same visible teaching frame can refer to the
                    # learner's own newly observed transformation, never a teacher MB.
                    symbol_mb_language && configured_alphabet_teacher_observe!(incidental_items[a],teaching_packet,
                        teaching_speech,w,a,now;map=mb_maps[a])
                    replenished+=configured_processing_teaching_taste_supply!(mb_maps[a],foods,w,cargo,replenishments,processing_teacher,a,now)
                end
                if !configured_processing_teaching_engaged(mb_maps[a]) && !mb_maps[a]["processing_teaching"]["tasting_supplied"]
                    replenished+=configured_one_day_tasting_supply!(Dict(a=>mb_maps[a]),foods,stores,replenishments,now;shared_stores)
                    mb_maps[a]["processing_teaching"]["tasting_supplied"]=true
                end
            end
        end
        phase=tick_time.phase
        guide_frame=guided_course && tick_time.first_day ?
            configured_camp_guide_tick!(processing_teacher,mb_maps,observation_states,w,spec,base_resistance_at,
                thinking_ids,now,phase=="night" || tick_time.local_us>=clock.quiet_night_us;
                illumination=visual_illumination,lighting=local_lighting) : nothing
        if guided_course && tick_time.first_day && island_life!==nothing && island_life.progress!==nothing
            guide_log=processing_teacher["camp_guide"]
            if now==guide_log["departed_us"] || now==guide_log["ended_us"]
                island_life.progress("guide_"*guide_log["phase"],tick_time.world_us)
            end
        end
        if food_body
            for a in (thinking_ids...,focused_ids...)
                physical_body_demand=guts!==nothing && guts[a].macro_body!==nothing ?
                    RDLBody.Macronutrients.body_signals(guts[a].macro_body.body,RDLBody.MACRO_PARAMETERS).body_demand : nothing
                hunger_update!(hunger[a],a,now,body_energy(w.bodies[a]);continuous=get(spec,:hunger_forecast,true),body_demand=physical_body_demand)
                selection_trails && resolve_trail!(trails[a],a,body_energy(w.bodies[a]),"ob:$now:$a",now)
                bundle_credit && resolve_bundle_credit!(bundles[a],hunger[a])
            end
        end
        if dynamic_hazard_mode!="off"
            advance_hazards!(hazard_world,world_offset+now,w.positions,w.obstacles;patrol=dynamic_hazard_mode=="mixed")
        end
        hazard_sources=dynamic_hazard_mode=="off" ? spec.hazards : dynamic_hazard_sources(hazard_world,sec+div(world_offset,1_000_000);patrol=dynamic_hazard_mode=="mixed")
        if orientation
            for a in thinking_ids;observe_sky!(sky[a],sky_sample(a,"ob:$now:$a",now,yaw[a],clock));end
        end
        obs=Dict(a=>observe(w,a) for a in thinking_ids)
        if wildlife!==nothing || island_life!==nothing
            for a in thinking_ids
                wildlife_observed_features=wildlife_view(w.positions[a],yaw[a],wildlife_motion_samples;occluders=w.obstacles,illumination=visual_illumination,lighting=local_lighting)
                obs[a]["wildlife"]=wildlife_observed_features
                wildlife_focus_state=mb_maps[a]["task_focus"]
                wildlife_focus_state["wildlife_visible_ticks"]=get(wildlife_focus_state,"wildlife_visible_ticks",0)+!isempty(wildlife_observed_features)
                wildlife_focus_state["last_wildlife_view"]=D("us"=>now,"features"=>wildlife_observed_features)
                # Inspection evidence, not an instruction to flee or continue fishing.
            end
        end
        if scene_items_enabled
            item_expire!(items,now)
            for a in thinking_ids
                obs[a]["items"]=item_attention_enabled ? D("notices"=>items["notices"][a]) :
                    item_visible(items,w,spec.home,a,yaw[a],now;visual_obstacles=high,open_stores,foods=shared_stores ? nothing : foods,illumination=visual_illumination,lighting=local_lighting)
                item_exchange_enabled && incidental_items!==nothing && item_social_observe!(incidental_items[a],obs[a]["items"];
                    relation=relations===nothing ? nothing : relations[a])
            end
        end
        moves=Dict(a=>movement_observation(w,a,yaw,food,stock;food_points,resistance_at=resistance_at,run_resistance_at=base_resistance_at,running=running,
            visual_obstacles=local_windows===nothing ? high : local_windows[a].high,
            physical_obstacles=local_windows===nothing ? w.obstacles : local_windows[a].physical,
            illumination=visual_illumination,lighting=local_lighting,known_food_sites=daily_delivery_enabled ? mb_maps[a]["daily_plan"]["known_sites"] :
                acquisition_enabled ? food_sighting_refs(mb_maps[a]) : ()) for a in thinking_ids)
        fishing_enabled && foreach(a->fishing_observation!(foods,a,moves[a]["visible"]),thinking_ids)
        if foods!==nothing && ((relations!==nothing && !shared_stores) || provision_enabled)
            for a in thinking_ids
                security=food_security_for!(mb_simulation ? mb_maps[a] : nothing,relations===nothing ? nothing : relations[a])
                visible=moves[a]["visible"]
                food_security_update!(security,mb_simulation ? mb_maps[a] : nothing,w.bodies[a],guts===nothing ? nothing : guts[a],
                    shared_stores ? foods.shared : foods.personal[a],foods.inventory[a],metabolism[a],now,clock.day_us;target=isempty(visible) ? nothing : first(visible))
            end
        end
        expressions=relations===nothing ? nothing : Dict(a=>configured_expression(w.bodies[a];anxiety=food_anxiety(food_security(relations[a]))) for a in IDS)
        social_views=relations===nothing ? nothing : Dict(a=>social_sight(w,a,yaw[a],now;visual_obstacles=high,expressions,rho=get(rho_baselines,a,"coarse"),attention=social_attention(relations[a],now),activities=observed_work_wait ? previous : nothing,food_work=observed_work_wait ? foods : nothing,sleeping=sleeping_ids,illumination=visual_illumination,lighting=local_lighting) for a in thinking_ids)
        if incidental_items!==nothing
            for a in thinking_ids
                trade_observed_sleep!(incidental_items[a],social_views===nothing ? nothing : get(social_views,a,nothing))
            end
        end
        incidental_items!==nothing && foreach(state->(state["observed_processing_wait"]=observed_work_wait),values(incidental_items))
        if observed_work_wait && incidental_items!==nothing && social_views!==nothing
            for a in thinking_ids
                incidental_items[a]["observed_processing_wait"]=true
                peer_work_observe!(incidental_items[a],social_views[a],now)
            end
        end
        relations!==nothing && foreach(a->social_relations_observe!(relations[a],obs[a],now),thinking_ids)
        relations!==nothing && foreach(a->(relations[a]["social_view"]=social_views[a]),thinking_ids)
        if relations!==nothing && get(spec,:peer_identity_roster,nothing)!==nothing
            foreach(a->peer_identity_observe!(relations[a],social_views[a],w,a,yaw,spec.peer_identity_roster,now),thinking_ids)
        end
        # Trade observation is owned by the mixed item/food channel.

        homes=Dict{String,Any}(a=>home_observation(w,a,yaw,spec.home;visual_obstacles=high,range=skyline_mode=="off" ? 60 : 6,illumination=visual_illumination,lighting=local_lighting) for a in thinking_ids)
        sections=harvest_sleep ? Dict(a=>harvest_section(moves[a],"ob:$now:$a",now) for a in thinking_ids) : nothing
        if harvest_sleep
            for a in thinking_ids
                harvest_observe!(harvest[a],sections[a])
                if haskey(harvest_pending,a)
                    t=pop!(harvest_pending,a)
                    model_relearn && replacement_result!(harvest[a],a,t.op,t.before,t.status,t.executed,sections[a];
                        pose=t.position==w.positions[a] && t.yaw==yaw[a])
                    harvest_result!(harvest[a],a,t.op,t.before,t.status,t.executed,sections[a])
                    if model_review
                        review_harvest!(harvest[a],a,t.op,t.prediction,t.before,t.status,t.executed,sections[a];
                            pose=t.position==w.positions[a] && t.yaw==yaw[a])
                    end
                end
                prediction=harvest_predict(harvest[a],sections[a])
                harvest[a]["prediction_counts"][prediction["status"]]+=1
                if prediction["status"]=="known"
                    bymodel=get!(harvest[a],"prediction_by_model",D());ref=prediction["model_ref"]
                    bymodel[ref]=get(bymodel,ref,0)+1
                end
                if prediction["status"]=="known" && harvest[a]["first_known"]===nothing
                    harvest[a]["first_known"]=merge(prediction,D("capture_us"=>now))
                end
            end
        end
        # After dawn production, or after the last fruit was picked. No live
        # stock reference is retained in a visual feature or an actor's MB.
        if seasonal_trees && (tick_time.opens_day || refresh_crowns)
            tree_season=island_tree_season(land,island_life,tick_time,stock)
            landmark_objects=prepare_landmark_objects(visual_objects,tree_resources;tree_season)
            refresh_crowns=false
        end
        # Carried emitters follow the observed body; stored objects are hidden.
        current_landmarks=landmark_routes && scene_items_enabled ? vcat(landmark_objects,item_light_objects(items,w)) : landmark_objects
        # Only share geometry when both observations use the very same scene.
        # Each fan still checks its own range, lighting and ray directions.
        static_windows=local_windows!==nothing && current_landmarks===landmark_objects
        shared_shapes=if static_windows && landmark_routes
            Dict(a=>local_windows[a].shapes for a in thinking_ids)
        elseif configured_camp_landmark && current_landmarks===landmark_objects
            Dict(a=>landmark_shape_candidates(current_landmarks,w.positions[a]) for a in thinking_ids)
        end
        landmarks=landmark_routes ? Dict(a=>landmark_fan(current_landmarks,w.positions[a],yaw[a],"ob:$now:$a";
            night=phase=="night",all_colors=general_landmarks,illumination=visual_illumination,
            lighting=local_lighting,rho=get(rho_baselines,a,"coarse"),
            shapes=shared_shapes===nothing ? nothing : shared_shapes[a],
            light_index=static_windows ? district_windows.lights : nothing) for a in thinking_ids) : nothing
        skyline_views=skyline_mode=="off" ? nothing : Dict(a=>(!get(spec,:predictive_skyline,false) ? skyline_fan(skyline_objects,w.positions[a],yaw[a],"ob:$now:$a";subrays=skyline_mode=="subrays",illumination=visual_illumination,lighting=local_lighting) : interval_skyline!(() -> skyline_fan(skyline_objects,w.positions[a],yaw[a],"ob:$now:$a";subrays=skyline_mode=="subrays",illumination=visual_illumination,lighting=local_lighting),skyline_states[a],get(ground_receipts,a,nothing),now,"ob:$now:$a";skyline_schedule_inputs(mb_maps[a],landmarks===nothing ? nothing : landmarks[a],moves[a],homes[a])...,fine=get(rho_baselines,a,"fine")=="fine",enabled=true,illumination=visual_illumination,lighting=local_lighting)) for a in thinking_ids)
        if skyline_views!==nothing
            for a in thinking_ids;record_skyline!(skyline_states[a],skyline_views[a]);end
        end
        climbs=climbing ? Dict(a=>[climb_sample(w,a,yaw[a],i,low,high,base_resistance_at) for i in 0:4] for a in thinking_ids) : nothing
        # Safety and learning share the same current, actor-local observation.
        hazard_views=(hazard_mode || general_sleep || selection_trails) ? Dict(a=>hazard_observation(w,a,yaw,hazard_mode ? hazard_sources : Any[],sec+div(world_offset,1_000_000);visual_obstacles=high,safe_home=camp_safe_zone ? spec.home : nothing,illumination=visual_illumination,lighting=local_lighting) for a in thinking_ids) : nothing
        contexts=general_sleep ? Dict(a=>sleep_context(moves[a],hazard_views[a];climbs=climbs===nothing ? nothing : climbs[a]) for a in thinking_ids) : nothing
        bundle_contexts=(experience_bundles || selection_trails) ? Dict(a=>bundle_context(w.inventory[a],w.bodies[a],moves[a],hazard_views[a]) for a in thinking_ids) : nothing
        # Every actor plans from observations acquired before any actor acts.
        plans=D()
        for a in focused_ids
            fs=mb_maps[a]["task_focus"];plans[a]=copy(fs["plan"]);homes[a]=fs["home"]
            selection_trails && (plans[a]["trail_parent"]=(energy=body_energy(w.bodies[a]),H=hunger[a]["H"]))
        end
        trade_workers=trade_work_wait ? configured_trade_workers(previous;sleeping=sleeping_ids,processing=!camp_calls) : ()
        if trade_work_wait
            for a in IDS
                q=get(incidental_items[a],"configured_work_wait",nothing)
                q===nothing && continue
                target=q["target"];target===nothing && continue
                if q["day"]!=day || phase in ("night","orientation") || !item_trade_contact(w,spec.home,a,target)
                    configured_trade_wait_poll!(incidental_items[a],trade_workers,String[],now,clock.day_us;eligible=false)
                end
            end
        end
        for a in thinking_ids
            integrate(a,now,obs[a]);o=obs[a];plan=nothing;home=homes[a]
            rho_profile=="home-distance" && observe_home_distance!(mb_maps[a]["home_distance"],home)
            at_home=home!==nothing && home["distance"]<=1.25
            # Only the current trade may use a remembered hearth. Keep the
            # ordinary home evidence (learning, sleep, storage) unchanged.
            trade_at_home=camp_calls && configured_camp_trade_busy(incidental_items[a]) ?
                camp_trade_place!(incidental_items[a],home) : at_home
            # Seeing the camp is still evidence of return, not access to a
            # private room. Keep the two places separate for food and routes.
            house_store=haskey(house_stores,a)
            at_store=food_store_access(house_stores,a,w.positions[a],at_home)
            # Explicit tool lesson: observe the real object and own inventory;
            # unseen ownership is never obtained from the world dictionary.
            tool_view=fishing_rod_item_id===nothing ? nothing : item_visible(items,w,spec.home,a,yaw[a],now;
                visual_obstacles=high,open_stores=false,foods,illumination=visual_illumination,lighting=local_lighting)
            configured_fishing_tool_observe!(mb_maps[a],tool_view,now;at_home)
            tool_blocked=configured_fishing_tool_blocked(mb_maps[a])
            fishing_lesson_active=fishing_training && configured_fishing_training_active(mb_maps[a]["fishing_training"]) && !tool_blocked
            get(spec,:store_odor,false) && mb_simulation && store_odor_observe!(mb_maps[a],store_odor_signal(foods,w.positions[a],spec.home;house_stores),now)
            foods!==nothing && mb_simulation && food_condition_observe!(mb_maps[a],foods.inventory[a],shared_stores ? foods.shared : foods.personal[a],at_store,now,clock.day_us;foods,actor=a,shared_stores)
            search_receipt=mb_simulation ? mb_maps[a]["receipt"] : nothing
            mb_simulation && mb_observe!(mb_maps[a],landmarks[a],now;home=at_home,food=any(f->f["distance"]<=1.25,moves[a]["visible"]))
            if mb_simulation && tree_resources !== nothing && any(f->haskey(f,"tree_view"),landmarks[a]["features"])
                mb_maps[a]["tree_visible_ticks"]=get(mb_maps[a],"tree_visible_ticks",0)+1
            end
            social_vocabulary_training && !social_teaching_course && configured_social_runtime_observe!(incidental_items[a],mb_maps[a],w,
                processing_teacher,social_training_frame,yaw[a],now;participating=a in social_training_participants,
                camp_inside=camp_inside(a),visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting)
            mb_simulation && mb_search_resistance_observe!(mb_maps[a],moves[a],landmarks[a],search_receipt,now;rho=get(rho_baselines,a,rho_profile))
            cue_result=basic_loop && mb_simulation && haskey(pending,a) ?
                cue_observation(mb_maps[a],pending[a],landmarks[a],home,get(rho_baselines,a,rho_profile),now) : nothing
            observing=configured_observation_enabled && tick_time.first_day
            visible_approach=visible_approach_enabled && !observing && !fishing_lesson_active &&
                !(a in trade_training_participants) && !(a in facial_runtime_participants) &&
                !(social_teaching_course && configured_teaching_parent_engaged(processing_teacher,mb_maps[a],a,now))
            food_targets=acorn_quest ? configured_acorn_quest_food_targets(mb_maps[a]["training_quest"],moves[a]["visible"]) : moves[a]["visible"]
            food_preview=nothing
            food_estimate=nothing
            if acquisition_enabled && !fishing_lesson_active
                # The first observation can precede the first motion receipt.
                ground_continuity && !isempty(food_targets) && mb_search_resistance_enabled(mb_maps[a]) &&
                    mb_search_frontier!(mb_search_resistance_state!(mb_maps[a]))
                cast=foods===nothing ? nothing : get(get(foods.game.fishing,a,D()),"active",nothing)
                committed=cast!==nothing && cast["last_us"]+1_000_000==now ? cast["site"]-1 : nothing
                food_rho=get(rho_baselines,a,rho_profile)
                food_rho=="home-distance" && (food_rho=mb_maps[a]["home_distance"]["profile"])
                if goal_arrival_enabled && !get(spec,:rho_box_boundaries,false)
                    food_rho=goal_arrival_rho(mb_maps[a]["goal_arrival"]["food"],food_rho)
                end
                food_preview=acquisition_preview!(mb_maps[a],food_targets,loops[a]["food"],now;home=home,anxiety=food_anxiety(get(mb_maps[a],"food_security",nothing)),committed_ref=committed,rho=food_rho,visible_approach,
                    body=w.bodies[a],gut=guts===nothing ? nothing : guts[a],own_stock=foods===nothing ? nothing : shared_stores ? foods.shared : foods.personal[a],held=foods===nothing ? () : foods.inventory[a],fishing_available=!tool_blocked)
                food_estimate=food_preview.estimate
            end
            camp_view=configured_camp_landmark ? configured_camp_landmark_view(landmark_objects,w.positions[a],yaw[a];
                night=phase=="night",lighting=local_lighting,
                shapes=local_windows!==nothing ? local_windows[a].shapes : shared_shapes===nothing ? nothing : shared_shapes[a],
                light_index=district_windows===nothing ? nothing : district_windows.lights) : nothing
            configured_camp_landmark && configured_camp_landmark_observe!(observation_states[a]["camp_landmark"],camp_view,home,observing,now)
            if configured_camp_experience
                observing && mb_place_collect!(mb_maps[a]["place_mb"],mb_maps[a],now)
                mb_place_recall!(mb_maps[a]["place_mb"],camp_view,get(ground_receipts,a,nothing),at_home)
            end
            approach_ref=nothing
            if goal_arrival_enabled
                for g in ("home","food")
                    goal_arrival_advance!(mb_maps[a]["goal_arrival"][g],get(ground_receipts,a,nothing))
                end
                hs=mb_maps[a]["goal_arrival"]["home"]
                confidence=home!==nothing ? 1. : configured_camp_experience ? goal_arrival_camp_match(mb_maps[a]["place_mb"],mb_maps[a]["current"]) : 0.
                hypothesis=home!==nothing ? home : confidence>=.75 ? mb_maps[a]["place_mb"]["estimate"] : nothing
                goal_arrival_update!(hs,hypothesis,"home",confidence,now;completed=at_home)
                # A sighting can change the parent's estimate. Do not start an
                # arrival attempt at this site before the child actually chooses.
                if visible_approach && food_preview!==nothing && !isempty(food_preview.targets) &&
                        mb_maps[a]["goal_arrival"]["food"]["cooldown"]==0
                    prospect=first(food_preview.targets)
                    configured_food_observation(prospect) && (approach_ref=prospect["ref"])
                end
            end
            returning=observing ? false : configured_returning!(purposes[a],phase,w.inventory[a],at_home,now)
            replenishing=false;food_worried=relations!==nothing && food_anxiety(food_security(relations[a]))>0
            if get(spec,:hunger_forecast,true)
                mb_maps[a]["hunger_forecast"]=hunger[a]
                at_store && hunger_home_observe!(hunger[a],shared_stores ? shared : stores[a],now)
                # Legacy latch is not a purpose selector on the forecast path.
                configured_body_states[a]["replenishing"]=false
            end
            forecast_request_ready=relations!==nothing && food_request_ready(food_security(relations[a]),now)
            if body_purpose && !get(spec,:hunger_forecast,true)
                parent_choice=configured_body_purpose!(configured_body_states[a],hunger[a],body_energy(w.bodies[a]),returning,at_store,
                    at_store ? (shared_stores ? shared : stores[a]) : 0,now)
                returning=parent_choice.returning;replenishing=parent_choice.replenishing
            end
            configured_overrides=configured_body_overrides(replenishing,states[a]["pending"]!==nothing)
            if embedded_rest_enabled && !observing && !capacity_enabled
                returning=embedded_rest_request!(mb_maps[a]["embedded_rest"],w.bodies[a].strain,body_energy(w.bodies[a]),
                    hunger[a]["intensity"],replenishing,returning,now,clock.day_us,loops[a]["home"].rng)
            end
            food_hungry=food_body ? hunger_select(hunger[a]) : body_demand(w.bodies[a])>0
            mb_simulation && mb_plan_context!(mb_maps[a],now,clock.day_us,body_energy(w.bodies[a]),metabolism[a])
            predictability_enabled && predictability_perceive!(mb_maps[a],home,at_home,phase,now,clock.day_us,clock.phase_boundaries_us[3])
            edible_on_hand=foods===nothing ? w.inventory[a]>0 : food_has_edible(foods,a)
            configured_action=food_desire ? nothing : foods===nothing ? configured_body_action(replenishing,w.inventory[a],guts===nothing || can_ingest(guts[a]),
                at_store,at_store ? (shared_stores ? shared : stores[a]) : 0) :
                configured_food_preparation(foods,a,food_hungry,guts===nothing || can_ingest(guts[a]),
                    at_home || at_store,at_store ? (shared_stores ? shared : stores[a]) : 0;
                    processing_feasible=food_processing_enabled && step(w.bodies[a],"process_food",w.inventory[a])[2]=="worked",
                    processing_enabled=food_processing_enabled && any(k->food_facility_for(facilities,w.positions[a],k)!==nothing,foods.inventory[a]))
            provision_stay=false
            if daily_delivery_enabled && !observing && !(a in trade_training_participants) && !(a in facial_runtime_participants) && !(social_teaching_course && configured_teaching_parent_engaged(processing_teacher,mb_maps[a],a,now)) && !fishing_lesson_active && (!acorn_quest || configured_acorn_quest_released(mb_maps[a]["training_quest"],now,clock.day_us))
                if provision_enabled && phase=="night" && at_home
                    returning=true # Existing night rest, do not start a new day goal while asleep.
                else
                    provision_stay=provision_enabled && food_provision_stay!(mb_maps[a],get(mb_maps[a],"food_security",nothing),at_home,now,clock.day_us;food_estimate)
                    intake_context=harvest_intake_enabled && w.inventory[a]>0 && !at_home ?
                        (held=foods.inventory[a],targets=food_preview===nothing ? food_targets : food_preview.targets,estimate=food_estimate,body=w.bodies[a],
                         gut=guts===nothing ? nothing : guts[a],processing=food_processing_enabled) : nothing
                    returning=provision_stay ? true : mb_daily_request!(mb_maps[a],moves[a],home,at_home,w.inventory[a],
                        body_energy(w.bodies[a]),w.bodies[a].strain,now,clock.day_us;replenishing=replenishing,return_hint=returning,intake_context,approach_ref,estimate=food_estimate)
                end
            end
            # Forecast shortage can redirect the purpose before hunger, never force a meal.
            if food_worried && !provision_enabled && basic_loop && !observing && !(phase in ("night","orientation"))
                pressure=food_anxiety(food_security(relations[a]))
                probabilities=method_distribution(loops[a]["food"],Any[D("method"=>"security_explore","priority"=>log(pressure)),D("method"=>"security_continue","priority"=>0.)])
                rand(loops[a]["food"].rng)<probabilities[1] && (returning=false)
            end
            # Compare only while the current purpose still permits gathering.
            # A general shortage redirect cannot redraw the same intake decision.
            if harvest_intake_enabled && !daily_delivery_enabled && !observing && !fishing_lesson_active && !returning
                returning=harvest_intake_request!(mb_maps[a],foods.inventory[a],food_preview.targets,
                    w.bodies[a],guts===nothing ? nothing : guts[a],home,now,clock.day_us;
                    processing=food_processing_enabled,estimate=food_estimate)
            end
            if acorn_quest && !observing && !(quest_release && configured_acorn_quest_released(mb_maps[a]["training_quest"],now,clock.day_us))
                quest_return=configured_acorn_quest_request!(mb_maps[a]["training_quest"],
                    observation_states[a]["completed"] && observation_states[a]["camp_landmark"]["tour_completed"] && mb_maps[a]["place_mb"]["complete"],
                    now,clock.day_us,at_home,moves[a]["visible"])
                quest_return!==nothing && (returning=quest_return)
            end
            if fishing_lesson_active
                returning=configured_fishing_training_returning(mb_maps[a]["fishing_training"])
                food_targets=configured_fishing_training_targets(moves[a]["visible"])
            end
            # Recipe constraints govern processing, not the current parent purpose.
            post_return_meal && configured_return_meal_hold(mb_maps[a],now,clock.day_us) && (returning=true)
            capacity_mode="active"
            if capacity_enabled && !observing && !fishing_lesson_active
                capacity_mode=configured_capacity_request!(mb_maps[a],w.bodies[a],home,at_home,w.inventory[a],now,loops[a]["home"])
                capacity_mode in ("home","rest_home") && (returning=true)
            end
            # Carrying raw food must not override energy-maintenance selection.
            if experience_bundles && !(a in focused_ids)
                form_bundle!(bundles[a],hunger[a],now)
                wake_bundles!(bundles[a],bundle_contexts[a],phase)
            end
            if basic_loop && haskey(pending,a)
                t=pop!(pending,a);s=loops[a][t.family]
                # Settle the previous step against the observation of its own
                # target, not the next estimate or an unrelated visible meal.
                receipt_food=t.family=="food" && food_preview!==nothing && t.ref!==nothing ?
                    acquisition_visible(food_targets,t.ref) : food_targets
                target=t.family=="home" ? home : isempty(receipt_food) ? nothing : first(receipt_food)
                same=target!==nothing && (t.family=="home" || t.ref===nothing || target["ref"]==t.ref)
                value=t.question=="social_contact" ? social_approach_evidence(D("social_peer"=>t.social_peer,"social_actor"=>a,"social_capture_us"=>t.social_capture_us),social_views[a]) : t.question=="ground_extension" ? ground_extension_result(ground_models[a],s.trial.method,t.status,t.moved) : t.question=="movement_progress" ? t.status=="performed" && t.moved : t.question=="rested" ? t.status=="performed" : t.question=="load_reduced" ? t.status=="dropped" : t.question=="recovered" ? t.status=="recovered" : t.question=="landmark_progress" ? t.status=="performed" : t.question=="acquired" ? t.status=="picked_up" : t.question=="home_confirmed" ? at_home && t.status=="performed" : t.question=="target_observed" ? target!==nothing :
                    same && t.distance!==nothing ? target["distance"]<t.distance : nothing
                if t.question=="social_contact"
                    value===true && (relations[a]["approach"]["contacts"]+=1)
                end
                # No move/turn result is credited as acquired food or confirmed home.
                goal=t.family=="home" ? at_home : t.status in ("picked_up","recovered")
                if reposition && t.phase==phase
                    search_review_result!(reposition_states[a],t.family,s.trial.method,target!==nothing,t.status=="performed")
                end
                mb_parent_H=s.H
                child_increment=mb_simulation ? mb_route_H_increment!(mb_maps[a],t.family,t.source,goal,now) : nothing
                forecast_increment=mb_simulation ? mb_parent_H_increment!(mb_maps[a],t.family,t.source,goal,now;
                    child_increment=s.h_mode==:forecast_difference || child_increment===nothing ? 0 : child_increment) : nothing
                s.h_mode==:legacy && forecast_increment===nothing && (forecast_increment=child_increment)
                t.question=="social_contact" && forecast_increment===nothing && (forecast_increment=0.)
                completion_reward=mb_simulation ? mb_parent_reward(mb_maps[a],t.family,t.source,now) : nothing
                mb_simulation && s.h_mode==:forecast_difference && (completion_reward=mb_parent_efficiency_reward(mb_maps[a],t.family,t.source,now))
                goal_release=mb_simulation && s.h_mode==:forecast_difference ? mb_parent_release(mb_maps[a],t.family,t.source,now) : nothing
                method_evidence=forecast_method_evidence(forecast_increment,goal,t.phase==phase,value)
                movement_forecast=get(t,:movement_forecast,nothing)
                movement_evidence=navigation_forecast_result(movement_forecast,home,moves[a]["visible"];sensitivity=mb_maps[a]["sensitivity"]["delay"])
                navigation_forecast_record!(mb_maps[a],movement_forecast,movement_evidence)
                if cue_result!==nothing
                    check(s.trial.method==cue_result.method && movement_forecast===nothing,"cue_trial_binding")
                    movement_evidence=cue_result.evidence
                end
                accepted_result=resolve_method!(s,t.source,method_evidence,forecast_increment!==nothing ? goal : (t.phase==phase || goal ? goal : nothing);
                    creditable=t.phase==phase && t.status=="performed" && (t.moved || value===true),
                    goal_H_increment=forecast_increment===nothing ? 1 : forecast_increment,completion_reward=completion_reward,
                    goal_forecast=forecast_increment===nothing ? nothing : (forecast_increment,0.),method_forecast=movement_evidence,goal_release=goal_release)
                accepted_result && cue_result!==nothing && record_cue_observation!(s,cue_result)
                s.h_mode==:forecast_difference && (completion_reward=goal ? last(s.events).reward : nothing)
                mb_simulation && mb_route_goal!(mb_maps[a],t.family,t.source,goal,mb_parent_H,s.H,now;completion_reward=completion_reward)
                mb_chunks && mb_goal_result!(mb_maps[a],t.family,t.source,goal,mb_parent_H,s.H,now;completion_reward=completion_reward)
            end
            messages=[m for m in reverse(o["messages"]) if !(m["id"] in answered[a]) && m["kind"] in ("request","warn","reach")]
            aid_delivery_kinds=foods===nothing ? fill(meal_kind,w.inventory[a]) : foods.inventory[a]
            if hazard_mode
                hazard_view=hazard_views[a]
                plan=continuous_safety ? safety_methods!(safety[a],safety_loops[a],hazard_view,moves[a],"op:$now:$a";running=running,home=camp_safe_zone ? home : nothing) : safety_plan!(safety[a],hazard_view,moves[a];running=running)
            end
            if plan!==nothing
                # Safety has authority before social, food and night priorities.
            elseif trade_success_training && capacity_mode=="active" && a in trade_training_participants &&
                    (trade_lesson=configured_trade_runtime_plan!(processing_teacher,incidental_items,items,foods,
                        w,stores,spec.home,yaw[a],a,now,moves[a]["energy"]["rows"];
                        map=mb_maps[a],gut=guts===nothing ? nothing : guts[a],kitchen=food_kitchen(a),
                        relation=relations===nothing ? nothing : relations[a],visual_obstacles=high,
                        illumination=visual_illumination,lighting=local_lighting))!==nothing
                plan=trade_lesson
            elseif social_teaching_course && capacity_mode=="active" &&
                    (teaching_lesson=configured_teaching_runtime_plan(processing_teacher,a,now;
                        map=mb_maps[a],w,yaw=yaw[a],rows=moves[a]["energy"]["rows"],frame=social_training_frame))!==nothing
                plan=teaching_lesson
            elseif a in facial_runtime_participants && capacity_mode=="active" &&
                    (facial_runtime_plan=configured_facial_runtime_plan(incidental_items[a],now))!==nothing
                plan=facial_runtime_plan
            elseif social_vocabulary_training && capacity_mode=="active" && !food_hungry &&
                    (social_lesson=configured_social_runtime_plan!(incidental_items[a],w,processing_teacher,
                        social_training_frame,yaw[a],now;participating=a in social_training_participants))!==nothing
                plan=social_lesson
            elseif processing_teaching && phase!="night" && !(capacity_mode in ("sleep_then_home","sleep_here")) && (processing_lesson=configured_processing_teaching_plan!(mb_maps[a],loops[a]["observed_processing"],foods,a,get(teaching_views,a,nothing),w.positions[a],yaw[a],processing_teacher["position"],now;gut=guts===nothing ? nothing : guts[a],energy=body_energy(w.bodies[a]),can_eat=guts===nothing || can_ingest(guts[a]),rest_value=capacity_enabled ? configured_body_appraisal(w.bodies[a].activity_capacity) : 0.))!==nothing
                configured_processing_teaching_displace_meal!(mb_maps[a],now)
                plan=processing_lesson
            elseif guide_frame===nothing && one_day_tasting && (!processing_teaching || !configured_processing_teaching_engaged(mb_maps[a])) && phase!="night" && !(capacity_mode in ("sleep_then_home","sleep_here")) && (taste_lesson=configured_one_day_tasting_plan(mb_maps[a],foods,a,guts===nothing || can_ingest(guts[a]),at_home,now))!==nothing
                plan=taste_lesson
            elseif camp_calls && item_exchange_enabled && !observing && trade_at_home && !(a in sleeping_ids) && (processing_reply=configured_processing_reply(incidental_items[a],items,w,foods,spec.home,a,yaw[a],now;
                    map=mb_maps[a],gut=guts===nothing ? nothing : guts[a],kitchen=food_kitchen(a),relation=relations===nothing ? nothing : relations[a],visual_obstacles=high,open_stores,illumination=visual_illumination,lighting=local_lighting))!==nothing
                plan=processing_reply
            elseif get(spec,:configured_tasting_training,false) && (taste_lesson=configured_tasting_plan(mb_maps[a],foods,a,guts===nothing || can_ingest(guts[a]),at_home,day))!==nothing
                plan=taste_lesson
            elseif (aid_delivery_plan=aid_response_continue!(relations===nothing ? nothing : relations[a],aid_delivery_kinds,o["others"],now))!==nothing
                plan=aid_delivery_plan
            elseif fishing_lesson_active && (fish_lesson=configured_fishing_training_plan(mb_maps[a]["fishing_training"],foods.inventory[a],at_home,guts===nothing || can_ingest(guts[a]),moves[a]["visible"];items=items,actor=a))!==nothing
                plan=fish_lesson
            elseif acorn_quest && (training_plan=configured_acorn_quest_training_plan(mb_maps[a]["training_quest"],foods.inventory[a],at_home,guts===nothing || can_ingest(guts[a]),step(w.bodies[a],"process_food",w.inventory[a])[2]=="worked"))!==nothing
                plan=training_plan
            elseif camp_processing && !observing && !food_hungry && (camp_preparation=configured_camp_processing_plan(incidental_items[a],mb_maps[a],w.bodies[a],guts===nothing ? nothing : guts[a],food_kitchen(a),now;items,at_home))!==nothing
                plan=camp_preparation
            elseif food_desire && (desire_plan=food_desire_plan!(mb_maps[a],loops[a]["food"],foods,a,guts===nothing ? nothing : guts[a],w.bodies[a],at_store,shared_stores ? foods.shared : foods.personal[a],facilities,w.positions[a],now;requested=food_hungry || (post_return_meal && at_store && configured_return_meal_due(mb_maps[a],now,clock.day_us)),processing=food_processing_enabled,items=items))!==nothing
                plan=desire_plan
            elseif !food_desire && post_return_meal && (meal_plan=configured_return_meal_plan(mb_maps[a],foods,a,now,clock.day_us,at_store,guts===nothing || can_ingest(guts[a]),shared_stores ? shared : stores[a];processing_enabled=food_processing_enabled && any(k->food_facility_for(facilities,w.positions[a],k)!==nothing,foods.inventory[a]),workable=step(w.bodies[a],"process_food",w.inventory[a])[2]=="worked"))!==nothing
                plan=meal_plan
            elseif configured_action!==nothing
                plan=D("action"=>configured_action)
                foods!==nothing && (plan["configured_food_preparation"]=true)
            elseif acorn_quest && (!quest_release || !configured_acorn_quest_released(mb_maps[a]["training_quest"],now,clock.day_us)) && (quest_rest=configured_acorn_quest_finished_plan(mb_maps[a]["training_quest"]))!==nothing
                plan=quest_rest
            elseif !isempty(messages)
                aid_response_deliberation=nothing
                m=first(messages);current=merge(copy(o),D("messages"=>[m]))
                aid_reply_kind=aid_response_food(aid_delivery_kinds,foods===nothing || relations===nothing ? nothing : shared_stores ? foods.shared : foods.personal[a],at_store)
                if social_response || food_body || relations!==nothing
                    decision,trace=experienced_response(current,states[a]["records"],aid_view(a),a,"respond:$now:$a:$(m["id"])";retention=food_body ? retention_cost(current,hunger[a]) : 0.,relation=relations===nothing ? nothing : relations[a],now,available_food=aid_reply_kind>0,
                        map=mb_simulation ? mb_maps[a] : nothing,body=w.bodies[a],gut=guts===nothing ? nothing : guts[a],
                        stock=foods===nothing ? nothing : shared_stores ? foods.shared : foods.personal[a],kinds=aid_delivery_kinds,at_home=at_store,food_kind=aid_reply_kind,day_us=clock.day_us)
                    act,t,r=decision
                    trace!==nothing && (aid_response_deliberation=get(trace,"deliberation",nothing))
                    if trace!==nothing
                        rs=response_stats[a];rs["decisions"]+=1;rs[act]+=1
                        (trace["weight"]>0 || (haskey(trace,"relationship") && trace["relationship"]["weight"]!=0)) && (rs["experienced"]+=1)
                        relations!==nothing && social_relation_use!(relations[a],m["sender"],"give",trace["source"],now,trace["relationship"];action=act)
                        push!(rs["records"],trace);length(rs["records"])>32 && popfirst!(rs["records"])
                    end
                else
                    act,t,r=response(current,configured_legacy_generosity(a))
                end
                plan=D("action"=>act,"target"=>t,"reply_to"=>r)
                if aid_response_deliberation!==nothing
                    plan["configured_rule"]="aid_deliberation_one_review"
                    plan["aid_deliberation_trace"]=aid_response_deliberation
                end
                (m["kind"]=="request" && any(x->x["ref"]==m["sender"],o["others"])) && (plan["gradient_source"]="respond:$now:$a:$(m["id"])")
                relations!==nothing && t!==nothing && (plan["context"]=social_observed_context(relations[a],t,food_social_context(w.bodies[a])))
                if act=="give" && isempty(aid_delivery_kinds) && relations!==nothing && aid_reply_kind>0
                    plan["food_kind"]=aid_reply_kind
                    plan["deadline_us"]=round(Int,m["time"]*1_000_000)+AID_RESOURCE_RULES.reply_window_us
                    relations[a]["aid_delivery"]=copy(plan)
                    plan=merge(plan,D("action"=>"retrieve"))
                    delete!(plan,"gradient_source") # Delivery is pending, not a failed give.
                end
                push!(answered[a],m["id"])
                if act=="give" && relations!==nothing
                    visual_pending=get(get(relations[a],"visual_aid",D()),"pending",nothing)
                    visual_pending!==nothing && visual_pending["target"]==t && (plan=merge(visual_pending,plan))
                end
            elseif capacity_mode in ("sleep_then_home","sleep_here")
                plan=D("action"=>"rest","method"=>"capacity_sleep_start","configured_rule"=>"activity_capacity","configured_observation"=>true)
            elseif guide_frame!==nothing && configured_guide_fit(w.bodies[a])
                plan=configured_camp_guide_plan!(guide_frame,observation_states[a]["camp_landmark"],a,yaw[a],now,
                    camp_view,at_home,lateral_views===nothing ? nothing : lateral_views[a];
                    illumination=visual_illumination,lighting=local_lighting)
            elseif (routine=configured_routine_priority(!food_desire && (food_body ? hunger_select(hunger[a]) : body_demand(w.bodies[a])>0),
                    edible_on_hand,guts===nothing || can_ingest(guts[a]),at_home,shared_stores ? shared : stores[a],
                    phase,local_us,clock.quiet_night_us,states[a]["pending"]!==nothing,configured_overrides;
                    enabled=get(spec,:configured_routine_actions,true),at_store))!==nothing
                plan=routine
            elseif (relations!==nothing ? forecast_request_ready : (food_body ? hunger_select(hunger[a]) : body_demand(w.bodies[a])>0)) && !configured_overrides.suppress_repeat_request && states[a]["pending"]===nothing
                forecast_request_ready && food_request_considered!(food_security(relations[a]),now)
                if relations!==nothing
                    aid_stock_view=open_stores && !shared_stores ? observed_food_stores(foods,w,spec.home,a) : D()
                    aid_condition_view=foods===nothing ? D() : observed_food_conditions(foods,D("observed_food_stocks"=>aid_stock_view))
                    aid_resource_observe!(relations[a],o["others"],aid_stock_view,aid_condition_view)
                end
                targets=[x["ref"] for x in o["others"] if x["holding_food"] || forecast_request_ready]
                target,target_trace=select_target(targets,states[a]["model"],aid_view(a);relation=relations===nothing ? nothing : relations[a],seed="target:$choice_seed:$now:$a",situation=food_social_context(w.bodies[a]))
                request_allowed=target!==nothing
                if request_allowed && (social_response || relations!==nothing)
                    request_allowed,trace=experienced_request(o,states[a]["records"],aid_view(a),a,target,"request:$now:$a:$target";relation=relations===nothing ? nothing : relations[a])
                    rs=response_stats[a];rs["request_decisions"]+=1;rs[request_allowed ? "requests" : "withheld"]+=1
                    push!(rs["records"],trace);length(rs["records"])>32 && popfirst!(rs["records"])
                    if relations!==nothing
                        social_relation_use!(relations[a],target,"request",trace["source"],now,merge(trace["relationship"],D("target_selection"=>target_trace));action=trace["selected"])
                    end
                end
                if request_allowed
                    op="op:$now:$a"
                    states[a]["pending"]=D("message_id"=>a*":"*op,"target"=>target,"deadline"=>now+AID_RESOURCE_RULES.reply_window_us,
                        "request_observation_id"=>"ob:$now:$a","operation_id"=>op)
                    if relations!==nothing
                        situation=social_aid_context(relations[a],target,food_social_context(w.bodies[a]))
                        prediction=social_mb_predict(relations[a],target,"aid_received";situation,H=aid_view(a).parent.H)
                        aid_resource_forecast=aid_resource_prediction(situation)
                        kinds=foods===nothing ? fill(meal_kind,w.inventory[a]) : foods.inventory[a]
                        aid_values=food_aid_values(w.bodies[a],guts===nothing ? nothing : guts[a],kinds;map=mb_simulation ? mb_maps[a] : nothing,kitchen=food_kitchen(a))
                        social_aid_begin!(relations[a]["aid"],a*":"*op,target,now;probability=prediction["probability"]*aid_resource_forecast["factor"],values=aid_values,deadline_us=now+AID_RESOURCE_RULES.reply_window_us,
                            kind_probabilities=prediction["kind_probabilities"],source_refs=prediction["source_refs"],mb_ids=prediction["mb_ids"],context=merge(situation,D(
                                "anxiety"=>food_anxiety(food_security(relations[a])),
                                "energy"=>body_energy(w.bodies[a]),"shortfall"=>food_security(relations[a])["shortfall"],
                                "resource_prediction"=>aid_resource_forecast,
                                "self_reliance"=>get(food_security(relations[a]),"self_reliance",nothing))))
                        states[a]["pending"]["social_context"]=situation
                    end
                    plan=D("action"=>"request","target"=>target)
                end
            end

            if plan===nothing && symbol_meeting_enabled && a in meeting_participants && capacity_mode=="active" && !food_hungry && !observing
                plan=symbol_requested_enabled ? configured_symbol_requested_runtime_plan!(processing_teacher,incidental_items[a],w,foods,a,yaw[a],
                    moves[a]["energy"]["rows"],now,clock.day_us;participating=true) :
                    symbol_consensus_enabled ? configured_symbol_consensus_plan!(processing_teacher,incidental_items[a],w,a,yaw[a],
                    moves[a]["energy"]["rows"],now,clock.day_us;participating=true) :
                    configured_symbol_meeting_plan!(incidental_items[a],mb_maps[a],w,foods,spec.home,a,yaw[a],
                        moves[a]["energy"]["rows"],now,clock.day_us;participating=true)
            end
            if plan===nothing && relations!==nothing && !observing && !(phase in ("night","orientation"))
                kinds=foods===nothing ? fill(meal_kind,w.inventory[a]) : foods.inventory[a]
                plan=visual_aid_plan!(relations[a],social_views[a],w.bodies[a],guts===nothing ? nothing : guts[a],
                    shared_stores || foods===nothing ? nothing : foods.personal[a],kinds,now;at_home=at_store,contacts=o["others"],map=mb_maps[a],kitchen=food_kitchen(a),day_us=clock.day_us)
            end
            if plan===nothing && scene_items_enabled
                plan=configured_item_plan(item_actions,a,now)
            end
            if plan===nothing && camp_calls && !observing && !(phase in ("night","orientation")) && camp_inside(a)
                if get(spec,:meeting_name_calls,false) && relations!==nothing && social_views!==nothing
                    plan=configured_meeting_call_local(incidental_items[a],relations[a],social_views[a],yaw[a],now,clock.day_us;
                        busy=haskey(pending,a) || configured_camp_trade_working(mb_maps[a]))
                end
                plan===nothing && (plan=configured_camp_trade_approach(incidental_items[a],spec.home,w.positions[a],yaw[a],moves[a]["energy"]["rows"];
                    sight=social_views===nothing ? nothing : get(social_views,a,nothing),look=camp_trade_look(incidental_items[a],now)))
            end
            if plan===nothing && get(spec,:store_odor,false) && mb_simulation && foods!==nothing && !observing
                if !house_store || at_store
                    plan=store_odor_plan!(mb_maps[a],a,w.positions[a],house_store ? house_stores[a].rest_position : spec.home,now)
                end
            end
            if plan===nothing && item_exchange_enabled && incidental_items!==nothing && !observing && !(phase in ("night","orientation")) && trade_at_home && w.inventory[a]==0
                waiting=trade_work_wait && get(get(incidental_items[a],"configured_work_wait",D()),"target",nothing)!==nothing
                item_view=(waiting || (camp_calls && configured_camp_trade_busy(incidental_items[a]))) && item_attention_enabled ? item_visible(items,w,spec.home,a,yaw[a],now;visual_obstacles=high,open_stores,foods=shared_stores ? nothing : foods,illumination=visual_illumination,lighting=local_lighting) : item_attention_enabled ? item_attention_view!(incidental_items[a],items,w,spec.home,a,yaw[a],now;
                    purpose=:trade,allow_start=trade_start_available(states[a],now,clock.day_us),visual_obstacles=high,open_stores,foods=shared_stores ? nothing : foods,illumination=visual_illumination,lighting=local_lighting) : get(o,"items",nothing)
                item_view=configured_negotiation_view(incidental_items[a],item_view)
                if trade_work_wait
                    plan=configured_trade_wait_poll!(incidental_items[a],trade_workers,
                        item_view===nothing ? String[] : item_view["trade_partners"],now,clock.day_us;
                        incoming=item_view!==nothing && !isempty(item_view["incoming"]))
                end
                if plan===nothing
                    planner=camp_calls ? configured_camp_trade_plan! : item_social_plan!
                    camp_plan_options=camp_calls ? (;processing_items=items) : (;)
                    camp_calls && (item_view=configured_camp_trade_view(incidental_items[a],item_view,now))
                    plan=planner(incidental_items[a],item_view,w.bodies[a],
                        guts===nothing ? nothing : guts[a],shared_stores || foods===nothing ? nothing : foods.personal[a],now;
                        camp_plan_options...,map=mb_simulation ? mb_maps[a] : nothing,kitchen=food_kitchen(a),allow_start=trade_start_available(states[a],now,clock.day_us),
                        relation=relations===nothing ? nothing : relations[a])
                    trade_work_wait && (plan=configured_trade_wait_intercept!(incidental_items[a],plan,trade_workers,now,clock.day_us;relation=relations===nothing ? nothing : relations[a]))
                end
                (trade_idle || house_idle_enabled) && configured_trade_idle_considered!(mb_maps[a],incidental_items[a],item_view,plan,now,clock.day_us;allow_start=trade_start_available(states[a],now,clock.day_us))
                if plan===nothing && camp_calls
                    trade_call=configured_camp_trade_call!(incidental_items[a],mb_maps[a],w.bodies[a],guts===nothing ? nothing : guts[a],foods.personal[a],now,clock.day_us;
                        kitchen=food_kitchen(a),relation=relations===nothing ? nothing : relations[a],allow_start=trade_start_available(states[a],now,clock.day_us),processing_requests=camp_processing,items,surplus_calls=camp_surplus)
                    trade_call===nothing || camp_trade_place!(incidental_items[a],home)
                    if configured_camp_trade_busy(incidental_items[a])
                        plan=configured_camp_trade_wait(incidental_items[a],social_views===nothing ? nothing : get(social_views,a,nothing);
                            look=camp_trade_look(incidental_items[a],now))
                    end
                    if camp_opportunity
                        gate=get!(mb_maps[a],"configured_trade_idle",D())
                        gate["day"]=div(now,clock.day_us)
                        gate["ready"]=incidental_items[a]["trade_opportunity"]["ready_home"] && !configured_camp_trade_busy(incidental_items[a])
                    end
                end
            end
            if plan===nothing && trade_work_wait && !observing && !(phase in ("night","orientation")) && at_home
                plan=configured_trade_reply_wait(incidental_items[a],items,w,spec.home,a,now)
            end
            if plan===nothing && get(spec,:configured_trade_living,false)
                get(spec,:configured_identity_calls,false) && relations!==nothing && (plan=configured_identity_call_plan!(relations[a],yaw[a],now,clock.day_us))
            end
            if plan===nothing && get(spec,:configured_trade_living,false)
                plan=configured_trade_living_wait(true)
            end
            if plan===nothing && provision_stay
                plan=D("action"=>"rest","method"=>"provision_stay","provision_choice"=>true)
                mb_maps[a]["provision_choice"]["stay_ticks"]+=1
            end
            rest_deferred=false
            if house_idle_enabled && !observing && (plan===nothing || get(plan,"configured_rule","")=="quiet_night" || get(plan,"method","")=="provision_stay")
                house_busy=configured_house_obligation(states[a],incidental_items===nothing ? nothing : incidental_items[a],relations===nothing ? nothing : relations[a],items,a,now)
                house_trade_gate=get(mb_maps[a],"configured_trade_idle",D())
                house_trade_ready=!item_exchange_enabled || phase=="night" ||
                    (get(house_trade_gate,"day",-1)==div(now,clock.day_us) && get(house_trade_gate,"ready",false))
                opportunity_home=camp_opportunity && incidental_items[a]["trade_opportunity"]["ready_home"]
                carry_to_store=house_store && plan===nothing && configured_house_delivery(
                    configured_house_state!(mb_maps[a]),w.inventory[a]>0,returning,at_home,at_store,get(spec,:configured_routine_actions,true))
                entry_context=house_entry_enabled ? (world=w,actor=a,ground=base_resistance_at,resistance=resistance_at,
                    entry_memory=get(mb_maps[a],"house_entry_memory",nothing),
                    objects=high_objects,window=local_windows===nothing ? nothing : local_windows[a],
                    source=lateral_views[a]["source"],illumination=visual_illumination,lighting=local_lighting) : nothing
                camp_break=configured_camp_break!(mb_maps[a],house_by_actor[a],spec.home,w.positions[a],yaw[a],
                    moves[a]["energy"]["rows"],now,clock.day_us,w.bodies[a];enabled=get(spec,:fire_rest,false),at_home,entry_context,carry_to_store,
                    available=returning || provision_stay || opportunity_home,returning,provision_stay,free=w.inventory[a]==0 && house_trade_ready,
                    blocked=house_busy || haskey(pending,a) || (carry_to_store ? a in house_delivery_interrupts : a in house_woken_ids),
                    night=phase=="night",seed=choice_seed+findfirst(==(a),IDS))
                rest_deferred=camp_break.deferred
                if rest_deferred || camp_break.plan!==nothing
                    plan=camp_break.plan
                    carry_to_store && plan!==nothing && (returning=true)
                    if plan!==nothing && haskey(plan,"entry_view")
                        lateral_views[a]=pop!(plan,"entry_view")
                    end
                end
            elseif get(spec,:fire_rest,false) && haskey(mb_maps[a],"configured_fire_rest")
                configured_rest_end!(mb_maps[a]["configured_fire_rest"],"other_activity",now)
            end
            if observing && plan===nothing
                plan=configured_observation_food(moves[a],replenishing,w.inventory[a])
                plan===nothing && configured_camp_landmark && !guided_course && (plan=configured_camp_landmark_tour!(observation_states[a]["camp_landmark"],spec.home,w.positions[a],yaw[a],sec,camp_view,body_energy(w.bodies[a]),w.bodies[a].strain,local_us,clock;experience=configured_camp_experience,exterior=get(spec,:configured_camp_exterior,false),landmark_view=landmarks===nothing ? nothing : landmarks[a],skyline_view=skyline_views===nothing ? nothing : skyline_views[a]))
                # Disabled camp training has no landmark/place state to read.
                plan===nothing && configured_camp_experience && (plan=configured_camp_learning_rest(configured_camp_experience,observation_states[a]["camp_landmark"]["tour_completed"],mb_maps[a]["place_mb"]["complete"],at_home))
                plan===nothing && (plan=configured_observation_plan(observation_states[a],w.positions[a],yaw[a],sec,local_us,clock,body_energy(w.bodies[a]),w.bodies[a].strain))
            end
            # Only a food parent about to navigate needs an executable child.
            # Other activities can use the estimate but cannot redraw or bind it.
            if food_preview!==nothing
                if !returning && plan===nothing
                    food_targets=acquisition_commit!(mb_maps[a],food_preview,loops[a]["food"],now)
                    predictability_enabled && predictability_bind_acquisition!(mb_maps[a],now,clock.day_us)
                else
                    current_food=acquisition_choice(mb_maps[a])
                    food_targets=current_food===nothing ? Any[] : acquisition_visible(food_targets,current_food["ref"])
                end
            end
            approaching_food=false
            if goal_arrival_enabled
                food_arrival=mb_maps[a]["goal_arrival"]["food"]
                arrival_visible=food_arrival["mode"]=="approach" ? acquisition_visible(food_targets,food_arrival["target"]) : food_targets
                arrival_food=isempty(arrival_visible) ? nothing : first(arrival_visible)
                goal_arrival_update!(food_arrival,arrival_food,arrival_food===nothing ? food_arrival["target"] : arrival_food["ref"],
                    arrival_food===nothing ? 0. : 1.,now)
                approaching_food=!returning && visible_approach && arrival_food!==nothing && configured_food_observation(arrival_food) &&
                    food_arrival["mode"]=="approach" && food_arrival["target"]==arrival_food["ref"]
                for g in ("home","food")
                    mb_parent_arrival_sync!(mb_maps[a],loops[a][g],g,now)
                end
                if ground_perception && ground_continuity
                    # Use this tick's recognition and selected purpose, not another goal's hypothesis.
                    receipt=get(ground_receipts,a,nothing)
                    baseline=rho_baselines[a]
                    arrival=mb_maps[a]["goal_arrival"][returning ? "home" : "food"]
                    effective=goal_arrival_rho_record!(arrival,baseline,get(spec,:rho_box_boundaries,false) && !approaching_food ? baseline : goal_arrival_rho(arrival,baseline))
                    # Use the focused fan for this frame's single structure update,
                    # including subsequent peer steering. Do not alter food/home H.
                    plan!==nothing && haskey(plan,"entry_focus") && (effective="fine")
                    view=last(ground_views[a]["records"])["observation"]
                    structure=effective=="off" ? local_structures(view,lateral_views[a]) : rho_observed_map!(ground_models[a]["structures"],view,lateral_views[a],effective;boxes=get(spec,:rho_box_boundaries,false))
                    update_structures!(ground_models[a]["structures"],structure,receipt)
                end
            end
            if ground_continuity
                # Resolve the previous action before removing its method. This
                # is also the first reconciliation after a resume or transfer.
                ground_index=ground_method_indices[a]
                prune_ground_methods!(ground_index,ground_models[a],loops[a])
            end
            fatigue_continue=configured_legacy_fatigue_continue(w.bodies[a])
            if !capacity_enabled && get(spec,:fatigue_forecast,true) && plan===nothing && basic_loop && mb_simulation && !observing && !at_home
                fatigue_target=returning ? home : isempty(food_targets) ? nothing : first(food_targets)
                fatigue_continue=fatigue_navigation_continue!(mb_maps[a],w.bodies[a],w.inventory[a],
                    fatigue_target,returning,loops[a][returning ? "home" : "food"],now)
            end
            if get(spec,:gradient_roll,false) && !approaching_food && plan===nothing && basic_loop && !observing && !at_home &&
                    phase in ("exploration","return") && fatigue_continue && body_alive(w.bodies[a])
                family=returning ? "home" : "food"
                roll_target=returning ? home : isempty(food_targets) ? nothing : first(food_targets)
                roll_target=gradient_roll_observed_target(mb_maps[a],roll_target,landmarks===nothing ? nothing : landmarks[a],skyline_views===nothing ? nothing : skyline_views[a])
                plan=gradient_roll_plan!(mb_maps[a],get(ground_receipts,a,nothing),now,yaw[a],family,phase,loops[a][family].H,roll_target)
                if plan!==nothing
                    source="op:$now:$a"
                    get(mb_maps[a]["gradient_roll"],"cue_kind","")!="" && (plan["question"]="movement_progress")
                    plan=choose_method!(loops[a][family],[plan],source)
                    pending[a]=(family=family,source=source,phase=phase,question=plan["question"],
                        distance=roll_target===nothing ? nothing : roll_target["distance"],
                        ref=roll_target===nothing || returning ? nothing : get(roll_target,"ref",nothing),status="unexecuted",social_peer=nothing,social_capture_us=now)
                end
            end
            if plan===nothing
                if (routine=configured_navigation_priority(returning,at_home && !(house_store && w.inventory[a]>0),w.inventory[a],phase,configured_overrides;
                        enabled=get(spec,:configured_routine_actions,true),allow_rest=!rest_deferred))!==nothing
                    plan=routine
                elseif !fatigue_continue || !body_alive(w.bodies[a]) || w.bodies[a].strain>=1
                    plan=D("action"=>"rest","method"=>"fatigue_forecast_rest")
                elseif basic_loop
                    family=returning ? "home" : "food"
                    if incidental_items!==nothing
                        urgency=food_body ? hunger[a]["intensity"] : clamp((80-body_energy(w.bodies[a]))/80,0.,1.)
                        item_view=item_attention_enabled ? item_attention_view!(incidental_items[a],items,w,spec.home,a,yaw[a],now;
                            purpose=:pickup,H=loops[a][family].H,pressure=urgency,visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting) : o["items"]
                        plan=incidental_item_plan!(incidental_items[a],item_view,w.bodies[a],loops[a][family],now;
                            family=family,pressure=urgency,stock=shared_stores || foods===nothing ? nothing : foods.personal[a],
                            gut=guts===nothing ? nothing : guts[a],map=mb_simulation ? mb_maps[a] : nothing,kitchen=food_kitchen(a))
                    end
                    if search_patch_enabled && plan===nothing && !returning && !approaching_food &&
                            isempty(food_targets) && isempty(moves[a]["visible"]) && !observing
                        plan=mb_patch_continue!(mb_maps[a],moves[a],now,loops[a][family].methods)
                        if plan!==nothing
                            source="op:$now:$a"
                            bind_method_step!(loops[a][family],plan,source)
                            pending[a]=(family=family,source=source,phase=phase,question=plan["question"],
                                distance=nothing,ref=nothing,status="unexecuted")
                        end
                    end
                    if plan===nothing
                        visible=food_targets;target=returning ? home : isempty(visible) ? nothing : first(visible)
                        if goal_arrival_enabled && !returning && mb_maps[a]["goal_arrival"]["food"]["mode"]=="approach"
                            held=filter(f->f["ref"]==mb_maps[a]["goal_arrival"]["food"]["target"],visible)
                            target=isempty(held) ? nothing : first(held)
                        end
                        if !returning && target!==nothing && get(target,"acquisition","pickup")=="fishing" && target["distance"]<=1.25
                            plan=fishing_plan!(foods,a,loops[a]["food"],target,now)
                        elseif (routine=configured_near_food(returning,target,dropped["origins"];enabled=get(spec,:configured_routine_actions,true)))!==nothing
                            plan=routine
                        else
                            s=loops[a][family];source="op:$now:$a"
                            navigation_H=s.H
                            candidates=search_candidates(moves[a],target,s)
                            if relations!==nothing && family=="food" && (food_hungry || food_worried)
                                kinds=foods===nothing ? fill(meal_kind,w.inventory[a]) : foods.inventory[a]
                                aid_values=food_aid_values(w.bodies[a],guts===nothing ? nothing : guts[a],kinds;map=mb_simulation ? mb_maps[a] : nothing,kitchen=food_kitchen(a))
                                social_options=social_approach_candidates(social_views[a],moves[a],relations[a],s,now;
                                    food_value=sum(aid_values)/length(aid_values),food_values=aid_values,context=food_social_context(w.bodies[a]))
                                append!(candidates,social_options)
                                relations[a]["approach"]["proposed"]+=length(social_options)
                            end
                            rho_profile=="home-distance" && family=="home" && append!(candidates,home_distance_candidates(mb_maps[a]["home_distance"]))
                            if skyline_views!==nothing && returning && target===nothing
                                append!(candidates,skyline_home_candidates(skyline_states[a],skyline_views[a],moves[a]))
                            end
                            reposition && append!(candidates,reposition_candidates!(reposition_states[a],a,moves[a],now;purpose=family,home_unresolved=returning && target===nothing && s.H>=s.threshold,linked=s.receipt!==nothing && s.receipt.source=="op:$(now-1_000_000):$a"))
                            body_field && push!(candidates,D("method"=>"rest","action"=>"rest","priority"=>1.,"question"=>"rested"))
                            climbing && append!(candidates,climb_candidates(climbs[a],moves[a],target,s))
                            dropping && climbing && append!(candidates,drop_candidates(climbs[a],w.bodies[a],w.inventory[a],target))
                            if landmark_routes
                                if routes[a]["day"]!=day
                                    empty!(routes[a]["cursors"]);routes[a]["day"]=day
                                end
                                # Direct currently observed goal wins over remembered detours.
                                if target===nothing
                                    append!(candidates,landmark_candidates(moves[a],landmarks[a],routes[a],family,landmarks[a]["source"];include_routes=!relation_field,include_observed=!general_landmarks))
                                    relation_field && append!(candidates,relation_candidates!(relation_fields[a],moves[a],landmarks[a],routes[a],family,landmarks[a]["source"]))
                                end
                            end
                            # Local paths are movement options for either purpose, even with a visible goal.
                            if ground_continuity
                                append!(candidates,ground_proposals(ground_models[a],moves[a]))
                                if rho_profile!="off" && rho_opening_candidates_enabled && target===nothing
                                    append!(candidates,rho_opening_candidates(ground_models[a]["structures"]["observation"],moves[a]))
                                end
                            end
                            if exploration_horizon && phase=="exploration" && !returning && target===nothing
                                append!(candidates,horizon_candidates(horizons[a],landmarks[a],moves[a]))
                            end
                            cue_activation=nothing
                            cue_H=s.H
                            food_angle=acquisition_enabled && family=="food" && target===nothing ? food_sighting_bearing(mb_maps[a]) : nothing
                            if general_landmarks && target===nothing
                                structure_view=ground_continuity ? ground_models[a]["structures"]["observation"] : nothing
                                goal_recall=mb_simulation && navigation_mode=="goal_cues"
                                goal_recall && (cue_H=mb_parent_cue_H!(mb_maps[a],s,family))
                                pool=observed_cues(landmarks[a],skyline_views===nothing ? nothing : skyline_views[a],structure_view,moves[a],hazard_views===nothing ? nothing : hazard_views[a],"ob:$now:$a";level=min(2,floor(Int,cue_H/s.threshold)),goal_recall)
                                if goal_recall
                                    cue_activation=mb_cue_activation(mb_maps[a],pool,moves[a],family,cue_H,s.threshold,now,cue_states[a];food_angle,ground=ground_continuity)
                                end
                                cue_options=cue_candidates!(cue_states[a],pool,moves[a],cue_H,s.threshold;activation=cue_activation)
                                mb_simulation && !goal_recall && mb_exploration_project!(mb_maps[a],cue_options,family,s.H,now)
                                append!(candidates,cue_options)
                            end
                            food_angle!==nothing && food_sighting_project!(mb_maps[a],candidates;angle=food_angle)
                            if mb_simulation && !approaching_food && (target===nothing || mb_maps[a]["routes"]["active"]!==nothing)
                                active_candidates=mb_route_candidates!(mb_maps[a],moves[a],family,body_energy(w.bodies[a]),w.bodies[a].strain,now;H=s.H)
                                chunk_candidates=copy(active_candidates)
                                if isempty(active_candidates) || s.H>=s.threshold
                                    fresh=mb_chunk_candidates!(mb_maps[a],moves[a],family,body_energy(w.bodies[a]),w.bodies[a].strain,now;H=s.H)
                                    active=mb_maps[a]["routes"]["active"]
                                    filter!(p->active===nothing || get(p,"mb_route",nothing)!=active["id"],fresh)
                                    append!(chunk_candidates,fresh)
                                end
                                mb_sleep && append!(chunk_candidates,mb_sleep_candidates!(mb_maps[a],moves[a],family,navigation_H,s.threshold,body_energy(w.bodies[a]),w.bodies[a].strain,now))
                                food_goal_route_filter!(mb_maps[a],chunk_candidates,family)
                                active=mb_maps[a]["routes"]["active"]
                                filter!(p->active===nothing || get(p,"mb_route",nothing)!=active["id"] || startswith(p["method"],"mb_route:"),chunk_candidates)
                                if isempty(chunk_candidates)
                                    fresh=mb_simulate!(mb_maps[a],moves[a],family,navigation_H,s.threshold,body_energy(w.bodies[a]),w.bodies[a].strain,now)
                                    food_goal_route_filter!(mb_maps[a],fresh,family)
                                    filter!(p->active===nothing || get(p,"mb_route",nothing)!=active["id"],fresh)
                                    append!(candidates,fresh)
                                else
                                    append!(candidates,chunk_candidates)
                                end
                                # Search may have changed the active route. Prune once here,
                                # before projecting fields, using the current graph.
                                mb_prune_methods!(s.methods,mb_maps[a])
                            end
                            reposition && project_search_review!(reposition_states[a],candidates,s,target,family)
                            if parent_breadth
                                before=length(candidates)
                                candidates=parent_candidates(s,candidates)
                                bs=breadth_stats[a];bs["decisions"]+=1;bs["offered"]+=before
                                bs["admitted"]+=length(candidates);bs["restricted"]+=Int(length(candidates)<before)
                                level=s.H>=32 ? 2 : min(2,floor(Int,s.H/s.threshold))
                                bs["levels"][level+1]+=1
                            end
                            if ground_mode=="patches"
                                ground_candidates!(candidates,moves[a],w.inventory[a])
                                ground_stats[a]["projection_decisions"]+=1
                            end
                            counterfactual=nothing;field_trace=nothing
                            if model_field && family=="food"
                                projected,field_trace=harvest_field(candidates,moves[a],harvest[a],a,now;enabled=true,owned=true)
                                if field_trace["applied"]
                                    counterfactual=method_choice(s,candidates)
                                    candidates=projected;field_stats[a]["applied"]+=1
                                    m=get!(field_stats[a]["by_model"],field_trace["model_ref"],D("applied"=>0,"selection_changes"=>0))
                                    m["applied"]+=1
                                end
                            end
                            if lateral_side!="off" && lateral_views!==nothing
                                lateral_trace=project_lateral!(candidates,moves[a],lateral_views[a],lateral_side,field_trace)
                                ls=lateral_stats[a];ls["evaluations"]+=1;ls["applied"]+=Int(lateral_trace["applied"])
                                push!(ls["records"],merge(lateral_trace,D("source"=>source)));length(ls["records"])>32 && popfirst!(ls["records"])
                            end
                            sleep_maintenance && wake_sleep_usage!(action_models[a],contexts[a],phase)
                            sleep_without=(sleep_actions || counterfactual!==nothing || body_field) ? method_choice(s,candidates) : nothing
                            sleep_applied=sleep_actions && project_sleep_actions!(action_models[a],candidates,contexts[a],a,now)
                            sleep_selected=sleep_applied ? method_choice(s,candidates) : sleep_without
                            field_selected=sleep_without
                            body_before=body_field ? sleep_selected["method"] : nothing
                            body_applied=body_field && project_body_methods!(candidates,hunger[a],w.bodies[a],phase)
                            body_selected=body_applied ? method_choice(s,candidates)["method"] : body_before
                            bundle_trace=experience_bundles ? project_bundles!(bundles[a],candidates,s,bundle_contexts[a],phase,now;credit=bundle_credit) : nothing
                            trail_trace=selection_trails ? project_trails!(trails[a],candidates,s,bundle_contexts[a],phase) : nothing
                            if repetition_pressure && !(a in focused_ids)
                                prior_choice=method_choice(s,candidates)
                                project_repetition!(repetitions[a],candidates)
                                after_choice=method_choice(s,candidates)
                                repetitions[a]["changes"]+=Int(prior_choice!==nothing && after_choice!==nothing && prior_choice["method"]!=after_choice["method"])
                            end
                            if rho_profile!="off" && rho_opening_candidates_enabled && target===nothing
                                project_rho_affordance!(candidates,ground_models[a]["structures"]["observation"])
                            end
                            if configured_camp_landmark && family=="home"
                                c=configured_camp_experience ? mb_place_candidate!(mb_maps[a]["place_mb"],moves[a]) : configured_camp_landmark_candidate!(observation_states[a]["camp_landmark"],camp_view,moves[a])
                                c!==nothing && push!(candidates,c)
                            end
                            # Keep proposal order and group priors. Price the final list once,
                            # including return links, route controls and arrival proposals.
                            # While the food goal is in sight, steer to it using the local
                            # field. A prior search route must not add its own scan/turn.
                            return_context=mb_simulation && !approaching_food && phase=="exploration" ? mb_offer_return!(mb_maps[a],candidates,moves[a],family,now) : nothing
                            mb_simulation && !approaching_food && (candidates=mb_route_control!(mb_maps[a],candidates,s,family,now;record=false))
                            mb_simulation && food_goal_navigation_filter!(mb_maps[a],candidates,family)
                            goal_arrival_enabled && goal_arrival_project!(mb_maps[a]["goal_arrival"][family],candidates,moves[a],family,now;loop=s)
                            goal_arrival_enabled && mb_parent_arrival_sync!(mb_maps[a],s,family,now)
                            mb_simulation && (candidates=mb_parent_candidates!(mb_maps[a],candidates,family,target))
                            mb_simulation && phase=="exploration" && (candidates=mb_project_return!(mb_maps[a],candidates,return_context,body_energy(w.bodies[a]),now))
                            # The projector checks the active food/explore choice. A time
                            # phase alone does not end that search or erase place evidence.
                            mb_simulation && ground_continuity &&
                                mb_search_frontier_project!(mb_maps[a],candidates,family,target,moves[a],now;cue_evidence=cue_activation===nothing ? nothing : cue_activation.frontier)
                            route_review=mb_simulation ? mb_route_observer(mb_maps[a],now) : nothing
                            plan=choose_method!(s,candidates,source;observe_distribution=route_review)
                            mb_simulation && mb_search_resistance_selected!(mb_maps[a],plan,now)
                            if haskey(plan,"social_peer")
                                stats=relations[a]["approach"];stats["selected"]+=1
                                push!(stats["records"],D("us"=>now,"peer"=>plan["social_peer"],"method"=>plan["method"],
                                    "probability"=>get(plan,"selection_probability",nothing),"expected_gain"=>get(plan,"social_expected_gain",nothing)))
                                length(stats["records"])>32 && popfirst!(stats["records"])
                            end
                            mb_simulation && mb_goal_cue_selected!(mb_maps[a],plan,now)
                            get(plan,"goal_arrival",false) && (mb_maps[a]["goal_arrival"][family]["selected"]+=1)
                            get(plan,"configured_camp_landmark",false) && (observation_states[a]["camp_landmark"]["selected"]+=1)
                            if haskey(plan,"mb_place")
                                mb_maps[a]["place_mb"]["selected"]+=1
                                get(plan,"mb_place_memory",false) && (mb_maps[a]["place_mb"]["memory_selected"]+=1)
                            end
                            get(plan,"mb_return_link",false) && (mb_maps[a]["return_outlook"]["selected"]+=1)
                            general_landmarks && record_cue_selection!(cue_states[a],plan,cue_H)
                            skyline_mode!="off" && plan["method"]=="skyline_home" && (skyline_states[a]["selections"]+=1)
                            reposition && startswith(plan["method"],"reposition_") && (reposition_states[a]["selected"]+=1)
                            selection_trails && (plan["trail_trace"]=trail_trace)
                            experience_bundles && (plan["bundle_trace"]=bundle_trace)
                            if body_applied
                                body_fields[a]["applied"]+=1;body_fields[a]["changed"]+=Int(body_before!=body_selected)
                            end
                            relation_field && startswith(plan["method"],"relation:") && (relation_fields[a]["selections"]+=1)
                            ground_continuity && startswith(plan["method"],"ground_") && (ground_models[a]["selections"]+=1)
                            sleep_maintenance && (plan["sleep_changed"]=sleep_applied && sleep_without["method"]!=sleep_selected["method"] && plan["method"]==sleep_selected["method"])
                            sleep_applied && sleep_without["method"]!=sleep_selected["method"] && (action_models[a]["selection_changes"]+=1)
                            if counterfactual!==nothing && counterfactual["method"]!=field_selected["method"]
                                field_stats[a]["selection_changes"]+=1
                                field_stats[a]["by_model"][field_trace["model_ref"]]["selection_changes"]+=1
                                if length(field_stats[a]["examples"])<8
                                    push!(field_stats[a]["examples"],D("source"=>"ob:$now:$a","without"=>counterfactual["method"],
                                        "with"=>field_selected["method"],"field"=>field_trace))
                                end
                            end
                            landmark_routes && get(plan,"route",nothing)!==nothing && (routes[a]["selections"]+=1)
                            if !continuous_descent && adaptive_approach
                                refine_approach!(plan,target,w,a,yaw,resistance_at)
                            end
                            pending[a]=(family=family,source=source,phase=phase,question=plan["question"],
                                distance=target===nothing ? nothing : target["distance"],
                                ref=target===nothing || returning ? nothing : target["ref"],status="unexecuted",social_peer=get(plan,"social_peer",nothing),social_capture_us=now)
                            if cue_activation!==nothing && family=="home" && haskey(plan,"cue_kind")
                                pending[a]=merge(pending[a],(cue_forecast=cue_forecast(s,plan,family,now),))
                            end
                        end
                    end
                else
                    plan=configured_legacy_navigation(returning,home,moves[a],dropped["origins"] )
                end
            end
            if fishing_rod_item_id!==nothing
                tool_choice=get(get(mb_maps[a],"acquisition",D()),"choice",nothing)
                tool_fishing=plan["action"]=="fish" || (!returning && (
                    (tool_choice!==nothing && tool_choice["technique"]=="fishing") ||
                    (fishing_lesson_active && mb_maps[a]["fishing_training"]["stage"]=="trial")))
                # Preserve urgent/ongoing food, social and bodily work. Tool
                # preparation replaces only navigation for the selected method.
                tool_return=configured_fishing_tool_return_pending(mb_maps[a];at_home,fishing=tool_fishing,returning)
                if (tool_return || (!observing && capacity_mode=="active")) && configured_fishing_tool_can_replace(plan;returning_tool=tool_return)
                    tool_plan=configured_fishing_tool_plan!(mb_maps[a],tool_view,w.positions[a],yaw[a],moves[a]["energy"]["rows"],now;
                        fishing=tool_fishing,returning,at_home)
                    if tool_plan!==nothing
                        plan=tool_plan
                        # The discarded navigation candidate was not executed.
                        if haskey(pending,a)
                            tool_pending=pop!(pending,a)
                            resolve_method!(loops[a][tool_pending.family],tool_pending.source,nothing,nothing;
                                creditable=false,goal_H_increment=0)
                        end
                    end
                end
            end
            # Residual H is not an unfinished home-confirmation operation. Only
            # the legacy reset-on-success loop needs the old rest confirmation.
            if basic_loop && !(get(plan,"configured_rule",nothing) in ("wait_before_trade_offer","wait_for_trade_reply")) && !get(plan,"configured_observation",false) && !haskey(pending,a) && (plan["action"] in ("pickup","recover","deposit") || (at_home && plan["action"]=="rest" && loops[a]["home"].h_mode==:legacy && loops[a]["home"].H>0))
                family=plan["action"] in ("pickup","recover") ? "food" : "home"
                question=plan["action"]=="recover" ? "recovered" : family=="food" ? "acquired" : "home_confirmed"
                source="op:$now:$a"
                plan=choose_method!(loops[a][family],[configured_work_candidate(plan,question)],source)
                pending[a]=(family=family,source=source,phase=phase,question=question,distance=nothing,ref=nothing,status="unexecuted")
            end
            if orientation && !get(plan,"configured_observation",false) && plan["action"]=="scan" && !get(plan,"goal_arrival",false) && !get(plan,"safety",false) && !get(plan,"home_distance_confirm",false) && !haskey(plan,"mb_place") && !(general_landmarks && haskey(plan,"cue_kind")) && !haskey(plan,"mb_edge")
                plan["scan_angle"]=orientation_scan!(sky[a],clock)
            end
            plan["purpose_family"]=(get(plan,"symbol_meeting",false) || get(plan,"social_vocabulary_training",false) || get(plan,"facial_communication_repair",false)) ? nothing : returning ? "home" : "food"
            get(plan,"fishing_tool",false) && (plan["purpose_family"]=plan["tool_role"]=="prepare" ? "food" : "home")
            search_patch_enabled && mb_patch_bind!(mb_maps[a],moves[a],plan,now,
                plan["purpose_family"]=="food" && !approaching_food && isempty(food_targets) &&
                isempty(moves[a]["visible"]) && !observing)
            if mb_simulation && haskey(pending,a) && !get(plan,"configured_observation",false)
                parent_family=pending[a].family
                parent_target=parent_family=="home" ? home : isempty(food_targets) ? nothing : first(food_targets)
                mb_parent_begin!(mb_maps[a],plan,parent_family,parent_target,now)
            end
            if continuous_descent && !get(plan,"configured_observation",false) && plan["action"] in ("walk","run")
                visible=food_targets
                goal=returning ? home : isempty(visible) ? nothing : first(visible)
                structure_state=ground_continuity ? ground_models[a]["structures"] : nothing
                if get(plan,"gradient_roll",false)
                    roll=mb_maps[a]["gradient_roll"]
                    goal=D("forward"=>roll["target_forward"],"right"=>roll["target_right"],"distance"=>hypot(roll["target_forward"],roll["target_right"]))
                end
                route_view=approaching_food ? get(moves[a],"food_route_view",nothing) : nothing
                route_target=route_view!==nothing && food_approach_move(plan,food_arrival,arrival_food)
                route_target && (goal=arrival_food)
                if route_target && arrival_food["distance"]<=route_view.range
                    body=w.bodies[a]
                    stride_limit=plan["action"]=="run" ? RDLBody.BODY_ACTION.run_distance : RDLBody.BODY_ACTION.walk_distance
                    # The single-step correction competes in the same field. If
                    # no refinement is feasible, retain the selected sector.
                    applied=configured_food_stride!(plan,food_arrival,arrival_food,route_view,yaw[a],
                        stride_limit*(1-body.damage)*body_mobility(body),w.inventory[a],now;
                        obstacles=lateral_views[a],structures=structure_state,damage=body.damage)
                else
                    applied=steer_structure!(plan,goal,lateral_views[a],structure_state,w,a,yaw,
                        plan["action"]=="run" ? base_resistance_at : resistance_at)
                end
                gs=ground_stats[a]
                gs["steering_attempts"]=get(gs,"steering_attempts",0)+1
                gs["steering_applied"]=get(gs,"steering_applied",0)+Int(applied)
                gs["steering_structured"]=get(gs,"steering_structured",0)+Int(applied && get(plan,"structure_groups",0)>0)
                if haskey(plan,"rho_profile")
                    gs["rho_profile"]=plan["rho_profile"]
                    gs["rho_applied"]=get(gs,"rho_applied",0)+1
                    gs["rho_last_potential"]=plan["potential"]
                    gs["rho_last_source"]=plan["rho_source"]
                end
            end
            if goal_arrival_enabled && haskey(food_arrival,"food_route") && !haskey(plan,"food_stride")
                handoff=approaching_food && plan["action"]=="pickup" &&
                    food_arrival["food_route"]["trial"]["key"]==(food_arrival["entries"],get(plan,"food_ref",nothing))
                configured_close_food_route!(food_arrival,handoff ? "handed_off" : "interrupted",
                    handoff ? "pickup_attempt" : "left_food_approach")
            end
            if get(spec,:gradient_roll,false) && !approaching_food && basic_loop
                family=returning ? "home" : "food"
                roll_target=returning ? home : isempty(food_targets) ? nothing : first(food_targets)
                gradient_roll_enroll!(mb_maps[a],plan,now,yaw[a],family,phase,loops[a][family].H,roll_target;direction_distance=get(spec,:gradient_direction_distance,0.))
            end
            bundle_credit && (plan["bundle_parent"]=D("actor"=>a,"due"=>hunger[a]["due"],"H"=>hunger[a]["H"]))
            selection_trails && (plan["trail_parent"]=(energy=body_energy(w.bodies[a]),H=hunger[a]["H"]))
            if basic_loop && haskey(pending,a)
                navigation_family=pending[a].family
                navigation_target=navigation_family=="home" ? home : isempty(food_targets) ? nothing : first(food_targets)
                haskey(plan,"food_stride") && (navigation_target=arrival_food)
                if get(pending[a],:cue_forecast,nothing)===nothing
                    pending[a]=merge(pending[a],(movement_forecast=navigation_forecast(plan,moves[a],navigation_target,navigation_family),))
                end
            end
            plans[a]=plan
            if haskey(plan,"learning_target")
                learning_target=plan["learning_target"]
                lateral_views!==nothing && steer_structure!(plan,learning_target,lateral_views[a],ground_continuity ? ground_models[a]["structures"] : nothing,w,a,yaw,resistance_at)
                if learning_target["distance"]<=SOCIAL_LEARNING_PARENT_RULES.close_approach_distance
                    plan["approach_angle"]=rad2deg(atan(learning_target["right"],learning_target["forward"]))
                    plan["approach_span"]=min(SOCIAL_LEARNING_PARENT_RULES.approach_step,max(0.,learning_target["distance"]-SOCIAL_LEARNING_PARENT_RULES.arrival_tolerance/2))
                end
            end
            if haskey(plan,"camp_trade_target")
                target=plan["camp_trade_target"]
                steer_structure!(plan,target,lateral_views[a],ground_continuity ? ground_models[a]["structures"] : nothing,w,a,yaw,resistance_at)
                if target["distance"]<=1.25
                    plan["approach_angle"]=rad2deg(atan(target["right"],target["forward"]))
                    plan["approach_span"]=min(.5,max(0.,target["distance"]-1.))
                end
            end
            if haskey(plan,"house_target")
                house_target=plan["house_target"]
                if haskey(plan,"entry_stride") || (haskey(plan,"entry_focus") && plan["entry_focus"].opening!==nothing)
                    # A local route or sampled opening supplies its own heading.
                    # Keep peer steering and the normal execution checks downstream.
                    observed=ground_models[a]["structures"]["observation"]
                    plan["rho_profile"]=observed["rho"]
                    plan["rho_source"]=observed["source"]["observation"]
                else
                    steer_structure!(plan,house_target,lateral_views[a],ground_continuity ? ground_models[a]["structures"] : nothing,w,a,yaw,resistance_at)
                    if house_target["distance"]<=HOUSE_IDLE_RULES.direct_range
                        check_house_path=village_layers!==nothing
                        configured_house_approach!(plan,house_target,house_by_actor[a],w,a,yaw[a],base_resistance_at,check_house_path)
                    end
                end
            end
        end
        # Ordered action resolution: receipts are stamped at the end of this second.
        trade_work_wait && configured_trade_departure_guard!(plans,incidental_items,trade_workers,now,clock.day_us;relations,processing=!camp_calls)
        social_teaching_course && configured_teaching_runtime_execute!(processing_teacher,incidental_items,mb_maps,w,
            yaw,plans,social_training_frame,now;camp_inside,relations,
            visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting)
        facial_communication_repair && configured_facial_runtime_execute!(incidental_items,mb_maps,w,yaw,plans,now;
            relations,visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting)
        # Capture actual held displays before ordered actions; only actors that
        # execute their planned meeting action below may speak or learn.
        meeting_frame=symbol_requested_enabled ? configured_symbol_requested_runtime_frame(processing_teacher,incidental_items,w,foods,plans,yaw,now;
            visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting) :
            symbol_consensus_enabled ? configured_symbol_consensus_frame(processing_teacher,incidental_items,mb_maps,w,plans,yaw,now;
            visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting) :
            symbol_peer_meeting_enabled ? configured_symbol_meeting_frame(incidental_items,mb_maps,w,foods,plans,yaw,now;
                visual_obstacles=high,illumination=visual_illumination,lighting=local_lighting) : nothing
        meeting_receipts=symbol_meeting_enabled ? Dict{String,Any}() : nothing
        # Both species planned from the opening frame. Settle the common
        # ground before issuing the ordinary pickup receipts, even in sleep.
        island_life!==nothing && island_life_step!(island_life,tick_time,w,food,stock,plans)
        w.seconds=sec+1
        processing_teaching_receipts=processing_teaching ? Dict{String,Any}() : nothing
        for a in IDS
            if a in collapsed_ids
                predictability_enabled && predictability_result!(mb_maps[a],0.,now;collapsed=true)
                processing_teaching && configured_processing_teaching_interrupt!(mb_maps[a],loops[a]["observed_processing"],now,"collapsed";close=true)
                acquisition_finish!(mb_maps[a],"interrupted","collapsed")
                fishing_enabled && fishing_cancel!(foods,a,now,"collapsed")
                configured_collapse_tick!(mb_maps[a],w,a,counts,events,previous,now)
                continue
            end
            if a in sleeping_ids
                predictability_enabled && predictability_pause!(mb_maps[a],now;
                    home_evidence=configured_sleep_gate_active(learning[a],now,clock.day_us) ? "known_home_sleep" : nothing,
                    reason="sleep_started")
                processing_teaching && configured_processing_teaching_interrupt!(mb_maps[a],loops[a]["observed_processing"],now,"sleep";close=true)
                if a in capacity_sleep_ids
                    acquisition_finish!(mb_maps[a],"interrupted","sleep")
                    fishing_enabled && fishing_cancel!(foods,a,now,"sleep")
                    configured_capacity_sleep_tick!(mb_maps[a],w,a,counts,events,previous,now)
                    process_sleep!(a,now,day,"rest","performed")
                    continue
                end
                house_idle_enabled && (configured_house_state!(mb_maps[a])["sleep_ticks"]+=1)
                acquisition_finish!(mb_maps[a],"interrupted","sleep")
                fishing_enabled && fishing_cancel!(foods,a,now,"sleep")
                configured_sleep_gate_tick!(learning[a],w,a,counts,events,previous,now)
                embedded_rest_enabled && embedded_rest_feedback!(mb_maps[a]["embedded_rest"],get(learning[a]["sleep"]["external_gate"],"at_home",false),"rest","performed",now,clock.day_us)
                process_sleep!(a,now,day,"rest","performed")
                continue
            end
            if a in paused_ids
                predictability_enabled && predictability_pause!(mb_maps[a],now;reason="post_return_cognition_pause")
                processing_teaching && configured_processing_teaching_interrupt!(mb_maps[a],loops[a]["observed_processing"],now,"cognition_pause";close=true)
                acquisition_finish!(mb_maps[a],"interrupted","cognition_pause")
                fishing_enabled && fishing_cancel!(foods,a,now,"cognition_pause")
                configured_post_return_idle_tick!(mb_maps[a],w,a,counts,events,previous,phase,now)
                continue
            end
            if a in house_paused_ids
                predictability_enabled && predictability_pause!(mb_maps[a],now;home_evidence="known_house_arrival",reason="house_idle")
                processing_teaching && configured_processing_teaching_interrupt!(mb_maps[a],loops[a]["observed_processing"],now,"house_idle";close=true)
                acquisition_finish!(mb_maps[a],"interrupted","house_idle")
                configured_house_idle_tick!(configured_house_state!(mb_maps[a]),w,a,counts,events,previous,phase,now)
                continue
            end
            plan=plans[a];action=plan["action"];op="op:$now:$a";p=w.positions[a];before_yaw=yaw[a];status="performed"
            incidental_items!==nothing && configured_negotiation_wait!(incidental_items[a],incidental_items,w,plan,now;
                attending=peer->!(peer in sleeping_ids || peer in collapsed_ids),
                observation_context=negotiation_observation_context)
            get(plan,"purpose_family",nothing)!="food" && acquisition_finish!(mb_maps[a],"interrupted","parent_purpose_changed")
            if (wildlife!==nothing || island_life!==nothing) && !(a in focused_ids)
                wildlife_focus_state=mb_maps[a]["task_focus"];task_interrupt_record=get(wildlife_focus_state,"last_interrupt",nothing)
                if task_interrupt_record!==nothing && task_interrupt_record["us"]==now && task_interrupt_record["wake"] && !isempty(get(obs[a],"wildlife",Any[]))
                    wildlife_inspection_action_counts=get!(() -> D(),wildlife_focus_state,"motion_inspection_with_wildlife_actions")
                    wildlife_inspection_action_counts[action]=get(wildlife_inspection_action_counts,action,0)+1
                end
            end
            fishing_enabled && action!="fish" && fishing_cancel!(foods,a,now,"other_action")
            daily_cargo_before=w.inventory[a]
            food_remaining_observed=nothing
            processing_own_output=nothing
            repetition_before=w.bodies[a]
            frozen_prediction=harvest_sleep && action=="pickup" ? harvest_predict(harvest[a],sections[a]) : nothing
            leg=plan["purpose_family"] # Frozen selection-time parent, not post-drop load.
            delivered=String[]
            eaten_kind=0;meal_liking=nothing;aroma_kind=0
            # Exactly one body update per simulated second, including non-movement actions.
            if action=="climb"
                actual=climb_sample(w,a,yaw[a],plan["direction"],low,high,base_resistance_at)
                expected=climbs[a][plan["direction"]+1]
                yaw[a]=mod(yaw[a]+ANGLES[plan["direction"]+1]+180,360)-180
                s,c=sincos(deg2rad(yaw[a]))
                w.bodies[a],status,d,delta=step(w.bodies[a],"climb",w.inventory[a],actual["resistance"],actual["clear"])
                w.positions[a]=(p[1]+s*d,p[2]+c*d);distance[a]+=d
                g=climb_stats[a];g["attempts"]+=1;g["distance"]+=d
                status=="performed" && (g["performed"]+=1)
                comparable=expected["load"]==w.inventory[a] && expected["clear"]==actual["clear"] && expected["resistance"]==actual["resistance"]
                comparable && expected["expected_delta"]!=delta && (g["delta_mismatches"]+=1)
                push!(g["records"],D("source"=>op,"status"=>status,"height"=>actual["height"],"capacity"=>actual["capacity"],
                    "load"=>w.inventory[a],"resistance"=>actual["resistance"],"distance"=>d,"expected_delta"=>expected["expected_delta"],"actual_delta"=>delta))
                length(g["records"])>32 && popfirst!(g["records"])
            elseif action in ("walk","run")
                yaw[a]=mod(yaw[a]+get(plan,"approach_angle",ANGLES[plan["direction"]+1])+180,360)-180
                s,c=sincos(deg2rad(yaw[a]))
                span=get(plan,"approach_span",action=="run" ? 1.5*(1-w.bodies[a].damage) : .5)
                q=(p[1]+s*span,p[2]+c*span)
                clear=movement_clear(w,p,q,base_resistance_at)
                sample_span=get(plan,"approach_span",(action=="run" ? 1.5 : .5)*(1-w.bodies[a].damage))
                midpoint=(p[1]+s*sample_span/2,p[2]+c*sample_span/2)
                resistance=(action=="run" ? base_resistance_at : resistance_at)(midpoint)
                expected=(action=="run" ? moves[a]["run_rows"] : moves[a]["energy"]["rows"])[plan["direction"]+1]
                w.bodies[a],status,d,delta=step(w.bodies[a],action,w.inventory[a],resistance,clear)
                if action=="run"
                    g=run_stats[a];g["attempts"]+=1;g["distance"]+=d
                    status=="performed" && (g["performed"]+=1)
                    comparable=expected["load"]==w.inventory[a] && expected["clear"]==clear && expected["resistance"]==resistance
                    comparable && expected["expected_delta"]!=delta && (g["delta_mismatches"]+=1)
                    push!(g["records"],D("source"=>op,"status"=>status,"load"=>w.inventory[a],"resistance"=>resistance,
                        "distance"=>d,"expected_delta"=>deepcopy(expected["expected_delta"]),"actual_delta"=>delta,"comparable"=>comparable))
                    length(g["records"])>32 && popfirst!(g["records"])
                elseif ground_mode!="flat"
                    g=ground_stats[a];g["walks"]+=1
                    resistance>1.5 && (g["high_resistance_walks"]+=1)
                    # The observed clearance horizon is 1 unit, execution is at most .5.
                    # Compare matching clearance only; distinguish that geometric boundary.
                    comparable=!haskey(plan,"approach_angle") && expected["clear"]==clear && expected["load"]==w.inventory[a] && expected["resistance"]==resistance
                    match=comparable && expected["expected_delta"]==delta && expected["resistance"]==resistance
                    comparable && !match && (g["delta_mismatches"]+=1)
                    push!(g["records"],D("source"=>op,"load"=>w.inventory[a],"resistance"=>resistance,
                        "status"=>status,"expected_delta"=>deepcopy(expected["expected_delta"]),"actual_delta"=>delta,
                        "comparable"=>comparable,"matches"=>match))
                    length(g["records"])>32 && popfirst!(g["records"])
                end
                d=min(d,get(plan,"approach_span",d))
                w.positions[a]=(p[1]+s*d,p[2]+c*d);distance[a]+=d
                if haskey(plan,"entry_stride")
                    configured_entry_result!(configured_house_state!(mb_maps[a]),house_by_actor[a],w.positions[a],now,delta,status,q)
                elseif haskey(plan,"food_stride")
                    configured_food_stride_result!(mb_maps[a]["goal_arrival"]["food"],now,w.positions[a].-p,status,delta)
                end
            elseif action=="discard_food"
                disposal_home=food_store_access(house_stores,a,p,hypot(p[1]-spec.home[1],p[2]-spec.home[2])<=1.25)
                status=mb_simulation ? food_discard_observed!(mb_maps[a],foods,w,cargo,stores,facilities,a,plan["food_kind"],plan["food_quality"],disposal_home,shared_stores,op,now,clock.day_us) :
                    food_discard!(foods,w,cargo,stores,facilities,a,plan["food_kind"],plan["food_quality"],disposal_home,shared_stores,op,now)
                shared_stores && (shared=sum(foods.shared))
                w.bodies[a],_,_,_=step(w.bodies[a],"rest",w.inventory[a])
            elseif action=="inspect_food"
                k=plan["food_kind"]
                available=k in foods.inventory[a]
                status=available ? (RDLBody.food_edible(k) ? "food_usable" : "food_rejected") : "no_ingredient"
                available && food_condition_result!(mb_maps[a],k,RDLBody.food_edible(k),now)
                w.bodies[a],_,_,_=step(w.bodies[a],"rest",w.inventory[a])
            elseif action=="observe_salt_sample"
                status=configured_observe_salt_sample!(mb_maps[a],items)
            elseif action=="taste_item"
                status=item_taste!(items,mb_maps[a],w,spec.home,a,plan["item_id"],now)
                w.bodies[a],_,_,_=step(w.bodies[a],"rest",w.inventory[a])
            elseif action in ITEM_ACTIONS
                receipt=configured_negotiation_execute!(items,shared_stores ? nothing : foods,w,stores,spec.home,incidental_items,a,op,action,now;
                    attending=peer->!(peer in sleeping_ids || peer in collapsed_ids),
                    observation_context=negotiation_observation_context,
                    future_agreement_id=get(plan,"future_agreement_id",nothing),
                    item_id=get(plan,"item_id",0),target=get(plan,"target",nothing),offer_id=get(plan,"offer_id",nothing),
                    give_items=get(plan,"give_items",Int[]),want_items=get(plan,"want_items",Int[]),
                    give_food=get(plan,"give_food",[0,0,0,0]),want_food=get(plan,"want_food",[0,0,0,0]))
                # Item acquisition must never count as food acquisition.
                status="item_"*receipt["status"]
                configured_fishing_tool_result!(mb_maps[a],plan,receipt,now)
                camp_calls && configured_camp_trade_result!(incidental_items,a,receipt,now;items)
                trade_start_record!(states[a],action,receipt["status"],now,clock.day_us,op)
                haskey(plan,"item_social_role") && item_social_executed!(incidental_items[a],plan,receipt;
                    relation=relations===nothing ? nothing : relations[a])
                trade_success_training && configured_trade_runtime_receipt!(processing_teacher,a,plan,receipt,now)
                w.bodies[a],_,_,_=step(w.bodies[a],"rest",w.inventory[a])
            elseif action in ("trade_offer","trade_accept","trade_decline")
                error("legacy food-only trade action is not supported in normal LW")
            elseif action=="fish"
                tool_ready=fishing_tool_available(items,a,fishing_rod_item_id)
                w.bodies[a],work_status,_,_=step(w.bodies[a],tool_ready ? "fish" : "rest",w.inventory[a])
                !tool_ready && (work_status="worked")
                if work_status=="worked"
                    status=fishing_tick!(foods,w,cargo,food,stock,a,plan["food_ref"]+1,now,op;items,required_rod=fishing_rod_item_id)
                    configured_fishing_tool_result!(mb_maps[a],plan,status,now)
                    if mb_simulation
                        mb_maps[a]["game_skill_mbs"]=get(foods.game.skills,a,D())
                    end
                else
                    fishing_cancel!(foods,a,now,"body_limited");status=work_status
                end
            elseif action=="process_food"
                raw_index=foods===nothing ? nothing : findfirst(k->RDLBody.FOOD_PROCESS_OUTPUT[k]!=0 && (get(plan,"food_kind",0)==0 || k==plan["food_kind"]),foods.inventory[a])
                facility=raw_index===nothing ? nothing : food_facility_for(facilities,p,foods.inventory[a][raw_index])
                processing_input_kind=raw_index===nothing ? get(plan,"food_kind",nothing) : Int(foods.inventory[a][raw_index])
                legal=food_processing_enabled && facility!==nothing
                if legal
                    plan["food_facility_id"]=facility.id
                    aroma_kind=get(plan,"salt_id",nothing)!==nothing ? RDLBody.SALTED_FISH : RDLBody.FOOD_PROCESS_OUTPUT[foods.inventory[a][raw_index]]
                    w.bodies[a],work_status,_,_=step(w.bodies[a],"process_food",w.inventory[a])
                    status=work_status=="worked" ? food_process!(foods,a;kind=Int(foods.inventory[a][raw_index]),salt_id=get(plan,"salt_id",nothing),items,now) : work_status
                    status=="processed" && (processing_own_output=RDLBody.FOOD_APPEARANCE[foods.inventory[a][raw_index]])
                    if mb_simulation && foods.game.enabled
                        mb_maps[a]["game_skill_mbs"]=get(foods.game.skills,a,D())
                    end
                else
                    status="preparation_unavailable"
                end
                future_products && configured_work_symbol_result!(incidental_items[a],action,status,op,
                    now+1_000_000;input=processing_input_kind,output=legal ? Int(aroma_kind) : nothing)
            elseif action in ("eat","request","give","refuse","warn","withdraw","wait")
                premeal=w.bodies[a]
                meal_index=foods===nothing || action!="eat" ? 1 : food_meal_index(foods,a,guts===nothing ? nothing : guts[a],body_energy(premeal),get(plan,"food_kind",0);quality=get(plan,"food_quality",0))
                actual_kind=foods===nothing ? meal_kind : meal_index>0 && action=="eat" ? Int(foods.inventory[a][meal_index]) : 0
                # Bind delivery to the selected food, just as eating binds to its
                # selected kind. Missing goods are not replaced by the first lot.
                aid_selected_kind=get(plan,"food_kind",0)
                aid_delivery_index=action=="give" && foods!==nothing && aid_selected_kind>0 ?
                    something(findfirst(==(aid_selected_kind),foods.inventory[a]),0) : 1
                delivered_kind=nothing
                if action=="eat" && (meal_index==0 || (guts!==nothing && !can_ingest(guts[a])))
                    r=D("status"=>meal_index==0 ? "no_edible_food" : "gut_full")
                elseif action=="give" && aid_delivery_index==0
                    r=D("status"=>"unavailable")
                else
                    delivered_kind=action=="give" && w.inventory[a]>0 ? (foods===nothing ? meal_kind : Int(foods.inventory[a][aid_delivery_index])) : nothing
                    r=communicate!(w,a,op,action,get(plan,"target",nothing),get(plan,"reply_to",nothing);food_kind=delivered_kind,unsolicited=get(plan,"visual_aid",false) && get(plan,"reply_to",nothing)===nothing)
                end
                status=r["status"]
                if relations!==nothing && action in ("give","refuse") && get(plan,"target",nothing)!==nothing
                    social_relation_event!(relations[a],plan["target"],"aid_given",op,now;
                        outcome=action=="refuse" && status=="expressed" ? "refuse" : status,context=get(plan,"context",nothing))
                    if get(plan,"visual_aid",false) && get(plan,"reply_to",nothing)===nothing && status=="transferred"
                        receiver=plan["target"]
                        received_values=food_aid_values(w.bodies[receiver],guts===nothing ? nothing : guts[receiver],foods===nothing ? Int[] : foods.inventory[receiver];map=mb_simulation ? mb_maps[receiver] : nothing,kitchen=food_kitchen(receiver))
                        social_relation_event!(relations[receiver],a,"aid_received",a*":"*op,now;
                            outcome="given",value=received_values[delivered_kind],food_kind=delivered_kind,context=food_social_context(w.bodies[receiver]))
                    end
                end
                if status=="ate"
                    quality=foods===nothing ? 2 : food_quality(foods,a,meal_index)
                    quality_bonus=game_food_bonus(actual_kind,quality)
                    meal_fresh_context=food_fresh_context(actual_kind,foods===nothing ? nothing : food_prepared_us(foods,a,meal_index),now)
                    meal_fresh_bonus=meal_fresh_context===nothing ? 0. : meal_fresh_context.bonus
                    liking=FOOD_LIKING[actual_kind]+quality_bonus+meal_fresh_bonus
                    if guts!==nothing
                        w.bodies[a]=premeal # food transfer stays committed; energy waits for digestion
                        liking=food_fresh_ingest!(mb_simulation ? mb_maps[a] : nothing,guts[a],actual_kind,quality,body_energy(premeal),now;
                            prepared_us=foods===nothing ? nothing : food_prepared_us(foods,a,meal_index))
                    end
                    deleteat!(cargo[a],meal_index)
                    if foods!==nothing
                        food_remove!(foods,a,meal_index)
                        food_record_meal!(foods,a,actual_kind,liking,now;quality)
                        if actual_kind==RDLBody.COOKED_SHELLFISH
                            items=item_meal_shell!(items,spec,w,foods,a,op,now)
                        end
                    end
                    eaten_kind=actual_kind;meal_liking=liking
                    if mb_simulation
                        guts===nothing && food_remember_taste!(mb_maps[a],actual_kind,quality,liking,now;fresh_context=meal_fresh_context,fresh_liking=meal_fresh_bonus)
                        get(spec,:food_aroma,false) && food_aroma_learn!(mb_maps[a],actual_kind,quality)
                    end
                elseif status=="transferred"
                    push!(cargo[plan["target"]],cargo[a][aid_delivery_index])
                    deleteat!(cargo[a],aid_delivery_index)
                    foods!==nothing && food_give!(foods,a,plan["target"],aid_delivery_index)
                    assisted_record=configured_assisted_feeding!(w,foods,guts,cargo,a,plan["target"],op,delivered_kind,now;
                        enabled=get(spec,:assisted_feeding,CONFIGURED_ASSISTED_FEEDING.enabled),map=mb_simulation ? mb_maps[plan["target"]] : nothing)
                    if assisted_record!==nothing
                        if foods!==nothing && delivered_kind==RDLBody.COOKED_SHELLFISH
                            items=item_meal_shell!(items,spec,w,foods,plan["target"],op,now)
                        end
                        counts[a]["assisted_feed"]=get(counts[a],"assisted_feed",0)+1
                        push!(events,merge(assisted_record,D("actor"=>a,"target"=>plan["target"],"action"=>"assist_feed",
                            "phase"=>phase,"purpose_family"=>get(plan,"purpose_family",nothing),"method"=>"assisted_feeding",
                            "selection_mode"=>"configured","direction"=>nothing,"route"=>nothing,"landmark_color"=>nothing)))
                    end
                end
                results[a]=social_result_window(results[a],states[a]["pending"],op,r)
                if action!="eat"
                    w.bodies[a],_,_,_=step(w.bodies[a],"rest",w.inventory[a])
                end
            else
                w.bodies[a],_,_,_=step(w.bodies[a],"rest",w.inventory[a])
                if action in ("drop","recover")
                    status=cargo_transfer!(dropped,w,cargo,food,stock,a,op,now,action;index=action=="recover" ? plan["food_ref"]+1 : 0)
                    foods!==nothing && food_track_cargo!(foods,dropped,food,a,op,action,status,action=="recover" ? plan["food_ref"]+1 : 0)
                elseif action=="scan"
                    get(plan,"method",nothing)=="inspect_store" && store_odor_inspect!(mb_maps[a],foods,a,now,clock.day_us;shared_stores)
                    yaw[a]=mod(yaw[a]+get(plan,"scan_angle",60)+180,360)-180
                    if (get(spec,:configured_identity_calls,false) || get(spec,:meeting_name_calls,false)) && (get(plan,"identity_answer",false) || haskey(plan,"identity_call_name"))
                        configured_identity_call_execute!(relations,w,a,plan,spec.peer_identity_roster,now)
                    end
                    get(plan,"home_distance_confirm",false) && (mb_maps[a]["home_distance"]["scan_selected"]+=1)
                elseif action=="pickup"
                    j=plan["food_ref"]+1;f=food[j]
                    legal=island_life===nothing ?
                        (!fishing_site(f) && stock[j]>0 && hypot(f.x-p[1],f.z-p[2])<=1.25 && food_segment_clear(p,food_point(f),f,w.obstacles)) :
                        island_life_receive!(island_life,a,j)
                    if legal
                        island_life===nothing && (stock[j]-=1)
                        if seasonal_trees && stock[j]==0 && site_food_kind(f)==RDLBody.FRUIT_FOOD && !get(f,:berry,false)
                            refresh_crowns=true
                        end
                        w.inventory[a]+=1
                        push!(cargo[a],op)
                    end
                    legal && foods!==nothing && food_pickup!(foods,a,j,f)
                    status=legal ? "picked_up" : "not_found"
                elseif action in ("deposit","retrieve")
                    legal=food_store_access(house_stores,a,p,hypot(p[1]-spec.home[1],p[2]-spec.home[2])<=1.25)
                    if legal && action=="deposit"
                        observer_unloaded_amount=w.inventory[a]
                        if foods!==nothing
                            if mb_simulation
                                food_deposit_observed!(mb_maps[a],foods,a,shared_stores,now,clock.day_us)
                            else
                                food_deposit!(foods,a,shared_stores)
                            end
                        end
                        daily_delivery_enabled && configured_daily_delivery_deposit!(mb_maps[a]["configured_daily_delivery"],w.inventory[a],now,clock.day_us)
                        delivered=String[id for id in cargo[a] if id!==nothing];empty!(cargo[a])
                        if shared_stores
                            shared+=w.inventory[a];storage_stats["deposited"]+=w.inventory[a]
                        else
                            stores[a]+=w.inventory[a]
                        end
                        w.inventory[a]=0
                        home_activity_unload!(storage_stats["home_activity"],a,observer_unloaded_amount,w.positions[a],now+1_000_000,clock.day_us)
                        if haskey(house_stores,a) && observer_unloaded_amount>0
                            configured_house_transition!(configured_house_state!(mb_maps[a]),"travelling","stored",now+1_000_000)
                        end
                    elseif legal && (shared_stores ? shared : stores[a])>0 &&
                            food_can_retrieve(foods,a,shared_stores,get(plan,"food_kind",0))
                        foods!==nothing && food_retrieve!(foods,a,shared_stores,guts===nothing ? nothing : guts[a],body_energy(w.bodies[a]);kind=get(plan,"food_kind",0),quality=get(plan,"food_quality",0))
                        # A retrieved portion has moved. Do not also count it as
                        # remembered stock on departure before the next poll.
                        harvest_intake_enabled && food_condition_observe!(mb_maps[a],foods.inventory[a],
                            shared_stores ? foods.shared : foods.personal[a],true,now,clock.day_us;
                            foods,actor=a,shared_stores,force=true,reschedule=false,evidence="after_retrieve")
                        if shared_stores
                            shared-=1;storage_stats["taken"]+=1
                        else
                            stores[a]-=1
                        end
                        w.inventory[a]+=1
                        push!(cargo[a],nothing)
                    else
                        status="unavailable"
                    end
                end
            end
            get(plan,"visual_aid",false) && visual_aid_executed!(relations[a],plan,status;now)
            haskey(plan,"gradient_source") && gradient_result!(relations===nothing ? nothing : relations[a],plan["gradient_source"],status;actual=status=="transferred" ? 1. : 0.,now)
            if shared_stores && action in ("deposit","retrieve")
                push!(storage_stats["records"],D("actor"=>a,"operation"=>op,"action"=>action,"status"=>status,"stock_after"=>shared))
                length(storage_stats["records"])>32 && popfirst!(storage_stats["records"])
            end
            if get(plan,"incidental_item",false)
                incidental_item_result!(incidental_items[a],plan,status,max(0.,body_energy(repetition_before)-body_energy(w.bodies[a])),now)
            end
            if embedded_rest_enabled
                h=homes[a]
                embedded_rest_feedback!(mb_maps[a]["embedded_rest"],h!==nothing && h["distance"]<=1.25,
                    action,status,now,clock.day_us)
            end
            if ground_wear && action=="walk" && status=="performed"
                tread!(wear,op,a,p,w.positions[a],wear_offset+now;walkable=dry)
            end
            if camp_calls && configured_camp_trade_busy(incidental_items[a])
                camp_trade_motion!(incidental_items[a],social_views===nothing ? nothing : get(social_views,a,nothing),now,
                    w.positions[a][1]-p[1],w.positions[a][2]-p[2],before_yaw,yaw[a])
            end
            if ground_continuity
                dx=w.positions[a][1]-p[1];dz=w.positions[a][2]-p[2];sn,cs=sincosd(before_yaw)
                ground_receipts[a]=D("actor"=>a,"source"=>"ob:$now:$a","operation"=>op,
                    "action"=>action,"status"=>status,
                    "before_us"=>now,"after_us"=>now+1_000_000,"forward"=>dx*sn+dz*cs,"right"=>dx*cs-dz*sn,"yaw"=>yaw[a]-before_yaw)
                mb_simulation && mb_search_frontier_step!(mb_maps[a],ground_receipts[a],plan)
                search_patch_enabled && haskey(plan,"frontier_goal") &&
                    mb_patch_receipt!(mb_maps[a],plan,ground_receipts[a],body_energy(repetition_before)-body_energy(w.bodies[a]))
            end
            if continuous_safety && get(plan,"safety",false)
                safety[a]["accepted"]=true
                safety[a]["body_result"]=(action=action,status=status,yaw=mod(yaw[a]-before_yaw+180,360)-180)
            end
            sleep_maintenance && record_sleep_use!(action_models[a],plan,op,status)
            @assert all(length(cargo[x])==w.inventory[x] for x in IDS)
            max_radius[a]=max(max_radius[a],hypot(w.positions[a][1]-spec.home[1],w.positions[a][2]-spec.home[2]))
            if landmark_routes && !(a in focused_ids) && !get(plan,"safety",false)
                near=homes[a]!==nothing && homes[a]["distance"]<=1.25
                route_result!(routes[a],landmarks[a],op,action,status,leg,near,get(plan,"route",nothing);delivered=delivered,relational=relation_field)
            end
            if phase=="night"
                process_sleep!(a,now,day,action,status)
                sleep_location=house_idle_enabled ? hypot(w.positions[a][1]-house_by_actor[a].x,w.positions[a][2]-house_by_actor[a].z)<=house_by_actor[a].radius : homes[a]!==nothing && homes[a]["distance"]<=1.25
                get(spec,:sleep_external_gate,true) && action=="rest" && status=="performed" && configured_sleep_gate_enter!(learning[a],now,clock.day_us;at_home=sleep_location && !(a in house_woken_ids))
            end
            general_sleep && !(a in focused_ids) && remember_general!(general[a],a,op,action,status,get(plan,"target",nothing),phase,now+1_000_000;context=contexts[a],direction=get(plan,"direction",nothing),retain=sleep_retention)
            if harvest_sleep && action=="pickup"
                harvest_pending[a]=(op=op,before=deepcopy(sections[a]),status=status,executed=now+1_000_000,
                    prediction=frozen_prediction,position=p,yaw=yaw[a])
            end
            mb_simulation && mb_record!(mb_maps[a],get(plan,"configured_observation",false) ? merge(plan,D("purpose_family"=>nothing)) : plan,status,body_energy(repetition_before)-body_energy(w.bodies[a]),now;turn=wrap_angle(yaw[a]-before_yaw),distance=hypot(w.positions[a][1]-p[1],w.positions[a][2]-p[2]))
            if social_teaching_course && get(plan,"learning_parent",false)
                learning_parent_step!(mb_maps[a],plan["parent_key"],now+1_000_000;
                    elapsed=1.,energy=max(0.,body_energy(repetition_before)-body_energy(w.bodies[a])),
                    stage=get(plan,"learning_stage","listen"))
            end
            trade_success_training && configured_trade_runtime_step!(processing_teacher,incidental_items,a,plan,now+1_000_000;
                energy=max(0.,body_energy(repetition_before)-body_energy(w.bodies[a])))
            if repetition_pressure && !(a in focused_ids)
                method=get(plan,"method",nothing)
                # Protected/automatic actions break the chain; no forced wake-up.
                active=phase in ("exploration","return") && method!==nothing
                view=(phase,leg,Tuple((r["clear"],r["status"]) for r in moves[a]["energy"]["rows"]),Tuple((f["appearance"],round(f["distance"];digits=1)) for f in moves[a]["visible"]))
                b=w.bodies[a]
                changed=w.positions[a]!=p || b.strain<repetition_before.strain-1e-9 || b.burst>repetition_before.burst+1e-9 || status in ("picked_up","recovered","dropped","ate","transferred")
                repetition_result!(repetitions[a],op,now+1_000_000,active ? method : nothing,view;changed=changed)
            end
            if haskey(pending,a) && pending[a].status=="unexecuted"
                pending[a].source=="op:$now:$a" || error("pending_execution_binding")
                pending_movement=get(pending[a],:movement_forecast,nothing)
                if pending_movement!==nothing && pending_movement["action"]!=action
                    pending[a]=merge(pending[a],(movement_forecast=nothing,))
                end
                pending_cue=get(pending[a],:cue_forecast,nothing)
                if pending_cue!==nothing && pending_cue.action!=action
                    pending[a]=merge(pending[a],(cue_forecast=nothing,))
                end
                pending[a]=merge(pending[a],(status=status,moved=w.positions[a]!=p,))
            end
            if exploration_horizon
                observed_status=status=="performed" ? (action in ("walk","run","climb") && w.positions[a]!=p ? "moved" : action=="scan" ? "turned" : action=="rest" ? "waited" : status) : status
                horizon_result!(horizons[a],a,op,phase,observed_status,status in ("picked_up","recovered"))
                startswith(get(plan,"method",""),"horizon_") && (horizons[a]["selections"]+=1)
            end
            if experience_bundles && !(a in focused_ids)
                use_bundles!(bundles[a],get(plan,"bundle_trace",nothing),get(plan,"method",nothing),status)
                bundle_credit && admit_bundle_credit!(bundles[a],get(plan,"bundle_trace",nothing),get(plan,"method",nothing),status,plan["bundle_parent"],op)
                remember_bundle!(bundles[a],D("actor"=>a,"operation"=>op,"capture_us"=>now,"executed_us"=>now+1_000_000,
                    "context"=>bundle_contexts[a],"phase"=>phase,"action"=>action,"outcome"=>status,"method"=>get(plan,"method",nothing)))
            end
            if selection_trails
                bt=get(plan,"bundle_trace",nothing);refs=bt===nothing ? String[] : bt["contributors"]
                use_trail!(trails[a],a,op,get(plan,"trail_trace",nothing),get(plan,"method",nothing),status,plan["trail_parent"].energy,plan["trail_parent"].H,refs)
            end
            configured_observation_enabled && tick_time.first_day && configured_observation_record!(observation_states[a],mb_maps[a],w.positions[a],action,now,clock.day_us)
            goal_arrival_enabled && action in ("pickup","recover","fish") && status in ("picked_up","recovered") && goal_arrival_update!(mb_maps[a]["goal_arrival"]["food"],nothing,nothing,0.,now+1_000_000;completed=true)
            configured_camp_experience && tick_time.first_day && configured_camp_place_rest!(mb_maps[a]["place_mb"],observation_states[a]["camp_landmark"],loops[a]["home"],plan,status,homes[a]!==nothing && homes[a]["distance"]<=1.25,now)
            counts[a][action]=get(counts[a],action,0)+1
            if symbol_requested_enabled && get(plan,"configured_rule",nothing)=="symbol_requested_meeting"
                configured_symbol_requested_runtime_receipt!(incidental_items[a],plan,status,now)
                meeting_receipts[a]=(action=action,status=status,method=get(plan,"method",nothing))
            elseif symbol_meeting_enabled && get(plan,"configured_rule",nothing)=="symbol_meeting"
                configured_symbol_meeting_receipt!(incidental_items[a],plan,status,now)
                meeting_receipts[a]=(action=action,status=status,method=get(plan,"method",nothing))
            elseif symbol_consensus_enabled && get(plan,"configured_rule",nothing)=="symbol_consensus_meeting"
                configured_symbol_consensus_receipt!(incidental_items[a],plan,status,now)
                meeting_receipts[a]=(action=action,status=status,method=get(plan,"method",nothing))
            end
            # Contact sensing happens immediately after this actor's action, before
            # the next actor can change stock. Never read distant/occluded stock.
            if mb_simulation && action in ("pickup","recover")
                j=get(plan,"food_ref",-1)+1
                if 1<=j<=length(food)
                    f=food[j]
                    if !fishing_site(f) && hypot(f.x-p[1],f.z-p[2])<=1.25 && food_segment_clear(p,food_point(f),f,w.obstacles)
                        food_remaining_observed=stock[j]
                    end
                end
            end
            if get(spec,:food_aroma,false) && mb_simulation && foods!==nothing
                food_aroma_update!(observation_states[a],mb_maps[a],action,status,eaten_kind>0 ? eaten_kind : aroma_kind,foods.inventory[a],now)
            end
            fishing_training && configured_fishing_training_result!(mb_maps[a]["fishing_training"],action,status,eaten_kind,
                hypot(w.positions[a][1]-spec.home[1],w.positions[a][2]-spec.home[2])<=1.25,now+1_000_000;liking=meal_liking)
            one_day_tasting && configured_one_day_tasting_result!(mb_maps[a],plan,status,eaten_kind,now+1_000_000;liking=meal_liking)
            processing_teaching && configured_processing_teaching_taste_result!(mb_maps[a],plan,status,eaten_kind,now+1_000_000;liking=meal_liking)
            if processing_teaching && configured_processing_teaching_active(mb_maps[a])
                processing_teaching_receipts[a]=(plan=plan,status=status,output=processing_own_output,before_energy=body_energy(repetition_before))
            end
            acorn_quest && configured_acorn_quest_result!(mb_maps[a]["training_quest"],action,status,now+1_000_000;
                kind=action=="pickup" && status=="picked_up" ? foods.site_kinds[plan["food_ref"]+1] : eaten_kind,
                source=action=="pickup" && status=="picked_up" ? op : nothing,delivered=delivered,liking=meal_liking)
            if acquisition_enabled && !(fishing_training && configured_fishing_training_active(mb_maps[a]["fishing_training"]) && !configured_fishing_tool_blocked(mb_maps[a]))
                acquisition=get(get(mb_maps[a],"acquisition",D()),"choice",nothing)
                if acquisition!==nothing && get(plan,"purpose_family",nothing)=="food" && (!(action in ("fish","pickup")) || get(plan,"food_ref",nothing)==acquisition["ref"]) && action in ("fish","pickup","walk","run","scan") && status!="fishing_tool_missing"
                    harvest_intake_enabled && status=="picked_up" && action in ("fish","pickup") &&
                        harvest_intake_pickup!(mb_maps[a],a,choice_seed,now;
                            gut=guts===nothing ? nothing : guts[a],day_us=clock.day_us)
                    daily_delivery_enabled && mb_daily_acquisition!(mb_maps[a],acquisition,now)
                    acquisition_result!(mb_maps[a],acquisition["technique"],acquisition["ref"],get(acquisition,"acquire_seconds",acquisition["seconds"]),1.,status=="picked_up";sensitivity=mb_maps[a]["sensitivity"]["delay"],now,
                        energy=body_energy(repetition_before)-body_energy(w.bodies[a]))
                    if action=="fish" && status=="fishing_unavailable"
                        acquisition_finish!(mb_maps[a],"failed","fishing_unavailable")
                        fishing_arrival_state=mb_maps[a]["goal_arrival"]["food"]
                        fishing_arrival_state["mode"]="search";fishing_arrival_state["target"]=nothing
                    end
                end
                if action=="fish" && status=="fishing_tool_missing"
                    # A lost prerequisite is not evidence of an unproductive site.
                    acquisition_finish!(mb_maps[a],"interrupted","tool_missing")
                end
            end
            harvest_intake_enabled && action=="deposit" && status=="performed" && harvest_intake_unloaded!(mb_maps[a])
            daily_delivery_enabled && !get(plan,"learning_parent",false) && mb_daily_result!(mb_maps[a],plan,status,now,
                body_energy(repetition_before)-body_energy(w.bodies[a]),daily_cargo_before;
                acquired_source=isempty(cargo[a]) ? nothing : last(cargo[a]),delivered_sources=delivered)
            predictability_enabled && predictability_result!(mb_maps[a],body_energy(repetition_before)-body_energy(w.bodies[a]),now;
                plan,status,home_evidence=action=="rest" && status=="performed" &&
                    configured_sleep_gate_active(learning[a],now,clock.day_us) ? "known_home_sleep" : nothing)
            post_return_meal && configured_return_meal_record!(mb_maps[a],action,status,
                food_store_access(house_stores,a,w.positions[a],hypot(w.positions[a][1]-spec.home[1],w.positions[a][2]-spec.home[2])<=1.25),now+1_000_000,clock.day_us)
            trade_idle && status=="ate" && haskey(mb_maps[a],"configured_trade_idle") && (mb_maps[a]["configured_trade_idle"]["ready"]=false)
            food_desire && food_desire_result!(mb_maps[a],plan,status,eaten_kind,meal_liking,now+1_000_000)
            mb_simulation && action in ("pickup","recover") && mb_food_contact!(mb_maps[a],plan,status,
                food_remaining_observed,now+1_000_000,op)
            facial_communication_repair && configured_facial_runtime_action_result!(incidental_items[a],plan,status,now)
            task_focus_record!(mb_maps[a]["task_focus"],plan,status,w.bodies[a],w.positions[a],yaw[a],phase,now,w.inventory[a],homes[a];enabled=focus_enabled,rest_enabled=get(spec,:rest_task_focus,true),pending_wait=states[a]["pending"])
            sig=(phase,leg,action,get(plan,"target",nothing),status,get(plan,"method",nothing),get(plan,"direction",nothing),get(plan,"selection_mode",nothing),get(plan,"configured_rule",nothing))
            if get(previous,a,nothing)!=sig || get(plan,"incidental_item",false)
                push!(events,D("us"=>now,"actor"=>a,"phase"=>phase,"purpose_family"=>leg,"action"=>action,"status"=>status,"target"=>get(plan,"target",nothing),
                    "method"=>get(plan,"method",nothing),"direction"=>get(plan,"direction",nothing),"selection_mode"=>get(plan,"selection_mode",nothing),
                    "route"=>get(plan,"route",nothing),"landmark_color"=>get(plan,"landmark_color",nothing),"configured_rule"=>get(plan,"configured_rule",nothing)))
                action=="process_food" && (events[end]["food_facility_id"]=get(plan,"food_facility_id",nothing))
                if get(plan,"incidental_item",false)
                    events[end]["incidental_item"]=true;events[end]["item_id"]=plan["item_id"]
                end
                if get(plan,"fishing_tool",false)
                    events[end]["fishing_tool"]=true;events[end]["tool_role"]=plan["tool_role"]
                    events[end]["item_id"]=get(plan,"item_id",fishing_rod_item_id)
                end
                previous[a]=sig
            end
        end
        facial_communication_repair && configured_facial_runtime_after_actions!(incidental_items)
        if symbol_requested_enabled
            configured_symbol_requested_runtime_finish!(processing_teacher,incidental_items,meeting_frame,meeting_receipts,now)
        elseif symbol_consensus_enabled
            configured_symbol_consensus_finish!(processing_teacher,incidental_items,meeting_frame,meeting_receipts,now)
        elseif symbol_peer_meeting_enabled
            configured_symbol_meeting_finish!(incidental_items,meeting_frame,meeting_receipts,now)
        end
        wildlife!==nothing && LWGrazing.advance!(wildlife,sec)
        advance_physiology!(w,metabolism,guts,food_body;plans,sleeping_ids)
        if processing_teaching
            for a in IDS
                haskey(processing_teaching_receipts,a) || continue
                teaching_receipt=processing_teaching_receipts[a]
                configured_processing_teaching_result!(mb_maps[a],loops[a]["observed_processing"],teaching_receipt.plan,teaching_receipt.status,teaching_receipt.output,
                    teaching_receipt.before_energy-body_energy(w.bodies[a]),now+1_000_000)
            end
        end
        unavailable=island_life===nothing ? 0 : island_life_audit!(island_life,stock)
        unavailable_fruit=island_life===nothing ? 0 : island_life.fruit_lost +
            (hasproperty(island_life,:berry_lost) ? island_life.berry_lost[] : 0)
        @assert shared+sum(stock)+sum(values(w.inventory))+sum(values(stores))+w.consumed+food_waste_total(foods)+unavailable==initial+replenished
        foods!==nothing && food_audit!(foods,w,stock,shared,stores;unavailable_acorns=unavailable-unavailable_fruit,unavailable_fruit)
        # In food-only scenes shells cannot move between meals. Verify the
        # complete ledger at day close, before the snapshot/checkpoint.
        items!==nothing && (scene_items_enabled || tick_time.closes_day) && item_audit!(items,w;foods)
        for observer_actor in IDS
            home_activity_position!(storage_stats["home_activity"],observer_actor,w.positions[observer_actor],spec.home,w.inventory[observer_actor],now+1_000_000,clock.day_us)
        end
        if island_life!==nothing && get(island_life,:observe_tick,nothing)!==nothing
            island_life.observe_tick(tick_time,w,previous,island_life.receipts,storage_stats["home_activity"],cargo)
        end
        predictability_diagnostics && predictability_activity_tick!(storage_stats["predictability_activity"],w.positions,spec.home,camp_radius,
            w.inventory,plans,phase,now,clock.day_us;collapsed=collapsed_ids,sleeping=sleeping_ids,paused=paused_ids,house_paused=house_paused_ids,focused=focused_ids)
        if tick_time.closes_day
            if harvest_intake_enabled
                for a in IDS
                    harvest_intake_close!(mb_maps[a],guts===nothing ? nothing : guts[a],now+1_000_000)
                end
            end
            if processing_teaching && tick_time.first_day
                configured_processing_teacher_close!(processing_teacher,now+1_000_000)
                foreach(a->configured_processing_teaching_interrupt!(mb_maps[a],loops[a]["observed_processing"],now+1_000_000,"day_ended";close=true),IDS)
            end
            one_day_tasting && tick_time.first_day && foreach(m->configured_one_day_tasting_close!(m,now+1_000_000),values(mb_maps))
            foods!==nothing && (shared=food_expire_fish!(foods,w,cargo,food,stock,stores,shared,div(now+1_000_000,clock.day_us)))
            for a in IDS
                (a in collapsed_ids || configured_collapse_active(w.bodies[a];enabled=get(spec,:collapse_cognition_gate,true))) && continue
                configured_observation_enabled && tick_time.first_day && configured_observation_finish!(observation_states[a],mb_maps[a])
                !(a in sleeping_ids) && integrate(a,now+1_000_000,observe(w,a))
                cycle=learning[a]["sleep"]["cycle"]
                relations===nothing && (states[a]=consolidate_social(states[a],merge(copy(cycle),D("formation_us"=>now+1_000_000)),a))
            end
            # 暫定固定: once per day, read retained owner memories without new
            # perception. Collapsed actors cannot write/name. No simulated work
            # duration or reward is assigned; configured adapter owns selection.
            symbol_diary_daily=symbol_diary_enabled ? D(a=>configured_symbol_diary_finish!(
                incidental_items[a],mb_maps[a],general[a],length(daily)+1,clock.day_us;
                can_write=!(a in collapsed_ids || configured_collapse_active(w.bodies[a];
                    enabled=get(spec,:collapse_cognition_gate,true)))) for a in IDS) : nothing
            push!(daily,D("physical"=>physical(),"sleep"=>deepcopy(learning),"counts"=>deepcopy(counts),
                "shared_stock"=>shared,"ground"=>sum(stock),"consumed"=>w.consumed,"discarded_food"=>food_waste_total(foods),"replenished_food"=>replenished))
            daily[end]["home_activity"]=home_activity_snapshot(storage_stats["home_activity"])
            symbol_diary_daily!==nothing && (daily[end]["symbol_diary"]=symbol_diary_daily)
            if symbol_diary_teacher_api
                # 暫定固定: a virtual day-end classroom, no teleport or extra
                # nutrition/time cost. Public presentation and actual owner-local
                # confirmation precede adoption; the API proposes names only.
                symbol_diary_meeting_eligible=a->!(a in collapsed_ids || configured_collapse_active(
                    w.bodies[a];enabled=get(spec,:collapse_cognition_gate,true))) && body_alive(w.bodies[a])
                symbol_diary_meeting_row=configured_symbol_diary_meeting_finish!(processing_teacher,
                    incidental_items,daily,length(daily),clock.day_us;eligible=symbol_diary_meeting_eligible,
                    propose=(presentations,published_names;profile)->configured_symbol_teacher_propose(
                        presentations,published_names;profile,allow_new_combinations=symbol_diary_combinations,
                        output_dir=ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"],
                        model=get(spec,:symbol_diary_teacher_model,CONFIGURED_SYMBOL_TEACHER_MODEL)))
                if symbol_diary_meeting_row!==nothing
                    daily[end]["symbol_diary_meeting"]=symbol_diary_meeting_row
                    # 暫定固定: scene.symbol_diary_teacher_minutes=false by default.
                    # Only the completed public meeting is sent after finish! has
                    # saved the teacher/owner updates. Observer prose stays in
                    # this diagnostic row, never in MBs, agreement or RNG state.
                    # Future owner-readable minutes need a separate learning path.
                    symbol_diary_teacher_minutes && configured_symbol_minutes_diary_attach!(
                        symbol_diary_meeting_row;enabled=true,
                        output_dir=ENV["RDL_SYMBOL_TEACHER_API_OUTPUT"],
                        model=get(spec,:symbol_diary_teacher_model,CONFIGURED_SYMBOL_TEACHER_MODEL))
                end
                configured_symbol_diary_revise!(daily,incidental_items,length(daily);eligible=symbol_diary_meeting_eligible)
            end
            if predictability_diagnostics
                activity=storage_stats["predictability_activity"]
                daily[end]["night_activity"]=deepcopy(activity["night"])
                daily[end]["camp_activity"]=D("radius"=>camp_radius,"actors"=>deepcopy(activity["actors"]),"events"=>deepcopy(activity["events"]))
            end
            predictability_enabled && (daily[end]["predictability"]=D(a=>predictability_snapshot(mb_maps[a]) for a in IDS))
            processing_teaching && (daily[end]["processing_teacher"]=configured_processing_teacher_snapshot(processing_teacher))
            guided_course && tick_time.first_day && (daily[end]["camp_guide"]=deepcopy(processing_teacher["camp_guide"]))
            spoilage_teaching && (daily[end]["food_spoilage_training"]=D(a=>configured_food_spoilage_snapshot(mb_maps[a]) for a in IDS))
            social_vocabulary_training && (daily[end]["social_vocabulary_training"]=D(
                a=>configured_social_runtime_snapshot(incidental_items[a],length(daily)) for a in IDS))
            social_teaching_course && (daily[end]["social_teaching_course"]=configured_teaching_runtime_snapshot(processing_teacher,length(daily)))
            trade_success_training && (daily[end]["trade_success_training"]=configured_trade_runtime_snapshot(processing_teacher))
            facial_communication_repair && (daily[end]["facial_communication_repair"]=configured_facial_runtime_snapshot(incidental_items))
            symbol_consensus_enabled && (daily[end]["symbol_consensus"]=configured_symbol_consensus_snapshot(processing_teacher))
            symbol_requested_enabled && (daily[end]["symbol_requested_meeting"]=configured_symbol_requested_runtime_snapshot(processing_teacher))
            guts!==nothing && (daily[end]["digestion"]=D(a=>digestion_snapshot(guts[a]) for a in IDS))
            wildlife!==nothing && (daily[end]["wildlife"]=LWGrazing.snapshot(wildlife;
                previous=length(daily)>1 ? get(daily[end-1],"wildlife",nothing) : nothing))
            foods!==nothing && (daily[end]["food_resources"]=food_snapshot(foods))
            items!==nothing && (daily[end]["portable_items"]=item_snapshot(items))
            incidental_items!==nothing && (daily[end]["incidental_items"]=incidental_snapshot())
            relations!==nothing && (daily[end]["social_relationships"]=relation_snapshot())
            predictability_checkpoint_started=time_ns()
            island_life!==nothing && (island_life.humans[]=@lw_capture())
            checkpoint_dir!==nothing && checkpoint_save(checkpoint_dir,length(daily),@lw_capture(),checkpoint_identity,checkpoint_code)
            if predictability_diagnostics
                checkpoint_seconds=checkpoint_dir===nothing ? 0. : (time_ns()-predictability_checkpoint_started)/1e9
                daily[end]["performance"]=predictability_performance(predictability_day_started,predictability_day_gc,checkpoint_seconds)
                if checkpoint_dir!==nothing
                    open(joinpath(checkpoint_dir,"performance.jsonl"),"a") do io
                        JSON3.write(io,(day=length(daily),performance=daily[end]["performance"]));write(io,'\n')
                    end
                end
            end
            predictability_day_started=time_ns();predictability_day_gc=Base.gc_num()
        end
    end
    # The joint runner checkpoints at the native day boundary. Do not feed a
    # second, terminal observation into a cohort that will continue tomorrow.
    island_life!==nothing && haskey(island_life,:prior) && return nothing
    ground_wear && advance_wear!(wear,wear_offset+Int(days*clock.day_us))
    terminal=D()
    for a in IDS
        collapsed=configured_collapse_active(w.bodies[a];enabled=get(spec,:collapse_cognition_gate,true))
        !collapsed && !(get(spec,:sleep_external_gate,true) && configured_sleep_gate_active(learning[a],Int(days*clock.day_us)-1_000_000,clock.day_us)) && integrate(a,Int(days*clock.day_us),observe(w,a))
        cycle=learning[a]["sleep"]["cycle"]
        !collapsed && relations===nothing && (states[a]=consolidate_social(states[a],merge(copy(cycle),D("formation_us"=>Int(days*clock.day_us))),a))
        terminal[a]=D("body_purpose"=>body_purpose ? deepcopy(configured_body_states[a]) : nothing,"return_purpose"=>deepcopy(purposes[a]),"position"=>collect(w.positions[a]),"body"=>bodydict(w.bodies[a]),"inventory"=>w.inventory[a],
            "personal_stock"=>stores[a],"personal_house"=>personal_house_presence(houses,a,w.positions[a]),"sleep"=>learning[a],"social"=>states[a],"aid"=>relations===nothing ? pressure_snapshot(live[a]) : social_aid_snapshot(relations[a]["aid"]),"distance"=>distance[a],
            "routes"=>landmark_routes ? deepcopy(routes[a]) : nothing,"max_radius_observer_only"=>max_radius[a],
            "harvest"=>harvest_sleep ? deepcopy(harvest[a]) : nothing,"model_field"=>field_stats[a])
    end
    environment=D("rule"=>"native-cohort-world-v1","day_us"=>clock.day_us,"next_us"=>world_offset+days*clock.day_us,
        "shared_stores"=>shared_stores,"shared_stock"=>shared,"regrowth_days"=>regrowth_days,"regrowth_capacity"=>regrowth_capacity,"landscape"=>land,"obstacles"=>spec.obstacles,"renewal_targets"=>spec.food,"ground_patches"=>spec.ground_patches,
        "renewable"=>renewable_food,"food_season"=>food_season,"open_stores"=>open_stores,"hazard_mode"=>dynamic_hazard_mode,"dropping"=>dropping,"wear_enabled"=>ground_wear,
        "food"=>deepcopy(food),"stock"=>copy(stock),"ground"=>ground_wear ? wear_snapshot(wear) : nothing,
        "hazards"=>dynamic_hazard_mode!="off" ? deepcopy(hazard_world) : nothing,
        "wildlife"=>wildlife===nothing ? nothing :
            (!isempty(daily) && haskey(daily[end],"wildlife") ? daily[end]["wildlife"] : LWGrazing.snapshot(wildlife)),
        "food_resources"=>foods===nothing ? nothing : food_snapshot(foods),"food_facilities"=>facilities,"personal_houses"=>houses,"camp_torches"=>camp_torch_objects,
        "local_lighting"=>D("enabled"=>get(spec,:local_lighting,true),"active"=>local_lighting!==nothing,
            "rules"=>merge(LOCAL_LIGHTING_RULE,(;pairs(get(spec,:local_lighting_settings,(;)))...)),"scope"=>"static world lights; human visual adapters"),
        "food_exchange"=>nothing,
        "portable_items"=>items===nothing ? nothing : item_snapshot(items),
        "cargo"=>[D("index"=>i,"source"=>dropped["origins"][i]) for i in sort(collect(keys(dropped["origins"])))])
    merge(facial_communication_repair ? D("facial_communication_repair"=>configured_facial_runtime_snapshot(incidental_items)) : D(),incidental_items===nothing ? D() : D("incidental_items"=>incidental_snapshot()),items===nothing ? D() : D("portable_items"=>item_snapshot(items)),relations===nothing ? D() : D("social_relationships"=>relation_snapshot()),guts===nothing ? D() : D("digestion"=>D(a=>digestion_snapshot(guts[a]) for a in IDS)),lateral_side=="off" ? D() : D("lateral"=>lateral_stats),D("ambient_vision"=>AmbientVision.RULE,"food_resources"=>environment["food_resources"],"wildlife"=>environment["wildlife"],"home_observation"=>configured_observation_enabled ? observation_states : nothing,"mb_map"=>mb_simulation ? mb_maps : nothing,"body_purpose"=>body_purpose ? configured_body_states : nothing,"observed_cues"=>general_landmarks ? cue_states : nothing,"shared_stock"=>shared,"shared_storage"=>shared_stores ? storage_stats : nothing,"skyline"=>skyline_mode=="off" ? nothing : skyline_states,"reposition"=>reposition ? reposition_states : nothing,"world_checkpoint"=>environment,"selection_trails"=>selection_trails ? trails : nothing,"experience_bundles"=>experience_bundles ? D(a=>bundle_snapshot(bundles[a]) for a in IDS) : nothing,"exploration_horizon"=>exploration_horizon ? horizons : nothing,"movement_inertia"=>nothing,"retired_action_paths"=>retired_action_paths,"body_field"=>body_field ? body_fields : nothing,"relation_field"=>relation_field ? relation_fields : nothing,"orientation"=>orientation ? sky : nothing,"safety_methods"=>continuous_safety ? D(a=>loop_snapshot(safety_loops[a]) for a in IDS) : nothing,"world_hazards"=>dynamic_hazard_mode!="off" ? hazard_world : nothing,"food_body"=>food_body ? D("hunger"=>hunger,"metabolic_loss"=>metabolism) : nothing,"ground_continuity"=>ground_continuity ? ground_models : nothing,"ground_perception"=>ground_perception ? ground_views : nothing,"ground_wear"=>ground_wear ? wear_snapshot(wear) : nothing,"sleep_action_models"=>sleep_actions ? action_models : nothing,"general_sleep"=>general_sleep ? general : nothing,"social_response"=>(social_response || food_body || relations!==nothing) ? response_stats : nothing,"ended_us"=>days*clock.day_us,"expired_fish"=>(foods===nothing ? 0 : foods.game.expired_fish),"initial_food"=>initial,"ground"=>sum(stock),"consumed"=>w.consumed,
        "home_activity"=>home_activity_snapshot(storage_stats["home_activity"]),
        "discarded_food"=>food_waste_total(foods),"replenished_food"=>replenished,"replenishments"=>replenishments,
        "dropped_cargo"=>dropping ? D("dropped"=>dropped["dropped"],"recovered"=>dropped["recovered"],"cross_actor"=>dropped["cross_actor"],"records"=>dropped["records"],"sites"=>[D("index"=>i,"x"=>food[i].x,"z"=>food[i].z,"stock"=>stock[i],"source"=>dropped["origins"][i]) for i in sort(collect(keys(dropped["origins"])))]) : nothing,"climbing"=>climbing ? climb_stats : nothing,"running"=>running ? run_stats : nothing,"ground_effects"=>ground_mode=="flat" ? nothing : ground_stats,"safety"=>hazard_mode ? deepcopy(safety) : nothing,"repetition_pressure"=>repetition_pressure ? repetitions : nothing,"parent_breadth"=>parent_breadth ? breadth_stats : nothing,"counts"=>counts,"events"=>events,"final_agents"=>terminal,"daily"=>daily,"day_starts"=>day_starts))
end
