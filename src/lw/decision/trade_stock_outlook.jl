# Owner-local stock forecast. Provisional 3-day coarse horizon, no world stock read.
const TRADE_STOCK_RULE=(days=3,shortage_weight=1.,effort_weight=.1)
function trade_stock_model(map,required,today_need)
    recalled=Set(trade_request_recall(map))
    units=[k in recalled ? (RDLBody.food_edible(k) ? 1. : RDLBody.FOOD_PROCESS_OUTPUT[k]!=0 ? .65 : 0.) : 0. for k in RDLBody.FOOD_KIND_IDS]
    survival=[food_storage_survival(map,k,d) for k in RDLBody.FOOD_KIND_IDS,d in 0:TRADE_STOCK_RULE.days]
    today=min(max(0.,today_need),required)
    D("needs"=>vcat(today,fill(max(0.,required-today)/TRADE_STOCK_RULE.days,TRADE_STOCK_RULE.days)),"units"=>units,"survival"=>survival,
      "effort"=>[RDLBody.food_edible(k) ? 0. : RDLBody.FOOD_PROCESS_OUTPUT[k]!=0 ? 1. : 0. for k in RDLBody.FOOD_KIND_IDS])
end
function trade_stock_value(stock,model)
    stock===nothing && return (value=0.,shortfall=0.,effort=0.)
    remaining=Float64.(stock);loss=0.;effort=0.;shortfall=0.
    order=sort(collect(eachindex(stock));by=k->model["survival"][k,end])
    for d in eachindex(model["needs"])
        for k in eachindex(stock)
            d>1 && (remaining[k]*=min(1.,model["survival"][k,d]/max(eps(),model["survival"][k,d-1])))
        end
        need=model["needs"][d];missing=need
        for k in order
            unit=model["units"][k];unit>0 || continue
            used=min(remaining[k],missing/unit);remaining[k]-=used;missing-=used*unit
            effort+=used*model["effort"][k]
        end
        shortfall+=missing
        loss+=(missing/max(1.,need))^2
    end
    (value=-TRADE_STOCK_RULE.shortage_weight*loss-TRADE_STOCK_RULE.effort_weight*effort,shortfall=shortfall,effort=effort)
end
