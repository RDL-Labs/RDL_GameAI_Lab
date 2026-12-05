using JSON3
function main()
    root="C:/Users/ken_m/Documents/Codex/learning-parent-activity-20261205"
    start=4*17_280_000_000
    after_return=0;first_above=nothing;previous=nothing;tail=0;tail_above=0
    tail_gate_rows=0;tail_gate_above=0;tail_woken=0;tail_blocked=0;tail_eligible=0
    before_night=0;night=0;maximum_below=nothing;minimum_above=Inf
    counterexamples=Any[];fallback_body_rows=0
    for line in eachline(joinpath(root,"replay-day5/movement_actions.jsonl"))
        row=JSON3.read(line);row.actor=="npc_c" || continue
        second=div(row.us-start,1_000_000);second>=6378 || continue
        gate=row.house_decision;house=row.configured_house;after_return+=1
        body=get(gate,"body_at_gate",nothing)
        if body===nothing
            body=row.body;fallback_body_rows+=1
        end
        threshold=min(.35,house.demand+.10);above=body.body_demand>threshold
        point=Dict("second"=>second,"us"=>row.us,"demand"=>body.body_demand,
            "house_reference_demand"=>house.demand,"threshold"=>threshold,"above"=>above,
            "woken"=>get(gate,"woken",nothing),"blocked"=>get(gate,"blocked",nothing),
            "eligible"=>get(gate,"eligible",nothing),"house_evaluated"=>get(gate,"evaluated",false))
        if first_above===nothing && above
            first_above=Dict("previous"=>previous,"first"=>point)
        end
        if first_above!==nothing
            tail+=1;above && (tail_above+=1)
            above ? (minimum_above=min(minimum_above,body.body_demand)) : push!(counterexamples,point)
            second<11520 ? (before_night+=1) : (night+=1)
            if get(gate,"evaluated",false)
                tail_gate_rows+=1;above && (tail_gate_above+=1)
                get(gate,"woken",false) && (tail_woken+=1)
                get(gate,"blocked",false) && (tail_blocked+=1)
                get(gate,"eligible",false) && (tail_eligible+=1)
            end
        elseif !above
            maximum_below=maximum_below===nothing ? body.body_demand : max(maximum_below,body.body_demand)
        end
        previous=point
    end
    result=Dict("after_return_rows"=>after_return,"first_crossing"=>first_above,
        "from_first_crossing_rows"=>tail,"above_wake_threshold_rows"=>tail_above,
        "before_night_rows"=>before_night,"night_rows"=>night,
        "evaluated_house_gate_rows"=>tail_gate_rows,"evaluated_above_threshold_rows"=>tail_gate_above,
        "evaluated_woken_rows"=>tail_woken,"evaluated_blocked_rows"=>tail_blocked,"evaluated_eligible_rows"=>tail_eligible,
        "after_return_body_fallback_rows"=>fallback_body_rows,"maximum_before_crossing"=>maximum_below,
        "minimum_after_crossing"=>minimum_above,"counterexamples"=>counterexamples,
        "source"=>"Body at house-selection gate; if selection path skipped, recorded after-action/pre-metabolism body. The first crossing and every following gate evaluation have direct gate-body values.")
    path=joinpath(root,"activity-day5-gates.json")
    report=JSON3.read(read(path,String),Dict{String,Any});report["wake_threshold_crossing"]=result
    write(path,JSON3.write(report));println(JSON3.write(result))
end
main()
