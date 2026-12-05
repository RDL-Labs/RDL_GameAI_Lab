using JSON3
const ACTIVITY_ROOT="C:/Users/ken_m/Documents/Codex/learning-parent-activity-20261205"
const ACTIVITY_RUN=joinpath(ACTIVITY_ROOT,"replay-day5")
const ACTIVITY_START_US=4*17_280_000_000
const ACTIVITY_RETURN_SECOND=6378
function tally!(dest,key)
    name=string(key);dest[name]=get(dest,name,0)+1
end
function range!(dest,key,value)
    value isa Number || return
    box=get!(()->Dict("min"=>Float64(value),"max"=>Float64(value)),dest,key)
    box["min"]=min(box["min"],value);box["max"]=max(box["max"],value)
end
function brief(row)
    Dict("second"=>div(row["us"]-ACTIVITY_START_US,1_000_000),"us"=>row["us"],
        "action"=>row["action"],"status"=>row["status"],"position"=>row["after"],
        "plan"=>row["plan"],"body"=>row["body"],"house_decision"=>row["house_decision"],
        "configured_house"=>row["configured_house"],"task_focus"=>row["task_focus"],
        "daily_active"=>row["daily_active"],"goal_food"=>row["goal_food"],
        "parent_H"=>get(row,"parent_H",nothing),"method_H"=>get(row,"method_H",nothing))
end
function new_segment()
    Dict{String,Any}("rows"=>0,"actions"=>Dict(),"methods"=>Dict(),"purposes"=>Dict(),"status"=>Dict(),
        "house_gate_evaluated"=>0,"house_outer_gate_reached"=>0,"house_factors_true"=>Dict(),
        "house_reasons"=>Dict(),"body_ranges"=>Dict(),"goal_food_modes"=>Dict(),"goal_food_targets"=>Dict(),
        "H_ranges"=>Dict(),"daily_stages"=>Dict(),"focus_active"=>0,"distance"=>0.,"position_ranges"=>Dict())
end
function feed!(segment,row)
    segment["rows"]+=1;segment["distance"]+=row["distance"]
    for (field,value) in (("actions",row["action"]),("methods",get(row["plan"],"method",nothing)),
            ("purposes",get(row["plan"],"purpose_family",nothing)),("status",row["status"]))
        tally!(segment[field],value)
    end
    for key in ("body_demand","sugar","fat","amino","tissue","strain","burst")
        range!(segment["body_ranges"],key,get(row["body"],key,nothing))
    end
    range!(segment["position_ranges"],"x",row["after"][1]);range!(segment["position_ranges"],"z",row["after"][2])
    focus=get(row,"task_focus",nothing)
    focus!==nothing && get(focus,"active",false) && (segment["focus_active"]+=1)
    gate=row["house_decision"]
    get(gate,"outer_gate_reached",false) && (segment["house_outer_gate_reached"]+=1)
    if get(gate,"evaluated",false)
        segment["house_gate_evaluated"]+=1
        for key in ("house_busy","woken","pending","at_home","returning","provision_stay","opportunity_home",
                "house_trade_ready","eligible","blocked","demand_allowed","house_function_called","eligible_or_existing_mode")
            get(gate,key,false)===true && tally!(segment["house_factors_true"],key)
        end
        reasons=String[]
        get(gate,"house_busy",false) && push!(reasons,"busy")
        get(gate,"woken",false) && push!(reasons,"woken")
        get(gate,"pending",false) && push!(reasons,"pending")
        !get(gate,"eligible_or_existing_mode",false) && push!(reasons,"not_eligible")
        !get(gate,"demand_allowed",false) && push!(reasons,"demand_above_max")
        get(gate,"house_plan",nothing)===nothing && push!(reasons,"no_house_plan")
        tally!(segment["house_reasons"],isempty(reasons) ? "allowed" : join(reasons,"+"))
    end
    goal=get(row,"goal_food",nothing)
    if goal!==nothing
        tally!(segment["goal_food_modes"],get(goal,"mode",nothing))
        tally!(segment["goal_food_targets"],get(goal,"target",nothing))
        range!(segment["H_ranges"],"goal_food",get(goal,"H",nothing))
        range!(segment["H_ranges"],"goal_food_ticks",get(goal,"ticks",nothing))
        range!(segment["H_ranges"],"goal_food_budget",get(goal,"budget",nothing))
    end
    for key in ("parent_H","method_H")
        range!(segment["H_ranges"],key,get(row,key,nothing))
    end
    daily=get(row,"daily_active",nothing)
    daily!==nothing && tally!(segment["daily_stages"],get(daily,"stage",nothing))
    !haskey(segment,"first") && (segment["first"]=brief(row))
    segment["last"]=brief(row)
end
function main()
    segments=Dict(name=>new_segment() for name in ("all_day","class_0_119","after_class_to_return","returned_before_night","night","food_actions"))
    samples=Dict{String,Any}();focus_carry=Dict{String,Any}();lesson_plans=Dict{String,Any}()
    wanted=Set([119,120,121,6377,6378,6379,6400,8640,11519,11520,11521,12000,14000,16000,17279])
    for line in eachline(joinpath(ACTIVITY_RUN,"movement_actions.jsonl"))
        row=JSON3.read(line);actor=String(row["actor"]);second=div(row["us"]-ACTIVITY_START_US,1_000_000)
        plan=row["plan"];focus=get(row,"task_focus",nothing);gate=row["house_decision"]
        if get(plan,"learning_parent",false)
            record=get!(()->Dict{String,Any}("rows"=>0,"first_second"=>second,"last_second"=>second,"after_120_rows"=>0,"actions"=>Dict()),lesson_plans,actor)
            record["rows"]+=1;record["last_second"]=second;second>=120 && (record["after_120_rows"]+=1)
            tally!(record["actions"],row["action"])
            if second>=120 && focus!==nothing && get(focus,"active",false) && !get(gate,"outer_gate_reached",false)
                carried=get!(()->Dict{String,Any}("rows"=>0,"first"=>brief(row),"last"=>brief(row)),focus_carry,actor)
                carried["rows"]+=1;carried["last"]=brief(row)
            end
        end
        actor=="npc_c" || continue
        feed!(segments["all_day"],row)
        phase_segment=second<120 ? "class_0_119" : second<ACTIVITY_RETURN_SECOND ? "after_class_to_return" : second<11520 ? "returned_before_night" : "night"
        feed!(segments[phase_segment],row)
        get(plan,"purpose_family",nothing)=="food" && feed!(segments["food_actions"],row)
        second in wanted && (samples[string(second)]=brief(row))
        if row["body"]["body_demand"]>.35 && !haskey(samples,"first_demand_above_035")
            samples["first_demand_above_035"]=brief(row)
        end
        if second>=120 && get(gate,"at_home",false) && !haskey(samples,"first_after_class_at_home")
            samples["first_after_class_at_home"]=brief(row)
        end
    end
    position_segments=Dict(name=>Dict{String,Any}("rows"=>0,"gates"=>Dict(),"ranges"=>Dict()) for name in ("all_day","returned_before_night","night"))
    for line in eachline(joinpath(ACTIVITY_RUN,"positions.jsonl"))
        row=JSON3.read(line);row["actor"]=="npc_c" || continue
        # Positions are after the action at now+1 second; group by action start.
        second=div(row["us"]-ACTIVITY_START_US,1_000_000)-1
        names=second<ACTIVITY_RETURN_SECOND ? ("all_day",) : second<11520 ? ("all_day","returned_before_night") : ("all_day","night")
        for name in names
            segment=position_segments[name];segment["rows"]+=1;tally!(segment["gates"],row["gate"])
            range!(segment["ranges"],"x",row["position"][1]);range!(segment["ranges"],"z",row["position"][2])
        end
    end
    report=Dict("actor"=>"npc_c","day"=>5,"day_start_us"=>ACTIVITY_START_US,
        "center_return_second"=>ACTIVITY_RETURN_SECOND,"night_start_second"=>11520,
        "segments"=>segments,"position_segments"=>position_segments,"representative_rows"=>samples,
        "all_actor_learning_parent_plans"=>lesson_plans,"after_public_window_focus_carried_learning_plans"=>focus_carry,
        "note"=>"Read-only aggregate from completed diagnostic replay. Gate fields are captured before action; body fields after action before end-of-tick metabolism. Focus is captured before this action updates focus. A carried plan after 120 seconds is not alone proof its teaching parent was closed.")
    write(joinpath(ACTIVITY_ROOT,"activity-day5-summary.json"),JSON3.write(report))
    compact=Dict("segments"=>Dict(name=>Dict(key=>value for (key,value) in segment if !(key in ("first","last","goal_food_targets","methods"))) for (name,segment) in segments),
        "position_segments"=>position_segments,"learning_plans"=>lesson_plans,
        "focus_carried"=>Dict(actor=>Dict("rows"=>record["rows"],"first_second"=>record["first"]["second"],"last_second"=>record["last"]["second"]) for (actor,record) in focus_carry),
        "top_methods"=>Dict(name=>sort(collect(segment["methods"]);by=p->-last(p))[1:min(12,length(segment["methods"]))] for (name,segment) in segments))
    println(JSON3.write(compact))
end
main()
