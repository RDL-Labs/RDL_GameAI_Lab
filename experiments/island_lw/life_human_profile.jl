# Ordinary four-person LW (experiments/fishing/inputs/shared-rod-20261207.json,
# also used by prepare_tree_run.jl). Import human settings only. World stock,
# pickup, cohort and clock remain owned by the island. No inherited MB.
function island_human_profile(profile)
    profile=="island" && return (config=LIFE_CONFIG,lessons=LIFE_COURSE)
    profile=="ordinary" || throw(ArgumentError("human profile must be island or ordinary"))
    gains(x)=(delay=x,stagnation=x,energy=x,contradiction=x)
    config=merge(LIFE_CONFIG,(
        mb_sensitivities=(npc_a=gains(0.5),npc_b=gains(0.5),npc_c=gains(1.),npc_d=gains(1.)),
        home_observation="off",daily_delivery="on",embedded_rest="on",
        parent_breadth="on",skyline="subrays",reposition="on",selection_trails="on",
        experience_bundles="on",exploration_horizon="on",body_field="on",
        relation_field="on",orientation="on",climbing="on",low_obstacles="on",
        camp_safe_zone="on",safety_methods="continuous",general_sleep="apply",
        sleep_retention="strata",sleep_maintenance="on",dropping="off"))
    # 暫定固定の初日試食・加工実演は島と共通。引率・拠点報酬は使わない。
    # 日次持ち帰り・自宅待機・焚火休息は既存の設定経路。取引・語彙研修は追加しない。
    lessons=merge(LIFE_COURSE,(
        configured_camp_landmark=false,configured_camp_experience=false,configured_camp_guide=false,
        mb_navigation_mode="goal_cues",mb_exploration_relations=true,
        goal_arrival=true,rho_box_boundaries=true,gradient_roll=true,gradient_direction_distance=30,
        food_security_provision=true,predictability_forecast=true,predictability_diagnostics=true,
        activity_capacity=true,personal_house_idle=true,fire_rest=true,
        meal_goal=true,store_odor=true,game_proficiency=true))
    (;config,lessons)
end
