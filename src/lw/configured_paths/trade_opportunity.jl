# 暫定固定: scene.camp_trade_opportunity=false (既定OFF)。通常LWでも明示ONのみ。
# 日次上限を外し、本人の取引勾配と結果残差で再試行を評価する。
# 初期成功見込みと呼びかけ費用は暫定。将来は実際の所要時間・経験から見積もる。
# 他者の非公開在庫は読まない。無返答は在庫不存在の証明ではない。
const TRADE_OPPORTUNITY_RULES=(initial_probability=.5,effort=.25)
include("../decision/trade_call_outcome.jl")
configured_trade_opportunity_enabled(state)=haskey(state,"trade_opportunity") && get(state,"configured_trade_opportunity_active",true)
function configured_trade_opportunity_enable!(state)
    state["configured_trade_opportunity_active"]=true
    get!(() -> D("evidence"=>D(),"pending"=>nothing,"ready_home"=>false),state,"trade_opportunity")
end
# 通常LWでは日次開始制限の状態と呼びかけ状態が別の辞書にある。
# 両方へ設定を渡す。学習状態の辞書共有・コピーは行わない。
function configured_trade_opportunity_setup!(states,incidental,enabled)
    enabled && incidental===nothing && error("trade opportunity requires incidental items")
    for actor in keys(states)
        states[actor]["configured_trade_uncapped"]=enabled
        incidental===nothing && continue
        incidental[actor]["configured_trade_opportunity_active"]=enabled
        enabled && configured_trade_opportunity_enable!(incidental[actor])
    end
end
function configured_trade_opportunity_score(state,key,benefit)
    evidence=get(state["trade_opportunity"]["evidence"],key,nothing)
    probability=evidence===nothing ? TRADE_OPPORTUNITY_RULES.initial_probability :
        (evidence["successes"]+TRADE_OPPORTUNITY_RULES.initial_probability)/(evidence["trials"]+1)
    residual=evidence===nothing ? 0. : evidence["H"]
    expected=max(0.,benefit)*probability
    (priority=expected-residual-TRADE_OPPORTUNITY_RULES.effort,expected=expected,probability=probability,H=residual)
end
function configured_trade_opportunity_begin!(state,key,benefit,event;evaluation_model=nothing,stock=nothing,object_weights=nothing)
    state["trade_opportunity"]["pending"]===nothing || return false
    forecast=configured_trade_opportunity_score(state,key,benefit)
    state["trade_opportunity"]["pending"]=D("key"=>key,"expected"=>forecast.expected,"benefit"=>benefit,"event"=>event["id"],
        "started_us"=>get(event,"created_us",0),"probability"=>forecast.probability,
        "evaluation_model"=>trade_call_evaluation_model(state,evaluation_model,stock;object_weights))
    state["trade_opportunity"]["ready_home"]=false
    true
end
function configured_trade_opportunity_finish!(state,success,now;reason,result=nothing,event_id=nothing)
    configured_trade_opportunity_enabled(state) || return
    opportunity=state["trade_opportunity"];trial=opportunity["pending"]
    trial===nothing && return
    event_id!==nothing && event_id!=trial["event"] && return
    check(result===nothing || (get(result,"status",nothing)=="exchanged")==success,"call_result_status")
    evidence=get!(() -> D("trials"=>0,"successes"=>0,"H"=>0.),opportunity["evidence"],trial["key"])
    occurrence=get!(() -> forecast_difference_state(evidence["H"]),evidence,"occurrence_balance")
    terms=get!(() -> forecast_difference_state(),evidence,"terms_balance")
    actual=success ? trade_call_actual(get(trial,"evaluation_model",nothing),result) : nothing
    previous_H=evidence["H"]
    # Distinct forecasts: will an exchange occur, and what will it return IF it
    # occurs? A lucky completion must not erase a shortfall in compensation.
    forecast_difference!(occurrence,trial["expected"],success ? trial["benefit"] : 0.)
    evaluated=success && forecast_difference!(terms,trial["benefit"],actual)
    evidence["trials"]+=1;evidence["successes"]+=success
    evidence["H"]=occurrence["H"]+terms["H"]
    opportunity["pending"]=nothing
    configured_camp_trade_record!(state,"opportunity_result",now;key=trial["key"],event_id=trial["event"],success,reason,
        H=evidence["H"],H_before=previous_H,expected=trial["expected"],conditional_expected=trial["benefit"],actual,
        occurrence_actual=success ? trial["benefit"] : 0.,
        terms_evaluated=evaluated,occurrence_H=occurrence["H"],terms_H=terms["H"],
        terms_residual=evaluated ? trial["benefit"]-actual : nothing,
        food_delta=actual===nothing ? nothing : result["own_after"]["food"].-result["own_before"]["food"],
        offer_id=result===nothing ? nothing : get(result,"offer_id",nothing))
end
function configured_trade_opportunity_cancel!(state,now;reason="responding_to_other_call")
    configured_trade_opportunity_enabled(state) || return
    trial=state["trade_opportunity"]["pending"]
    trial===nothing && return
    state["trade_opportunity"]["pending"]=nothing
    configured_camp_trade_record!(state,"opportunity_interrupted",now;key=trial["key"],reason)
end
# 他の用事・身体要求は呼出側が blocked/demand として渡す。帰宅先・移動は既存処理。
function configured_trade_opportunity_house!(state,house_state,house,position,yaw,now,day_us,rows;blocked=false,demand=0.)
    configured_house_plan!(house_state,house,position,yaw,now,day_us,rows;
        eligible=get(state["trade_opportunity"],"ready_home",false),
        blocked=blocked || configured_camp_trade_busy(state),demand)
end
