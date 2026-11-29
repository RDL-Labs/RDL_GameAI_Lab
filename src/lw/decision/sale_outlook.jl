# A sale announcement is a search for acceptable terms, not a free transfer.
# These are owner-local, conditional agreement forecasts. They never claim a
# peer currently owns the requested payment. Actual negotiation revalues terms.
function sale_known_foods(map,state)
    known=trade_request_recall(map)
    for (key,observed) in get(get(map,"food_conditions",D()),"views",D())
        get(observed,"fresh",0)>0 || continue
        kind=tryparse(Int,last(split(key,":")))
        kind!==nothing && kind in RDLBody.FOOD_KIND_IDS && push!(known,kind)
    end
    if state!==nothing
        for memory in get(state,"exchange_relations",Any[])
            get(memory,"successes",0)>0 || continue
            append!(known,findall(>(0),memory["give"]["food"]))
        end
    end
    sort!(unique!(known))
end

function sale_payment_hypotheses(map,state,kind,quantity,stock)
    hypotheses=Any[];seen=Set{Any}()
    function add(give,want,source;peer=nothing)
        all(stock.>=give) && any(>(0),give) || return
        give[kind]>want[kind] || return # must supply the advertised kind on net
        key=(Tuple(give),Tuple(want));key in seen && return
        push!(seen,key)
        push!(hypotheses,(give=copy(give),want=copy(want),source=source,peer=peer))
    end
    if state!==nothing
        for memory in get(state,"exchange_relations",Any[])
            get(memory,"successes",0)>0 || continue
            given=memory["give"];wanted=memory["want"]
            # Do not attribute all proceeds of a mixed tender to one component.
            isempty(given["items"]) && isempty(wanted["items"]) || continue
            findall(>(0),given["food"])==[kind] || continue
            add(given["food"],wanted["food"],"experienced_terms";peer=memory["partner"])
        end
    end
    given=zeros(Int,length(stock));given[kind]=quantity
    for desired in trade_request_recall(map)
        wanted=zeros(Int,length(stock));wanted[desired]=quantity
        # Initial one-unit terms use the caller's existing quantity convention.
        # A wish is not evidence of supply, acceptance, or a learned market price.
        add(given,wanted,"requested_terms")
    end
    add(given,zeros(Int,length(stock)),"no_payment")
    hypotheses
end

function sale_offer_candidates(map,body,gut,stock;state=nothing,relation=nothing,kitchen=nothing,items=nothing,quantity=1)
    stock===nothing && return Any[]
    security=get(map,"food_security",food_security(relation))
    valuation=trade_valuation_context(body,gut,security,D(),nothing)
    weights=food_trade_weights(body,gut;map,kitchen)
    actor=state===nothing ? get(map,"actor",kitchen===nothing ? nothing : kitchen.actor) : state["actor"]
    salt=actor===nothing ? nothing : owned_cooking_salt(items,map,actor,true)
    salts=salt===nothing ? Int[] : [salt]
    use_model=get(map,"trade_use_outlook",false) ? trade_use_model(map,kitchen,body,gut,salts) : nothing
    evaluation_model=D("mode"=>"compound","weights"=>weights,"valuation"=>valuation,"use_model"=>use_model)
    rows=Any[]
    for kind in sale_known_foods(map,state)
        stock[kind]>=quantity || continue
        best=nothing
        for terms in sale_payment_hypotheses(map,state,kind,quantity,stock)
            after=stock.-terms.give.+terms.want
            material=sum(weights[k]*(log1p(after[k])-log1p(stock[k])) for k in eachindex(stock))
            use_transition=use_model===nothing ? nothing : trade_use_delta(stock,after,length(salts),length(salts),weights,use_model)
            use_transition===nothing || (material+=use_transition.correction)
            gradient=trade_compound_gradient(stock,after,material,valuation)
            # Refine terms for the same sale, then compare sale/buy/hold in the
            # existing common loop. When trade_opportunity is enabled, its
            # final-success probability is applied once, not also by memory.
            # The legacy OFF path compares conditional value directly.
            if best===nothing || gradient["total"]>best["gradient"]["total"]
                best=D("kind"=>kind,"quantity"=>terms.give[kind],"gradient"=>gradient,
                    "forecast_stage"=>"conditional_agreement","terms_source"=>terms.source,
                    "give_food"=>terms.give,"want_food"=>terms.want,
                    "experience_peer"=>terms.peer,"payment_observed"=>false,
                    "use_transition"=>use_transition,"evaluation_model"=>evaluation_model)
            end
        end
        best!==nothing && best["gradient"]["total"]>0 && push!(rows,best)
    end
    rows
end
