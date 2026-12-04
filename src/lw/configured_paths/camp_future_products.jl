# 暫定接続: scene.camp_future_products=false。既知レシピ・質問機会・履行手順。
# 進捗返答は本人の語彙MBのみ。語彙OFF/未知時に正解区分は伝達しない。
# 将来は質問/履行MBへ置換。合意は両者の主観評価、実移転は既存実行器。
include("work_symbol_reports.jl")
function configured_future_begin!(states,maps,world,foods,guts,relations,caller,peer,reply,now;kitchen_for)
    payment=reply["wanted"];payment===nothing && return false
    output=reply["supply"]["output"];stock=foods.personal[caller]
    stock[payment]>0 || return false
    body=world.bodies[caller];gut=guts===nothing ? nothing : guts[caller]
    relation=relations===nothing ? nothing : relations[caller]
    weights=food_trade_weights(body,gut;map=maps[caller],kitchen=kitchen_for(caller))
    after=copy(stock);after[payment]-=1;after[output]+=1
    context=social_observed_context(relation,peer,D("need"=>body_demand(body)))
    trace=relation===nothing ? nothing : social_relation_bias(relation,peer,"trade_offer";situation=context,H=0.)
    valuation=trade_valuation_context(body,gut,get(maps[caller],"food_security",food_security(relation)),context,trace)
    material=sum(weights[k]*(log1p(after[k])-log1p(stock[k])) for k in eachindex(stock))
    buyer=trade_compound_gradient(stock,after,material,valuation)["total"]
    for (actor,value) in ((caller,buyer),(peer,reply["gradient"]["total"]))
        loop=get!(() -> BasicLoop(actor*":future-agree";probabilistic=true,seed=states[actor]["loop"].seed),states[actor],"future_agree_loop")
        source="future:$caller:$peer:$now:$actor"
        choice=choose_method!(loop,[D("method"=>"agree","priority"=>value,"question"=>"communication_opportunity"),D("method"=>"decline","priority"=>0.,"question"=>"communication_opportunity")],source)
        resolve_method!(loop,source,nothing,nothing;creditable=false,goal_H_increment=0.)
        configured_camp_trade_record!(states[actor],"future_consent",now;peer=actor==caller ? peer : caller,value,choice=choice["method"])
        choice["method"]=="agree" || return false
    end
    id="$caller:$peer:$now"
    owner_reply=get(reply,"owner_reply",reply)
    for actor in (caller,peer)
        meeting=states[actor]["camp_trade"]["meeting"]
        # A learned reply can be interpreted differently by each participant.
        # Supplier execution and its own agreement memory use its own terms;
        # the buyer keeps the terms decoded from the audible reply.
        agreed_output=actor==peer ? owner_reply["supply"]["output"] : output
        agreed_payment=actor==peer ? owner_reply["wanted"] : payment
        meeting["future"]=D("id"=>id,"buyer"=>caller,"supplier"=>peer,"output"=>agreed_output,"payment"=>agreed_payment,"benefit"=>max(0.,buyer),"start_us"=>now,"seconds"=>reply["supply"]["ticks"])
        meeting["agreement_id"]=id;meeting["allow_work_question"]=true
        configured_camp_trade_record!(states[actor],"future_agreed",now;id,output=agreed_output,payment=agreed_payment)
    end
    memory=peer_work_state!(states[caller])
    # Heard promise is evidence of intended work, not a visual completion cue.
    memory["peers"][peer]=D("cue"=>"processing","us"=>now,"duration"=>Float64(reply["supply"]["ticks"]),"samples"=>0,"source"=>"promise")
    true
end
function configured_future_questions!(states,world,foods,now,in_camp,sleeping)
    for caller in sort!(collect(keys(states)))
        meeting=configured_camp_trade_state!(states[caller])["meeting"]
        meeting===nothing && continue
        future=get(meeting,"future",nothing)
        future===nothing && continue
        future["buyer"]==caller && get(future,"question_us",now)>=now && continue
        future["buyer"]==caller && haskey(future,"question_us") || continue
        peer=future["supplier"]
        in_camp(caller) && in_camp(peer) && world.hearing[peer] && world.hearing[caller] && !sleeping(peer) && !sleeping(caller) || continue
        question_id="work-question:$(future["id"]):$(future["question_us"])"
        packet=configured_work_symbol_emit!(states[peer],future["id"],question_id,now)
        interpretation=packet===nothing ? (status="unexpressed",ref=nothing,outcome=nothing,updated=false) :
            configured_work_symbol_hear!(states[caller],peer,packet,now)
        delete!(future,"question_us")
        configured_camp_trade_record!(states[caller],"work_reply",now;peer,
            text=packet===nothing ? nothing : packet.text,status=interpretation.status,
            interpreted_ref=interpretation.ref,interpreted_outcome=interpretation.outcome,
            updated=interpretation.updated,source=question_id)
    end
end
function configured_future_plan!(state,meeting,view,body,now)
    future=meeting["future"];actor=state["actor"];peer=meeting["peer"]
    if actor==future["supplier"]
        view===nothing && return nothing
        for offer in get(view,"incoming",Any[])
            give=zeros(Int,8);want=zeros(Int,8);give[future["payment"]]=1;want[future["output"]]=1
            if offer["proposer"]==peer && offer["give_food"]==give && offer["want_food"]==want && isempty(offer["give_items"]) && isempty(offer["want_items"])
                return D("action"=>"item_accept","offer_id"=>offer["id"],"method"=>"agreed_product_receive","configured_rule"=>"camp_future_products")
            end
        end
        return nothing
    end
    if !isempty(meeting["announced"]) && !get(future,"sent",false) && view!==nothing && peer in view["trade_partners"]
        give=zeros(Int,8);want=zeros(Int,8);give[future["payment"]]=1;want[future["output"]]=1
        future["sent"]=true
        return D("action"=>"item_offer","target"=>peer,"give_food"=>give,"want_food"=>want,"method"=>"agreed_product_offer","configured_rule"=>"camp_future_products")
    end
    get(future,"sent",false) && return D("action"=>"scan","direction"=>0,"method"=>"agreed_product_response")
    # Benefit belongs to this agreement, not a different outstanding request.
    meeting["wait_benefit"]=future["benefit"]
    plan=peer_work_wait_plan!(state,meeting,body,now)
    if plan!==nothing && plan["method"]=="ask_peer_work"
        future["question_us"]=now
        configured_camp_trade_record!(state,"work_question",now;peer)
        return D("action"=>"scan","direction"=>0,"method"=>"ask_peer_work","configured_rule"=>"camp_future_products")
    elseif plan!==nothing && plan["method"]=="leave_peer_work"
        configured_camp_trade_state!(state)["meeting"]=nothing
        configured_trade_opportunity_cancel!(state,now;reason="agreed_wait_left")
        return nothing
    end
    plan===nothing ? D("action"=>"scan","direction"=>0,"method"=>"agreed_product_wait") : plan
end

