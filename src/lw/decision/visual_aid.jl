# Initial food-help hypothesis from ambiguous public appearance. Selection and
# transfer prediction use the shared loop and owner-local relation MBs.
function visual_aid_state(actor;seed=0)
    D("loop"=>BasicLoop(actor*":visual-aid";probabilistic=true,seed),
      "pending"=>nothing,"next_us"=>0,"decisions"=>0,"candidates"=>0,
      "selected"=>0,"transferred"=>0,"abandoned"=>0,"records"=>Any[])
end
function visual_aid_close!(s,plan,status;relation=nothing,now=nothing)
    success=status=="transferred"
    changed=resolve_prediction!(s["loop"],plan["visual_aid_source"],plan["expected"],
        status=="abandoned" ? nothing : Float64(success);fulfilled=success,tolerance=.05)
    changed || return false
    s["transferred"]+=Int(success);s["abandoned"]+=Int(status=="abandoned")
    push!(s["records"],D("source"=>plan["visual_aid_source"],"target"=>plan["target"],
        "status"=>status,"expression"=>plan["expression"],"context"=>plan["context"],
        "food_kind"=>plan["food_kind"],"compound_gradient"=>get(plan,"compound_gradient",nothing),
        "expected"=>plan["expected"],"question"=>"food_delivered"))
    length(s["records"])>32 && popfirst!(s["records"])
    gradient_result!(relation,plan["visual_aid_source"],status;actual=status=="abandoned" ? nothing : Float64(success),now)
    if success && haskey(get(plan,"valuation",D()),"investment")
        trade_investment_register!(relation,plan["target"],plan["visual_aid_source"],now,plan["valuation"]["investment"])
    end
    s["pending"]=nothing
    true
end
# Compare one deliverable unit of every visible owned edible kind. The partner's
# expression and recalled relationship are evidence, not access to their body or
# private stock. Taste, own future shortage and help use the same trade valuation.
function visual_aid_candidates(relation,view,body,gut,stock,kinds;at_home=false,map=nothing,kitchen=nothing)
    candidates=Any[]
    (relation===nothing || view===nothing) && return candidates
    body_alive(body) && body_mobility(body)>0 && body.damage<1 || return candidates
    own=zeros(Int,length(RDLBody.FOOD_KIND_IDS))
    if at_home && stock!==nothing
        for kind in eachindex(stock);own[kind]=stock[kind];end
    end
    for kind in kinds;own[kind]+=1;end
    security=map===nothing ? food_security(relation) : get(map,"food_security",food_security(relation))
    loop=get!(()->visual_aid_state(relation["actor"]),relation,"visual_aid")["loop"]
    for peer in view["peers"]
        peer["contact"] && peer["expression"]!==nothing && peer["expression"].distress>0 || continue
        face=peer["expression"];other=peer["ref"]
        for kind in RDLBody.FOOD_KIND_IDS
            own[kind]>0 && RDLBody.food_edible(kind) || continue
            action=kind in kinds ? "give" : "retrieve"
            context=D("need"=>body_demand(body),"distress"=>face.distress,"fear"=>face.fear,
                "give_kind"=>Int(kind),"give_count"=>1)
            # Visible tiredness is a distinct memory condition, not extra food need.
            fatigue=get(face,:fatigue,nothing)
            fatigue===nothing || (context["fatigue"]=fatigue)
            trace=social_relation_bias(relation,other,"give";situation=context,H=loop.H)
            prediction=social_mb_predict(relation,other,"aid_given";situation=context,H=loop.H)
            valuation=trade_valuation_context(body,gut,security,context,trace)
            investment=trade_investment_forecast(relation,other)
            if investment!==nothing
                valuation["investment"]=investment;valuation["relationship"]=0.
            end
            after=copy(own);after[kind]-=1
            weight=food_trade_weight(body,gut,kind;map,kitchen)
            material=weight*(log1p(after[kind])-log1p(own[kind]))
            gradient=trade_compound_gradient(own,after,material,valuation)
            field=relational_transition(0.,gradient["total"];probability=prediction["probability"])
            push!(candidates,D("method"=>"visual_give:$other:kind:$kind","action"=>action,"target"=>other,"food_kind"=>Int(kind),
                "components"=>gradient,"compound_gradient"=>gradient,"valuation"=>valuation,
                "relational_field"=>field,"priority"=>field.expected,"waste_relief"=>gradient["waste_relief"],
                "question"=>"food_delivered","expected"=>prediction["probability"],
                "expression"=>face,"context"=>context,"trace"=>trace,"visual_aid"=>true))
        end
    end
    # One candidate per kind/peer, independent of held-item or stock insertion order.
    sort!(candidates;by=p->(p["target"],p["food_kind"]))
    candidates
end
function visual_aid_plan!(relation,view,body,gut,stock,kinds,now;at_home=false,contacts=Any[],map=nothing,kitchen=nothing,day_us=17_280_000_000)
    (relation===nothing || view===nothing) && return nothing
    check(view["actor"]==relation["actor"] && view["capture_us"]==now,"visual_aid_observation")
    s=get!(()->visual_aid_state(relation["actor"]),relation,"visual_aid")
    s["pending"]===nothing && now<s["next_us"] && return nothing
    able=body_alive(body) && body_mobility(body)>0 && body.damage<1
    peers=[p for p in view["peers"] if p["contact"] && p["expression"]!==nothing &&
        p["expression"].distress>0]
    if s["pending"]!==nothing
        p=s["pending"]
        if !able || now>p["deadline_us"] || !any(x->x["ref"]==p["target"],peers)
            visual_aid_close!(s,p,"abandoned";relation,now);return nothing
        end
        if !(p["food_kind"] in kinds) || !RDLBody.food_edible(p["food_kind"])
            visual_aid_close!(s,p,"abandoned";relation,now);return nothing
        end
        return merge(p,D("action"=>"give"))
    end
    now<s["next_us"] && return nothing
    s["next_us"]=now+64_000_000
    candidates=visual_aid_candidates(relation,view,body,gut,stock,kinds;at_home,map,kitchen)
    isempty(candidates) && return nothing
    source="visual-aid:$now:$(relation["actor"])"
    for candidate in candidates
        candidate["visual_aid_source"]=source;candidate["deadline_us"]=now+64_000_000
    end
    s["decisions"]+=1;s["candidates"]+=length(candidates)
    prior=-log(length(candidates))
    for p in candidates;p["observation_log_prior"]=prior;end
    push!(candidates,D("method"=>"continue","action"=>"continue","priority"=>0.,"question"=>"food_delivered"))
    reconsider=if get(relation,"aid_deliberation_enabled",false)
        for candidate in candidates
            candidate["aid_coarse_security"]=get(candidate,"visual_aid",false) ?
                candidate["expected"]*candidate["compound_gradient"]["security"] : 0.
        end
        (tentative,options)->configured_aid_deliberation!(relation,s["loop"],options,tentative,source,now;
            map,body,gut,stock,kinds,at_home,day_us,channel="visual_aid")
    else
        nothing
    end
    p=choose_method!(s["loop"],candidates,source;reconsider)
    gradient_capture!(relation,s["loop"],candidates,p,source,now;channel="visual_aid")
    if p["action"]=="continue"
        gradient_result!(relation,source,"continued";now)
        resolve_method!(s["loop"],source,nothing,nothing;creditable=false,goal_H_increment=0.)
        return nothing
    end
    s["selected"]+=1;s["pending"]=p;s["next_us"]=now+300_000_000
    social_relation_use!(relation,p["target"],"give",source,now,p["trace"];action=p["action"])
    p
end
function visual_aid_executed!(relation,plan,status;now=nothing)
    get(plan,"visual_aid",false) || return false
    s=relation["visual_aid"]
    plan["action"]=="retrieve" && status!="unavailable" && return false
    visual_aid_close!(s,plan,status;relation,now)
end
function visual_aid_snapshot(s)
    out=deepcopy(s);out["loop"]=loop_snapshot(s["loop"]);out
end
