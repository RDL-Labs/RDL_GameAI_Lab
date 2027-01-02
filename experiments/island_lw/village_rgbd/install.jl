# Install ONLY into four_actors.jl's disposable copy. Fail on a moved hook.
# The two timed trials execute the same compiled driver. No rendered input
# exists in the control. The pretrial guided lesson remains identical.
live_acorn_day()=isdefined(Main,:ACORN_DAY) && Main.ACORN_DAY && get(ENV,"LW_VILLAGE_LIVE","")=="1"

# Both the dusk fixture and the ordinary day use the same recall hooks.
# Clock changes and the start outside the village belong to night_return.jl only.
function install_home_recall!(swap)
    swap("shape_links=tree_links)", """shape_links=tree_links,place_recall=Main.home_recall!(a,now,family,pool))
                                    Main.recall_offered!(a,pool,cue_activation)""")
    anchor="Main.tree_day_choice!(a,now,family,candidates,plan)"
    swap(anchor,anchor*"\n                            Main.recall_chosen!(a,now,plan)")
end

function install_village_rgbd!(root)
    source=joinpath(root,"src/lw")
    # Keep the large shared day driver at the local trial's optimisation
    # level. Only the separate sensor and small harness need optimisation.
    entrypoint=joinpath(source,"LW.jl")
    original=read(entrypoint,String)
    @assert startswith(original,"module LW")
    write(entrypoint,replace(original,"module LW"=>"module LW\nBase.Experimental.@optlevel 0";count=1))
    day=joinpath(source,"simulation/day.jl")
    code=replace(read(day,String),"\r\n"=>"\n")
    function swap(old,new)
        length(findall(old,code))==1 || error("RGB-D hook moved: "*old)
        code=replace(code,old=>new)
    end
    function branch(firstpart,lastpart,expr)
        pos=first(only(findall(firstpart,code)))
        stop=last(findnext(lastpart,code,pos))
        orig=code[pos:stop]
        swap(orig,"(rgbd_on ? ($expr) : ($orig))")
    end
    anchor="local_windows=district_windows===nothing ? nothing :"
    swap(anchor,"""rgbd_on=Main.VillageEyes.ENABLED[]
        daily_probe=Main.outing[].observe_geometry.record
        if daily_probe!==nothing
            daily_probe(sec,thinking_ids,sleeping_ids,collapsed_ids,house_paused_ids,paused_ids,focused_ids)
        end
        Main.VillageEyes.capture!(thinking_ids,w,yaw,food,stock,dry,wear,now)
        if hasproperty(Main.outing[].observe_geometry,:camera_audit)
            Main.outing[].observe_geometry.camera_audit(sec,w,yaw,stock,dry,wear,base_resistance_at,resistance_at)
        end
        $anchor""")
    branch("lateral_obstacles(high_objects,w.positions[a]",".lateral)",
        "Main.VillageEyes.lateral(Main.VillageEyes.CURRENT[a].obs,\"ob:\$now:\$a\")")
    branch("ground_appearance(w,a,yaw,wear,now;",".physical)",
        "Main.VillageEyes.ground(Main.VillageEyes.CURRENT[a].obs,a,now)")
    if isdefined(Main,:VILLAGE_LIGHTING) && Main.VILLAGE_LIGHTING
        anchor="Main.VillageEyes.capture!(thinking_ids,w,yaw,food,stock,dry,wear,now)"
        swap(anchor,"""if rgbd_on
            Main.VillageLight.sync!(Main.VillageEyes.BACKEND[],clock,tick_time.world_us,
                local_lighting,camp_torch_objects,spec.home)
        end
        $anchor""")
    end
    # Lighting a pixel does not supply absolute yaw as visual sky evidence.
    swap("now,yaw[a],clock));end","now,yaw[a],clock;available=!rgbd_on));end")
    swap("notice=get(fs,\"active\",false) && focus_enabled ? task_motion_notice(",
        "notice=!Main.VillageEyes.ENABLED[] && get(fs,\"active\",false) && focus_enabled ? task_motion_notice(")
    anchor="obs=Dict(a=>observe(w,a) for a in thinking_ids)"
    swap(anchor,anchor*"""

        if rgbd_on
            for a in thinking_ids
                empty!(obs[a]["others"])
            end
        end""")
    branch("movement_observation(w,a,yaw,food,stock;food_points","food_sighting_refs(mb_maps[a]) : ())",
        "Main.VillageEyes.movement(Main.VillageEyes.CURRENT[a],w,a,yaw[a],resistance_at,base_resistance_at,running)")
    # Only the actor's effective, visible approach. A candidate, a match to
    # bark or a later successful pickup cannot establish this transition.
    anchor="food_arrival[\"mode\"]==\"approach\" && food_arrival[\"target\"]==arrival_food[\"ref\"]"
    swap(anchor,anchor*"""

                if rgbd_on && approaching_food
                    Main.outing[].observe_geometry.approach(sec,a,food_arrival["entries"],arrival_food)
                end""")
    branch("social_sight(w,a,yaw[a],now;visual_obstacles=high,expressions","lighting=local_lighting)",
        "Main.VillageEyes.social(Main.VillageEyes.CURRENT[a].obs,a,now)")
    branch("home_observation(w,a,yaw,spec.home;","lighting=local_lighting)",
        "Main.VillageEyes.camp(Main.VillageEyes.CURRENT[a].obs)")
    branch("landmark_fan(current_landmarks,w.positions[a]",".lights : nothing)",
        "Main.VillageEyes.features(Main.VillageEyes.CURRENT[a].obs,\"ob:\$now:\$a\",false)")
    branch("(!get(spec,:predictive_skyline,false)","enabled=true,illumination=visual_illumination,lighting=local_lighting))",
        "Main.VillageEyes.features(Main.VillageEyes.CURRENT[a].obs,\"ob:\$now:\$a\",true)")
    branch("climb_sample(w,a,yaw[a],i,low,high,base_resistance_at)", "base_resistance_at)",
        "Main.VillageEyes.climb(Main.VillageEyes.CURRENT[a].obs,w,a,yaw[a],i,base_resistance_at)")
    anchor="if skyline_views!==nothing\n"
    swap(anchor,"""for eye_actor in thinking_ids
            Main.VillageEyes.log_view!(eye_actor,sec,social_views,moves,homes,landmarks,get(rho_baselines,eye_actor,"coarse"))
        end
        $anchor""")
    # Separate the private action binding from the actor's local track.
    swap("j=plan[\"food_ref\"]+1;f=food[j]\n                    legal=island_life===nothing ?",
        """acorn_contact=rgbd_on && island_life===nothing && Main.VillageEyes.ACORN_CONTACT[] &&
                        first(Main.VillageEyes.TRACKS[a].points[plan["food_ref"]+1])==2
                    j=acorn_contact ? Main.VillageEyes.acorn_contact_site(Main.VillageEyes.TRACKS[a],p,
                        plan["food_ref"],food,Main.VillageEyes.PLANTS[],stock,w.obstacles) :
                        rgbd_on ? Main.VillageEyes.reach(a,p,plan["food_ref"],food) : plan["food_ref"]+1
                    f=j==0 ? nothing : food[j]
                    legal=acorn_contact ? j!=0 : j==0 ? false : island_life===nothing ?""")
    swap("if mb_simulation && action in (\"pickup\",\"recover\")",
        "if !rgbd_on && mb_simulation && action in (\"pickup\",\"recover\")")
    swap("Main.outing_receipt!(sec,a,action,status,op,delivered,plan,food,w.positions[a])",
        """Main.outing_receipt!(sec,a,action,status,op,delivered,
                rgbd_on && action=="pickup" && status=="picked_up" ? D("food_ref"=>j-1) : plan,food,w.positions[a])""")
    if isdefined(Main,:audit_harvest!)
        # log_view! selects the *next* exposure, so sample the current width first.
        anchor="for eye_actor in thinking_ids"
        swap(anchor,"harvest_width=get(Main.VillageEyes.RESOLUTION,Main.C_ACTOR,first(Main.VillageEyes.WIDTHS))\n        $anchor")
        anchor="if !returning && target!==nothing && get(target,\"acquisition\",\"pickup\")==\"fishing\""
        swap(anchor,"""if a==Main.C_ACTOR && sec>=Main.C_STOP
                            Main.audit_target!(sec,returning ? nothing : target)
                        end
                        $anchor""")
        anchor="            plans[a]=plan"
        swap(anchor,"""            if a==Main.C_ACTOR && sec>=Main.C_STOP
                Main.audit_harvest!(sec,w,a,food,stock,returning,approaching_food,food_targets,plan,
                    yaw[a],harvest_width,dry,wear,mb_maps[a],capacity_mode)
            end
$anchor""")
    end
    if isdefined(Main,:walk_actions!)
        anchor="Main.village_frame!(sec,w,plans,social_views)"
        swap(anchor,anchor*"\n        Main.walk_actions!(sec,plans)")
    end
    if isdefined(Main,:ACORN_DAY) && Main.ACORN_DAY
        # Share the one recorded camera pose between archive and live feed.
        anchor="Main.village_frame!(sec,w,plans,social_views)"
        swap(anchor,anchor*"\n        Main.acorn_record_gaze!()")
        if live_acorn_day()
            # After all four receipts and trajectory segments. The warmup
            # uses this same driver but has no live callback.
            anchor="Main.outing_frame!(sec,w,previous,storage_stats[\"home_activity\"],cargo)"
            swap(anchor,anchor*"""

        if hasproperty(Main.outing[].observe_geometry,:live)
            Main.outing[].observe_geometry.live(sec)
        end""")
        end
        anchor="Main.VillageEyes.capture!(thinking_ids,w,yaw,food,stock,dry,wear,now)"
        swap(anchor,"""sec==0 && Main.acorn_prepare!(mb_maps)
        $anchor
        Main.acorn_focus!(thinking_ids,mb_maps,w.positions,yaw,stock,now)""")
        anchor="candidates=search_candidates(moves[a],target,s)"
        swap(anchor,anchor*"""

                            family=="food" && target===nothing && Main.acorn_directions!(a,candidates)""")
        anchor="# Only a food parent about to navigate needs an executable child."
        swap(anchor,"""if rgbd_on && Main.ACORN_GOAL_REPLAY[] &&
                Main.configured_acorn_goal!(Main.ACORN_EYES[a],a,sec,food_targets,
                    plan===nothing && visible_approach && phase=="exploration";enabled=true)
                returning=false
            end
            $anchor""")
        anchor="if goal_arrival_enabled && haskey(food_arrival,\"food_route\") && !haskey(plan,\"food_stride\")"
        swap(anchor,"""if rgbd_on && Main.VillageEyes.ACORN_CONTACT[] && goal_arrival_enabled
                Main.acorn_decision!(a,sec,moves[a]["visible"],returning,phase,food_arrival,
                    approaching_food,plan,w.inventory[a])
            end
            $anchor""")
        if isdefined(Main,:ACORN_DETOUR_TRIAL) && Main.ACORN_DETOUR_TRIAL
            install_acorn_detour!(swap)
        end
        anchor="steer_structure!(plan,goal,lateral_views[a],structure_state,w,a,yaw,"
        swap(anchor,"""(rgbd_on && approaching_food && Main.FOOD_NECK_STEERING ?
                    Main.food_step! : steer_structure!)(plan,goal,lateral_views[a],structure_state,w,a,yaw,""")
    end
    isdefined(Main,:install_far_decision_audit!) && Main.install_far_decision_audit!(swap)
    isdefined(Main,:install_tree_day!) && Main.install_tree_day!(swap)
    isdefined(Main,:install_stride_probe!) && Main.install_stride_probe!(swap,source)
    isdefined(Main,:install_night_return!) && Main.install_night_return!(swap)
    isdefined(Main,:install_day_recall!) && Main.install_day_recall!(swap)
    write(day,code)
    if isdefined(Main,:install_day_capacity_audit!)
        capacity=joinpath(source,"configured_paths/activity_capacity_lw.jl")
        code=replace(read(capacity,String),"\r\n"=>"\n")
        Main.install_day_capacity_audit!(swap)
        write(capacity,code)
    end
    entry=joinpath(source,"configured_paths/house_entry.jl")
    code=replace(read(entry,String),"\r\n"=>"\n")
    swap("view=lateral_obstacles(objects,position,yaw,source;illumination,lighting,",
        """view=Main.VillageEyes.ENABLED[] && !startswith(source,"house_lesson:") ?
        Main.VillageEyes.focus(actor,source) : lateral_obstacles(objects,position,yaw,source;illumination,lighting,""")
    isdefined(Main,:install_house_entry_probe!) && Main.install_house_entry_probe!(swap,source)
    write(entry,code)
end

# Only in the disposable --detour driver. Respect prior work, rest, fatigue
# and social overrides. A child uses its own route, not a second home step.
function install_acorn_detour!(swap)
    anchor="if plan===nothing\n                        visible=food_targets;target=returning ? home : isempty(visible) ? nothing : first(visible)"
    swap(anchor,"""if rgbd_on && Main.ACORN_DETOUR[] && plan===nothing && returning && !at_home &&
                        visible_approach && get(spec,:configured_routine_actions,true) && !haskey(pending,a)
                        plan=Main.acorn_detour_plan!(a,mb_maps[a],moves[a],home,w.bodies[a],w.inventory[a],
                            yaw[a],now,sec,get(ground_receipts,a,nothing),lateral_views[a],
                            ground_continuity ? ground_models[a]["structures"] : nothing)
                    end
                    $anchor""")
    for anchor in ("if basic_loop && !(get(plan,\"configured_rule\",nothing) in (\"wait_before_trade_offer\",\"wait_for_trade_reply\"))",
                   "if continuous_descent && !get(plan,\"configured_observation\",false) && plan[\"action\"] in (\"walk\",\"run\")",
                   "if get(spec,:gradient_roll,false) && !approaching_food && basic_loop")
        swap(anchor,anchor*" && !get(plan,\"food_detour\",false)")
    end
    anchor="Main.acorn_decision!(a,sec,moves[a][\"visible\"],returning,phase,food_arrival,"
    swap("approaching_food,plan,w.inventory[a])","detouring || approaching_food,plan,w.inventory[a])")
    swap(anchor,"""detouring=get(plan,"food_detour",false)
                if detouring
                    Main.acorn_detour_commit!(mb_maps[a],plan,home,now)
                    child=Main.ACORN_EYES[a]["detour"]
                    haskey(plan,"food_stride") && Main.food_fixate!(Main.ACORN_EYES[a],
                        Main.VillageEyes.TRACKS[a],sec,child.arrival["entries"],child.ref)
                elseif haskey(Main.ACORN_EYES[a],"detour")
                    Main.acorn_detour_close!(a,sec,"interrupted","unseen_or_not_selected")
                end
                Main.acorn_decision!(a,sec,moves[a]["visible"],returning,phase,
                    detouring ? child.arrival : food_arrival,""")
    swap("configured_food_stride_result!(mb_maps[a][\"goal_arrival\"][\"food\"],now,",
        """configured_food_stride_result!(get(plan,"food_detour",false) ?
                        Main.ACORN_EYES[a]["detour"].arrival : mb_maps[a]["goal_arrival"]["food"],now,""")
    anchor="if social_teaching_course && get(plan,\"learning_parent\",false)"
    swap(anchor,"""get(plan,"food_detour",false) && Main.acorn_detour_step!(a,mb_maps[a],sec,now,plan,status,
                body_energy(repetition_before)-body_energy(w.bodies[a]))
            $anchor""")
    anchor="goal_arrival_enabled && action in (\"pickup\",\"recover\",\"fish\")"
    swap(anchor,"!get(plan,\"food_detour\",false) && "*anchor)
end
