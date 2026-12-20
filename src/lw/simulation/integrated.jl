include(joinpath(@__DIR__, "day.jl"))
function run_integrated(input;checkpoint_dir=nothing,resume_from=nothing,island_life=nothing)
cfg=input.config
get(cfg,:night_fear,"off")=="off" || throw(ArgumentError("config.night_fear is retired; omit it or use \"off\". Use frozen source to reproduce historical night-fear runs."))
identity_input=JSON3.read(JSON3.write(input),Dict{String,Any})
pop!(identity_input["config"],"days",nothing)
checkpoint_identity=identity_input
enabled=cfg.learning=="full"
@assert cfg.learning in ("off","full") && cfg.food in ("finite","renewable")
r=lw_day(input.scene,input.clock;island_life,checkpoint_dir=checkpoint_dir,resume_from=resume_from,checkpoint_identity=checkpoint_identity,days=Int(cfg.days),camp_safe_zone=get(cfg,:camp_safe_zone,"off")=="on",daily_delivery_enabled=get(cfg,:daily_delivery,"off")=="on",mb_similarity_learning=get(cfg,:mb_similarity_learning,"on")=="on",mb_sensitivities=Dict(string(k)=>Dict(string(j)=>v for (j,v) in pairs(values)) for (k,values) in pairs(get(cfg,:mb_sensitivities,D()))),configured_observation_enabled=get(cfg,:home_observation,"off")=="on",configured_home_rest_enabled=get(cfg,:home_rest_reward,"off")=="on",embedded_rest_enabled=get(cfg,:embedded_rest,"off")=="on",mb_sleep=get(cfg,:mb_sleep,"off")=="on",mb_chunks=get(cfg,:mb_chunks,"off")=="on",mb_simulation=get(cfg,:mb_simulation,"off")=="on",body_purpose=get(cfg,:body_purpose,"off")=="on",general_landmarks=get(cfg,:general_landmarks,"off")=="on",choice_seed=Int(cfg.seed),digestion_mode=get(cfg,:digestion,"off"),adaptive_approach=get(cfg,:adaptive_approach,"off")=="on",continuous_descent=get(cfg,:continuous_descent,"off")=="on",rho_profile=get(cfg,:rho_profile,"off"),rho_opening_candidates_enabled=get(cfg,:rho_openings,"on")=="on",repetition_pressure=get(cfg,:repetition_pressure,"off")=="on",parent_breadth=get(cfg,:parent_breadth,"off")=="on",lateral_side=get(cfg,:lateral_side,"off"),goal_switch_threshold=get(cfg,:goal_switch_threshold,2),shared_stores=get(cfg,:stores,"personal")=="shared",regrowth_days=Int(get(cfg,:regrowth_days,1)),regrowth_capacity=Int(get(cfg,:regrowth_capacity,0)),skyline_mode=get(cfg,:skyline,"off"),reposition=get(cfg,:reposition,"off")=="on",selection_trails=get(cfg,:selection_trails,"off")=="on",bundle_credit=get(cfg,:bundle_credit,"off")=="on",experience_bundles=get(cfg,:experience_bundles,"off")=="on",exploration_horizon=get(cfg,:exploration_horizon,"off")=="on",movement_inertia=get(cfg,:movement_inertia,"off")=="on",body_field=get(cfg,:body_field,"off")=="on",relation_field=get(cfg,:relation_field,"off")=="on",orientation=get(cfg,:orientation,"off")=="on",basic_loop=true,landmark_routes=true,
    harvest_sleep=enabled,model_field=enabled,model_review=enabled,model_relearn=enabled,
    renewable_food=cfg.food=="renewable",hazard_mode=cfg.hazards!="off",continuous_safety=get(cfg,:safety_methods,"legacy")=="continuous",dynamic_hazard_mode=cfg.hazards in ("territorial","mixed") ? cfg.hazards : "off",ground_mode=get(cfg,:ground,"flat"),ground_wear=get(cfg,:ground_wear,"off")=="on",ground_perception=get(cfg,:ground_perception,"off")=="on",ground_continuity=get(cfg,:ground_continuity,"off")=="on",food_body=get(cfg,:food_body,"off")=="on",running=get(cfg,:running,"off")=="on",climbing=get(cfg,:climbing,"off")=="on",low_obstacles=get(cfg,:low_obstacles,"off")=="on",dropping=get(cfg,:dropping,"off")=="on",social_response=get(cfg,:social_response,"legacy")=="experience",general_sleep=get(cfg,:general_sleep,"off") in ("review","apply"),sleep_actions=get(cfg,:general_sleep,"off")=="apply",sleep_retention=get(cfg,:sleep_retention,"recent")=="strata",sleep_maintenance=get(cfg,:sleep_maintenance,"off")=="on")
island_life!==nothing && haskey(island_life,:prior) && return island_life.humans[]
summary=D("food_resources"=>r["food_resources"],"wildlife"=>r["wildlife"],"home_observation"=>r["home_observation"],"mb_map"=>r["mb_map"],"body_purpose"=>r["body_purpose"],"observed_cues"=>r["observed_cues"],"repetition_pressure"=>r["repetition_pressure"],"parent_breadth"=>r["parent_breadth"],"shared_storage"=>r["shared_storage"],"skyline"=>r["skyline"],"reposition"=>r["reposition"],"name"=>"LW-Julia integrated experiment v1","config"=>cfg,"ended_us"=>r["ended_us"],
    "food"=>D("shared"=>r["shared_stock"],"initial"=>r["initial_food"],"added"=>r["replenished_food"],"ground"=>r["ground"],"expired_fish"=>get(r,"expired_fish",0),"consumed"=>r["consumed"]),
    "selection_trails"=>r["selection_trails"],"experience_bundles"=>r["experience_bundles"],"exploration_horizon"=>r["exploration_horizon"],"movement_inertia"=>r["movement_inertia"],"body_field"=>r["body_field"],"relation_field"=>r["relation_field"],"orientation"=>r["orientation"],"safety_methods"=>r["safety_methods"],"world_hazards"=>r["world_hazards"],"food_body"=>r["food_body"],"ground_continuity"=>r["ground_continuity"],"ground_perception"=>r["ground_perception"],"ground_wear"=>r["ground_wear"],"sleep_action_models"=>r["sleep_action_models"],"general_sleep"=>r["general_sleep"],"social_response"=>r["social_response"],"dropped_cargo"=>r["dropped_cargo"],"climbing"=>r["climbing"],"running"=>r["running"],"ground_effects"=>r["ground_effects"],"safety"=>r["safety"],"agents"=>D())
summary["food"]["discarded"]=get(r,"discarded_food",0)
for a in IDS
    s=r["final_agents"][a];h=s["harvest"]
    summary["agents"][a]=D("position"=>s["position"],"body"=>s["body"],"inventory"=>s["inventory"],
        "stock"=>s["personal_stock"],"personal_house"=>s["personal_house"],"distance"=>s["distance"],"operations"=>sum(values(r["counts"][a])),
        "night_statuses"=>[n["sleep"][a]["sleep"]["cycle"]["status"] for n in r["daily"] if haskey(n["sleep"],a)],
        "model_ref"=>h===nothing || h["model"]===nothing ? nothing : h["model"]["model_ref"],
        "replacement_used"=>h===nothing ? false : get(h,"replacement_used",false),"model_field"=>s["model_field"])
end
haskey(r,"digestion") && (summary["digestion"]=r["digestion"])
summary["home_activity"]=r["home_activity"]
summary["personal_houses"]=get(r["world_checkpoint"],"personal_houses",Any[])
summary["camp_torches"]=get(r["world_checkpoint"],"camp_torches",Any[])
summary["local_lighting"]=get(r["world_checkpoint"],"local_lighting",nothing)
summary["retired_action_paths"]=r["retired_action_paths"]
haskey(r,"food_exchange") && (summary["food_exchange"]=r["food_exchange"])
haskey(r,"portable_items") && (summary["portable_items"]=r["portable_items"])
haskey(r,"incidental_items") && (summary["incidental_items"]=r["incidental_items"])
haskey(r,"social_relationships") && (summary["social_relationships"]=r["social_relationships"])
if get(cfg,:stores,"personal")=="personal"
    summary["food"]["personal"]=D(a=>r["final_agents"][a]["personal_stock"] for a in IDS)
end
return r,summary
end
