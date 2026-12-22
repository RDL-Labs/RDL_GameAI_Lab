# Local approach-to-test appraisal; never expands harvest prediction to far food.
function harvest_field(candidates,move,h,actor,now;enabled=false,complete=true,owned=false)
    check(h["actor"]==actor,"harvest_field_actor")
    # In the tick builder the original is read only for one counterfactual.
    # Outside it keep the independent candidate dictionaries even in shadow mode.
    out=owned ? candidates : [copy(c) for c in candidates]
    trace=D("status"=>"no_model","applied"=>false,"contributions"=>Any[],
        "model_ref"=>nothing,"gain"=>0.5,"purpose"=>"approach-to-test")
    model=h["model"];model===nothing && return out,trace
    trace["model_ref"]=model["model_ref"]
    if get(h,"invalidated",false)
        trace["status"]="model_invalidated";return out,trace
    end
    check(h["admission"]["status"]=="LOCAL_ADOPTED","harvest_field_admission")
    if now<model["formed_us"] || !complete
        trace["status"]="not_comparable";return out,trace
    end
    visible=[v for v in move["visible"] if v["appearance"]==model["appearance"]]
    if isempty(visible)
        trace["status"]="no_matching_feasible_candidate";return out,trace
    end
    for (i,c) in enumerate(candidates)
        c["action"]=="walk" || continue
        index=c["direction"]
        any(r["ref"]==string(index) && r["cost"]!==nothing for r in move["energy"]["rows"]) || continue
        angle=deg2rad(Float64(ANGLES[index+1]))
        # Julia's five-direction scaffold has no normalized terrain source field.
        # Bounded angular alignment is the declared adapter, not exact Python cost parity.
        value=min(0.5,sum((0.5*max(0.,cos(atan(v["right"],v["forward"])-angle)) for v in visible);init=0.))
        value>0 || continue
        push!(trace["contributions"],D("method"=>c["method"],"value"=>value))
        if enabled
            if owned
                out===candidates && (out=copy(candidates))
                out[i]=copy(c)
            end
            out[i]["priority"]+=value
        end
    end
    trace["status"]=isempty(trace["contributions"]) ? "no_matching_feasible_candidate" : enabled ? "applied" : "shadow"
    trace["applied"]=trace["status"]=="applied"
    out,trace
end
