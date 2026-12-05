# Current visible posture only; missing observation is not proof of wakefulness.
function trade_observed_sleep!(state,sight)
    state["observed_sleeping"]=sight===nothing ? String[] : String[p["ref"] for p in sight["peers"] if get(p,"sleeping",nothing)===true]
end
trade_peer_sleeping(state,peer)=peer in get(state,"observed_sleeping",String[])
function trade_awake_view(state,view)
    view===nothing && return nothing
    isempty(get(state,"observed_sleeping",String[])) && return view
    filtered=copy(view)
    filtered["trade_partners"]=filter(p->!trade_peer_sleeping(state,p),get(view,"trade_partners",String[]))
    filtered["incoming"]=filter(o->!trade_peer_sleeping(state,o["proposer"]),get(view,"incoming",Any[]))
    filtered
end
# Optional possession changes use the same observable interest as pickup,
# common BasicLoop selection, and owner-local social MB predictions. Unobserved
# peer stock, hidden kind, preference and valuation are not read by this policy.
include("trade_communication.jl")
include("trade_use_outlook.jl")
function item_social_state!(state)
    get!(state,"social") do
        a=state["actor"]
        D("offer"=>BasicLoop("$a:items-offer";probabilistic=true,seed=state["loop"].seed),
          "response"=>BasicLoop("$a:items-response";probabilistic=true,seed=state["loop"].seed),
          "pending"=>nothing,"next_us"=>0,"records"=>Any[],"decisions"=>0,
          "candidates"=>0,"continued"=>0,"proposed"=>0,"accepted"=>0,"declined"=>0)
    end
end

function item_subjective_values(state,view;stock=nothing,weights=nothing,features=nothing)
    own=vcat(view["own"]["held"],view["own"]["stored"])
    values=Dict{Int,Float64}()
    for row in Iterators.flatten((own,view["visible"]))
        f=features===nothing ? incidental_item_feature(row) : features[row];f===nothing && continue
        values[Int(row["ref"])]=max(incidental_item_interest(f),item_exchange_option(state,f;stock,weights))
    end
    values
end

function item_social_utility(items,stock,values,weights;prepared=nothing)
    groups=Dict{String,Tuple{Int,Float64}}()
    for r in Iterators.flatten((items["held"],items["stored"]))
        f=prepared===nothing ? incidental_item_feature(r) : prepared.features[r];f===nothing && continue
        key=prepared===nothing ? incidental_item_key(f) : prepared.keys[r];n,v=get(groups,key,(0,0.))
        groups[key]=(n+1,v+get(values,Int(r["ref"]),0.))
    end
    sum((v/n*log1p(n)/log(2) for (n,v) in Base.values(groups));init=0.)+
        sum(weights[k]*log1p(stock===nothing ? 0 : stock[k]) for k in eachindex(weights))
end

# Ephemeral observation preparation: row identity preserves conflicting duplicate
# observations. Bundle lookup keeps the old first-ref rule; value lookup keeps
# its last-valid-ref rule. Nothing is attached to memories or checkpoints.
function item_social_prepare(state,view,stock,weights)
    rows=collect(Iterators.flatten((view["own"]["held"],view["own"]["stored"])))
    features=IdDict{Any,Any}();keys=IdDict{Any,String}();by_ref=Dict{Int,Any}()
    for row in Iterators.flatten((rows,view["visible"]))
        f=get!(features,row) do;incidental_item_feature(row);end
        f===nothing || (keys[row]=incidental_item_key(f))
        ref=Int(row["ref"])
        haskey(by_ref,ref) || (by_ref[ref]=f)
    end
    common=(rows=rows,refs=Set(Int(r["ref"]) for r in rows),features=features,keys=keys,by_ref=by_ref)
    values=item_subjective_values(state,view;stock,weights,features)
    before=item_social_utility(view["own"],stock,values,weights;prepared=common)
    merge(common,(values=values,before=before))
end

function item_social_actual(plan,result)
    result["status"]=="exchanged" || return 0.
    before=result["own_before"];after=result["own_after"]
    material=item_social_utility(after["items"],after["food"],plan["values"],plan["weights"])-
        item_social_utility(before["items"],before["food"],plan["values"],plan["weights"])
    if haskey(plan,"use_model")
        model=plan["use_model"]
        material+=trade_use_delta(before["food"],after["food"],trade_use_salts(before["items"],model),trade_use_salts(after["items"],model),plan["weights"],model).correction
    elseif haskey(plan,"salt_unit")
        pairs(x)=min(x["food"][5],count(r->r["ref"] in plan["salt_refs"],Iterators.flatten((x["items"]["held"],x["items"]["stored"]))))
        material+=plan["salt_unit"]*(pairs(after)-pairs(before))
    end
    haskey(plan,"valuation") ? trade_compound_gradient(before["food"],after["food"],material,plan["valuation"];realized=true)["total"] :
        material+get(plan,"relation_value",0.)-.002 # previously saved trials
end

function item_social_resolve!(mind,plan,result;relation=nothing,state=nothing)
    actual=item_social_actual(plan,result);success=result["status"]=="exchanged"
    role=plan["item_social_role"]
    # Sending an offer is not acquiring anything. Only the eventual receipt
    # resolves its frozen prediction; a negative subjective outcome stays negative.
    resolve_prediction!(mind[role],plan["source"],plan["expected"],actual;
        fulfilled=success,tolerance=.01) || return false
    state!==nothing && item_exchange_learn!(state,plan,result)
    gradient_result!(relation,plan["source"],result["status"];actual,now=result["us"])

    if relation!==nothing
        social_relation_event!(relation,plan["partner"],role=="offer" ? "trade_offer" : "trade_response",
            plan["source"],result["us"];outcome=result["status"],value=actual,context=plan["context"])
    end
    if success && relation!==nothing && haskey(get(plan,"valuation",D()),"investment")
        terms=get(plan,"terms",D())
        if sum(get(terms,"give_food",Int[]))>0 || !isempty(get(terms,"give_items",Int[]))
            trade_investment_register!(relation,plan["partner"],plan["source"],result["us"],plan["valuation"]["investment"])
        end
    end
    item_push!(mind["records"],D("source"=>plan["source"],"partner"=>plan["partner"],
        "action"=>plan["action"],"status"=>result["status"],"expected"=>plan["expected"],
        "actual"=>actual,"subjective_gain"=>get(plan,"subjective_gain",nothing),
        "reason"=>get(result,"reason",nothing),"counter_of"=>get(plan,"counter_of",nothing),
        "exchange_evidence"=>get(plan,"exchange_evidence",nothing),
        "necessity"=>get(plan,"necessity",nothing),
        "terms"=>get(plan,"terms",nothing),"us"=>result["us"]),64)
    haskey(plan,"use_transition") && (last(mind["records"])["use_transition"]=plan["use_transition"])
    true
end

function item_social_observe!(state,view;relation=nothing)
    haskey(state,"social") || return
    mind=state["social"];p=mind["pending"];p===nothing && return
    for n in view["notices"]
        get(n,"offer_id",nothing)==p["offer_id"] || continue
        n["status"] in ("exchanged","declined","expired","unavailable") || continue
        item_social_resolve!(mind,p,n;relation,state);mind["pending"]=nothing;return
    end
end

function item_social_gain(own,stock,values,weights,give,want,gf,wf;visible=Any[],prepared=nothing)
    refs=prepared===nothing ? Set(Int(x["ref"]) for x in Iterators.flatten((own["held"],own["stored"]))) : prepared.refs
    all(in(refs),give) && all(haskey(values,id) for id in want) || return nothing
    all(stock.>=gf) || return nothing
    rows=prepared===nothing ? collect(Iterators.flatten((own["held"],own["stored"]))) : prepared.rows
    additions=filter(r->r["ref"] in want,visible)
    length(additions)==length(want) || return nothing
    after=D("held"=>vcat(filter(r->!(r["ref"] in give),rows),additions),"stored"=>Any[])
    before=prepared===nothing ? item_social_utility(own,stock,values,weights) : prepared.before
    relational_transition(before,item_social_utility(after,stock.-gf.+wf,values,weights;prepared)).delta
end

function item_social_plan!(state,view,body,gut,stock,now;map=nothing,kitchen=nothing,relation=nothing,require_need=false,allow_start=true,communication=nothing,compare_incoming=false,requested_food=nothing,supply_request=nothing)
    require_need && error("necessity admission was replaced by compound trade valuation")
    view=trade_awake_view(state,configured_negotiation_view(state,view))
    view===nothing && return nothing
    body_alive(body) && body.strain<.8 && body.damage<1 || return nothing
    mind=item_social_state!(state)
    incoming=get(view,"incoming",Any[])
    response=!isempty(incoming)
    !response && !allow_start && return nothing
    security=map===nothing ? food_security(relation) : get(map,"food_security",food_security(relation));need=trade_food_need(body,gut,stock;security)
    (!response && (now<mind["next_us"] || mind["pending"]!==nothing || view["outgoing"]!==nothing)) && return nothing
    mind["next_us"]=now+64_000_000
    role=response ? "response" : "offer";loop=mind[role]
    loop.trial===nothing || return nothing
    item_exchange_memory!(state)
    weights=stock===nothing ? zeros(length(RDLBody.FOOD_KIND_IDS)) : food_trade_weights(body,gut;map,kitchen)
    available=stock===nothing ? zeros(Int,length(RDLBody.FOOD_KIND_IDS)) : copy(stock)
    prepared=item_social_prepare(state,view,available,weights)
    salted=kitchen===nothing ? nothing : food_use_forecast(map,kitchen.foods,state["actor"],RDLBody.FISH_FOOD,true,gut,body_energy(body),kitchen.facilities,kitchen.position;processing=kitchen.processing,salted=true)
    unit=salted===nothing ? 0. : max(0.,.2+.6body_demand(body)+food_taste_value(salted.liking,body_energy(body),gut)-salted.cost-weights[RDLBody.FISH_FOOD])
    salts=Set(Int(row["ref"]) for row in Iterators.flatten((prepared.rows,view["visible"])) if recognized_salt(map,row))
    values=prepared.values
    use_model=map!==nothing && get(map,"trade_use_outlook",false) ? trade_use_model(map,kitchen,body,gut,salts) : nothing
    if use_model!==nothing
        # Recognized cooking material is valued through its use, not added twice.
        for ref in salts;values[ref]=0.;end
        prepared=merge(prepared,(before=item_social_utility(view["own"],available,values,weights;prepared),))
    end
    context=D("need"=>body_demand(body))
    candidates=Any[]
    peer_valuations=D()
    recall_support=D() # local: never survives selection or experience updates
    fit_materials=IdDict{Any,ItemFitMaterial}() # query/prototype preparation shared within this decision
    supply_audit=supply_request===nothing ? nothing : D("evaluated"=>0,"unfavorable"=>0,"feasible"=>0)
    supply_audit===nothing || (state["last_supply_evaluation"]=supply_audit)
    function candidate(other,give,want,gf,wf;offer_id=nothing,counter=false)
        # Normalize proposals, not already-agreed incoming contracts. Removing
        # a neutral item round-trip must also remove its aid/investment cues.
        if !response || counter
            give,want=trade_net_items(prepared,give,want,salts)
        end
        # Optional explicit request narrows new proposals, not the recipient's consent.
        !response && requested_food!==nothing && wf[requested_food]<=gf[requested_food] && return
        stock===nothing && (any(!iszero,gf) || any(!iszero,wf)) && return
        supply_request!==nothing && (!response || counter) && (gf[supply_request.kind]<=wf[supply_request.kind] || any(k->k!=supply_request.kind && gf[k]>0,eachindex(gf))) && return
        # New requests and counteroffers stay within the observed warehouse.
        # An incoming offer is its own evidence; execution revalidates ownership.
        (!response || counter) && any(k->wf[k]>observed_food_candidate_count(view,other,k) && !(supply_request!==nothing && other==supply_request.partner && k in supply_request.known_kinds),eachindex(wf)) && return
        supply_audit===nothing || (supply_audit["evaluated"]+=1)
        relief=trade_food_relief(body,gut,stock,gf,wf;security)
        isempty(intersect(give,want)) || return
        (!isempty(give) || !isempty(want) || any(!iszero,gf) || any(!iszero,wf)) && sum(gf)<=4 && sum(wf)<=4 || return
        gain=item_social_gain(view["own"],available,values,weights,give,want,gf,wf;visible=view["visible"],prepared)
        gain===nothing && return
        use_model!==nothing && trade_use_equivalent(prepared,give,want,gf,wf,salts) && return
        before_salt=length(intersect(prepared.refs,salts))
        after_salt=before_salt-count(in(salts),give)+count(in(salts),want)
        use_transition=nothing
        if use_model===nothing
            gain+=unit*(min(after_salt,available[5]-gf[5]+wf[5])-min(before_salt,available[5]))
        else
            use_transition=trade_use_delta(available,available.-gf.+wf,before_salt,after_salt,weights,use_model)
            gain+=use_transition.correction
        end
        observed,trace,valuation=get!(peer_valuations,other) do
            observed=social_observed_context(relation,other,context)
            trace=relation===nothing ? nothing : social_relation_bias(relation,other,
                response ? "trade_response" : "trade_offer";situation=observed,H=loop.H)
            valuation=trade_valuation_context(body,gut,security,observed,trace;food_enabled=stock!==nothing)
            forecast=trade_investment_forecast(relation,other)
            if forecast!==nothing;valuation["investment"]=forecast;valuation["relationship"]=0.;end
            (observed,trace,valuation)
        end
        if haskey(valuation,"investment") && isempty(give) && !any(!iszero,gf)
            valuation=copy(valuation);valuation["investment"]=merge(valuation["investment"],D("value"=>0.))
        end
        gradient=trade_compound_gradient(available,available.-gf.+wf,gain,valuation)
        relation_value=gradient["relationship"]
        subjective=gradient["total"]
        # A valuation admissibility band, not a probability of accepting a loss.
        # Need/taste, possessions and social MB evidence remain owner-relative.
        if use_model===nothing ? subjective<-.01 : subjective<=0.
            supply_audit===nothing || (supply_audit["unfavorable"]+=1)
            return
        end
        exchange_give=item_exchange_prepared_bundle(prepared.by_ref,give,gf);exchange_want=item_exchange_prepared_bundle(prepared.by_ref,want,wf)
        (exchange_give===nothing || exchange_want===nothing) && return
        key=item_exchange_key(other,exchange_give,exchange_want)
        support=get!(recall_support,key) do
            item_exchange_support(state,exchange_give,exchange_want,other,context,loop.H;materials=fit_materials)
        end
        evidence=item_exchange_prediction(support,exchange_give,exchange_want)
        prior=trace===nothing ? .5 : trace["profile"]["trade_probability"]
        probability=response && !counter ? 1. : (2prior+evidence.predicted)/(2+evidence.successes+evidence.failures)
        communication_prediction=trade_communication_prediction(probability,communication,other,offer_id,now)
        communication_prediction===nothing || (probability=communication_prediction["probability"])
        field=relational_transition(0.,subjective;probability)
        future=get(gradient,"investment",0.)
        # field ranks total prospective value; expected is the immediate trial only.
        expected=field.expected-probability*future
        # Shape-based methods generalize over object IDs. Actual refs bind only
        # the current transfer. The bounded method table is shared-loop machinery.
        supply_audit===nothing || (supply_audit["feasible"]+=1)
        action=counter ? "item_counter" : response ? "item_accept" : "item_offer"
        push!(candidates,D("method"=>"$action:$key",
            "action"=>action,"question"=>"subjective_possession_value",
            "components"=>D("expected"=>4expected,"investment"=>4probability*future,"relation"=>haskey(valuation,"investment") || trace===nothing ? 0. : trace["weight"]),"priority"=>4expected+4probability*future+(haskey(valuation,"investment") || trace===nothing ? 0. : trace["weight"]),
            "expected"=>expected,"gain"=>gain,"subjective_gain"=>subjective,"relation_value"=>relation_value,"partner"=>other,"trace"=>trace,
            "compound_gradient"=>gradient,"valuation"=>valuation,
            "exchange_give"=>exchange_give,"exchange_want"=>exchange_want,
            "relational_field"=>field,
            "necessity"=>D("purpose"=>"food_security","before"=>need,"relief"=>relief,"required"=>false),
            "exchange_evidence"=>D("successes"=>evidence.successes,"failures"=>evidence.failures),
            "observed_context"=>observed,"terms"=>D("give_items"=>copy(give),"want_items"=>copy(want),"give_food"=>copy(gf),"want_food"=>copy(wf)),
            "give_items"=>give,"want_items"=>want,"give_food"=>gf,"want_food"=>wf,"offer_id"=>offer_id))
        communication_prediction===nothing || (candidates[end]["communication_prediction"]=communication_prediction)
        use_transition===nothing || (candidates[end]["use_transition"]=use_transition)
    end
    if response
        # Opt-in concurrent proposals: evaluate each using the same subjective
        # valuation, then select once. Default retains the first-offer policy.
        response_candidates=Any[]
        for o in (compare_incoming ? incoming : incoming[1:1])
        candidates=Any[]
        candidate(o["proposer"],o["want_items"],o["give_items"],o["want_food"],o["give_food"];offer_id=o["id"])
        if isempty(candidates) && view["outgoing"]===nothing && mind["pending"]===nothing && get(o,"round",0)<configured_negotiation_limit(get(view,"configured_negotiation",false))
            give=Int.(o["want_items"]);want=Int.(o["give_items"])
            gf=Int.(o["want_food"]);wf=Int.(o["give_food"])
            # Local changes use only the warehouse observation in this view.
            for row in Iterators.take(view["visible"],8)
                get(row,"holder",nothing)==o["proposer"] || continue
                id=Int(row["ref"]);id in want && continue
                length(want)<4 && candidate(o["proposer"],give,vcat(want,id),gf,wf;offer_id=o["id"],counter=true)
                candidate(o["proposer"],give,[id],gf,wf;offer_id=o["id"],counter=true)
            end
            if stock!==nothing
                for k in RDLBody.FOOD_KIND_IDS, n in 1:(4-sum(wf))
                    more=copy(wf);more[k]+=n
                    candidate(o["proposer"],give,want,gf,more;offer_id=o["id"],counter=true)
                end
            end
            for id in give
                candidate(o["proposer"],filter(!=(id),give),want,gf,wf;offer_id=o["id"],counter=true)
            end
            for k in RDLBody.FOOD_KIND_IDS
                gf[k]>0 || continue
                less=copy(gf);less[k]-=1
                candidate(o["proposer"],give,want,less,wf;offer_id=o["id"],counter=true)
            end
            # Private stock is an owner's source of alternatives, never a peer
            # observation. Only a selected counteroffer publishes its quantities.
            # Reuse the same need/taste/security/relation admission as other terms.
            if stock!==nothing && any(!iszero,gf)
                for kind in eachindex(available), quantity in 1:min(4,available[kind])
                    gf[kind]>0 && continue # quantity changes already considered above
                    alternative=zeros(Int,length(available));alternative[kind]=quantity
                    candidate(o["proposer"],give,want,alternative,wf;offer_id=o["id"],counter=true)
                    # The alternative may need compensation. Use visible objects
                    # and announced food only; do not inspect the peer's warehouse.
                    for row in Iterators.take(view["visible"],8)
                        get(row,"holder",nothing)==o["proposer"] || continue
                        ref=Int(row["ref"]);ref in want && continue
                        length(want)<4 && candidate(o["proposer"],give,vcat(want,ref),alternative,wf;offer_id=o["id"],counter=true)
                    end
                    for requested_kind in eachindex(available), requested_quantity in 1:(4-sum(wf))
                        wf[requested_kind]+requested_quantity<=observed_food_candidate_count(view,o["proposer"],requested_kind) || continue
                        compensation=copy(wf);compensation[requested_kind]+=requested_quantity
                        candidate(o["proposer"],give,want,alternative,compensation;offer_id=o["id"],counter=true)
                    end
                end
            end
            if !isempty(candidates)
                candidates=item_exchange_refine(candidates)
                sort!(candidates;by=c->(-(trade_investment_enabled(relation) ? c["relational_field"].expected : c["expected"]),c["method"]))
                length(candidates)>32 && resize!(candidates,32)
                for c in candidates;c["observation_log_prior"]=-log(length(candidates));end
            end
        end
        if !configured_negotiation_adjusting(get(view,"configured_negotiation",false),candidates)
        push!(candidates,D("method"=>"decline:$(o["proposer"])","action"=>"item_decline",
            "question"=>"subjective_possession_value","priority"=>0.,"expected"=>0.,
            "offer_id"=>o["id"],"partner"=>o["proposer"],"trace"=>nothing))
        end
        append!(response_candidates,candidates)
        end
        candidates=response_candidates
    else
        partners=social_peer_scope!(relation,get(view,"trade_partners",String[]),loop,need,now)
        # A heard request permits offering OWN stock and asking for a remembered
        # food in return. Requested terms are not observations of peer stock.
        if supply_request!==nothing && supply_request.partner in partners && stock!==nothing
            other=supply_request.partner;kind=supply_request.kind
            for n in 1:min(4,available[kind])
                gf=zeros(Int,length(available));gf[kind]=n
                candidate(other,Int[],Int[],gf,zeros(Int,length(available)))
                for wanted in supply_request.known_kinds, m in 1:4
                    wanted==kind && continue
                    wf=zeros(Int,length(available));wf[wanted]=m
                    candidate(other,Int[],Int[],gf,wf)
                end
            end
        end
        # Food-only exchanges share valuation, consent, negotiation and receipts
        # with physical items. Start with one unit; existing refinement varies quantities.
        if stock!==nothing
            for other in partners, give_kind in eachindex(available), want_kind in eachindex(available)
                give_kind!=want_kind && available[give_kind]>0 && observed_food_candidate_count(view,other,want_kind)>0 || continue
                gf=zeros(Int,length(available));wf=zeros(Int,length(available))
                gf[give_kind]=1;wf[want_kind]=1
                candidate(other,Int[],Int[],gf,wf)
            end
        end
        own=Iterators.take(view["own"]["held"],4)
        if stock!==nothing
            # Tender a possession for needed, observed food.
            for other in partners, held in own, k in eachindex(available), n in 1:min(4,observed_food_candidate_count(view,other,k))
                wf=zeros(Int,length(RDLBody.FOOD_KIND_IDS));wf[k]=n
                candidate(other,[Int(held["ref"])],Int[],zeros(Int,length(RDLBody.FOOD_KIND_IDS)),wf)
            end
        end
        # Recall previously successful bundles, binding their features to things
        # currently owned/visible. This also permits learned item-for-food offers.
        memories=sort(collect(get(state,"exchange_relations",Any[]));by=m->(-m["successes"],-m["last_us"],m["key"]))
        for m in Iterators.take(filter(m->m["successes"]>0,memories),min(8,mb_retrieval_budget(loop.H))), other in partners
            give=item_exchange_bind(state,m["give"]["items"],view["own"]["held"];partial=true)
            want=item_exchange_bind(state,m["want"]["items"],filter(r->get(r,"holder",nothing)==other,view["visible"]);partial=true)
            (give===nothing || want===nothing) && continue
            for terms in item_exchange_neighbors(give,want,m["give"]["food"],m["want"]["food"],
                view["own"]["held"],filter(r->get(r,"holder",nothing)==other,view["visible"]))
                candidate(other,terms...)
            end
        end
        # Only currently visible possessions of a contact partner can be requested.
        candidate_rows=length(partners)<length(get(view,"trade_partners",String[])) ?
            Iterators.filter(r->get(r,"holder",nothing) in partners,view["visible"]) : view["visible"]
        for r in Iterators.take(candidate_rows,8)
            other=get(r,"holder",nothing)
            other in partners || continue
            candidate(other,Int[],[Int(r["ref"])],zeros(Int,length(RDLBody.FOOD_KIND_IDS)),zeros(Int,length(RDLBody.FOOD_KIND_IDS)))
            for held in own
                candidate(other,[Int(held["ref"])],[Int(r["ref"])],zeros(Int,length(RDLBody.FOOD_KIND_IDS)),zeros(Int,length(RDLBody.FOOD_KIND_IDS)))
            end
            for k in eachindex(available), n in 1:min(4,available[k])
                available[k]>0 || continue
                gf=zeros(Int,length(RDLBody.FOOD_KIND_IDS));gf[k]=n
                candidate(other,Int[],[Int(r["ref"])],gf,zeros(Int,length(RDLBody.FOOD_KIND_IDS)))
            end
        end
        # Gift proposals use the same recipient acceptance and valuation route.
        for other in partners, held in own
            candidate(other,[Int(held["ref"])],Int[],zeros(Int,length(RDLBody.FOOD_KIND_IDS)),zeros(Int,length(RDLBody.FOOD_KIND_IDS)))
        end
        # Refine feasible seed offers locally, just as movement refines heading.
        for seed in Iterators.take(copy(candidates),32)
            other=seed["partner"]
            for terms in item_exchange_neighbors(seed["give_items"],seed["want_items"],seed["give_food"],seed["want_food"],
                view["own"]["held"],filter(r->get(r,"holder",nothing)==other,view["visible"]))
                candidate(other,terms...)
            end
        end
        isempty(candidates) && return nothing
        candidates=item_exchange_refine(candidates)
        sort!(candidates;by=c->(-c["expected"],c["method"]))
        length(candidates)>32 && resize!(candidates,32)
        for c in candidates;c["observation_log_prior"]=-log(length(candidates));end
        push!(candidates,D("method"=>"continue_activity","action"=>"continue","priority"=>.5,
            "observation_log_prior"=>4context["need"],"question"=>"continue_parent_activity"))
    end
    # Equivalent edits (e.g. append vs replace an empty requested list) and
    # visually equivalent objects are one MB method, not extra lottery tickets.
    candidates=item_exchange_refine(candidates)
    proposals=count(c->c["action"] in ("item_offer","item_counter"),candidates)
    for c in candidates
        c["action"] in ("item_offer","item_counter") && (c["observation_log_prior"]=-log(proposals))
    end
    incidental_item_bound_methods!(D("loop"=>loop),candidates)
    source="items:$role:$(state["actor"]):$now"
    plan=choose_method!(loop,candidates,source)
    gradient_capture!(relation,loop,candidates,plan,source,now;channel="item_trade")
    mind["decisions"]+=1;mind["candidates"]+=length(candidates)
    if plan["action"]=="continue"
        gradient_result!(relation,source,"continued";now)
        mind["continued"]+=1
        resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        return nothing
    end
    evidence=get(plan,"exchange_evidence",nothing)
    if evidence!==nothing && evidence["successes"]>0
        state["exchange_recalled_choices"]=get(state,"exchange_recalled_choices",0)+1
    end
    merge!(plan,D("item_social_role"=>role,"source"=>source,"values"=>values,
        "salt_refs"=>salts,"salt_unit"=>unit,"weights"=>weights,"context"=>get(plan,"observed_context",context),"portable_item_action"=>true))
    use_model===nothing || (plan["use_model"]=use_model)
    if plan["action"] in ("item_offer","item_counter")
        plan["target"]=plan["partner"]
        plan["action"]=="item_offer" && delete!(plan,"offer_id")
    else
        for k in ("give_items","want_items","give_food","want_food");pop!(plan,k,nothing);end
    end

    if relation!==nothing && plan["trace"]!==nothing
        social_relation_use!(relation,plan["partner"],response ? "trade_response" : "trade_offer",
            source,now,plan["trace"];action=plan["action"])
    end
    plan
end

function item_social_executed!(state,plan,result;relation=nothing)
    mind=state["social"]
    if startswith(string(get(result,"reason",nothing)),"language_")
        # Unheard/unknown is not the peer refusing the material terms. Close the
        # selected local attempt without success, reward or refusal learning.
        resolved=resolve_method!(mind[plan["item_social_role"]],plan["source"],nothing,nothing;
            creditable=false,goal_H_increment=0.)
        item_push!(mind["records"],D("source"=>plan["source"],"partner"=>plan["partner"],
            "action"=>plan["action"],"status"=>"communication_unresolved",
            "reason"=>result["reason"],"us"=>result["us"]),64)
        return resolved
    end
    if result["status"]=="offered"
        mind["pending"]!==nothing && mind["pending"]["offer_id"]==result["offer_id"] && return false
        mind["pending"]=merge(deepcopy(plan),D("offer_id"=>result["offer_id"],
            "counter_of"=>plan["action"]=="item_counter" ? plan["offer_id"] : nothing))
        gradient_result!(relation,plan["source"],"offered";now=result["us"])
        mind["proposed"]+=1
        plan["action"]=="item_counter" && (mind["counterproposed"]=get(mind,"counterproposed",0)+1)
    else
        item_social_resolve!(mind,plan,result;relation,state) || return false
        result["status"]=="exchanged" && (mind["accepted"]+=1)
        result["status"]=="declined" && (mind["declined"]+=1)
    end
    true
end
function item_social_snapshot(mind)
    D("offer"=>loop_snapshot(mind["offer"]),"response"=>loop_snapshot(mind["response"]),
        "need_skipped"=>get(mind,"need_skipped",0),
        "pending"=>deepcopy(mind["pending"]),"records"=>deepcopy(mind["records"]),"counterproposed"=>get(mind,"counterproposed",0),
        (k=>mind[k] for k in ("decisions","candidates","continued","proposed","accepted","declined"))...)
end
