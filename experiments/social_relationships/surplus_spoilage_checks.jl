using Test, JSON3, Serialization
include("../../src/lw/LW.jl")
const SURPLUS_DAY_US=17_280_000_000
const SURPLUS_NOW_US=2SURPLUS_DAY_US-60_000_000
const SURPLUS_ACTOR=first(LW.IDS)

function surplus_experience_pair(kind)
    map=LW.mb_map_state(SURPLUS_ACTOR)
    LW.food_remember_taste!(map,kind,2,.5,0)
    LW.acquisition_result!(map,"fishing",1,100.,100.,true;now=0,energy=10.)
    fresh=zeros(Int,8);fresh[kind]=1
    changed=zeros(Int,8);changed[6]=1
    LW.food_condition_observe!(map,Int[],fresh,true,0,SURPLUS_DAY_US)
    before=deepcopy(map)
    LW.food_condition_observe!(map,Int[],changed,true,SURPLUS_DAY_US,SURPLUS_DAY_US)
    (before=before,after=map)
end
function surplus_refresh!(map,body,stock;future=true,required=3.)
    # Controlled comparison: same full body, available stock, time and coarse
    # future need in both arms. Only observed storage experience differs.
    map["food_clock"]=(now=SURPLUS_NOW_US,day_us=SURPLUS_DAY_US)
    security=LW.food_security_state();security["required"]=required
    security["expiry"]=LW.food_expiry_forecast(map,body,nothing)
    security["stock_outlook"]=future ? LW.trade_stock_model(map,required,0.) : nothing
    map["food_security"]=security
end
function surplus_diagnostic(map,body,stock,kind;future=true)
    valuation=LW.trade_valuation_context(body,nothing,map["food_security"],LW.D(),nothing)
    after_stock=copy(stock);after_stock[kind]-=1
    material=LW.food_trade_weight(body,nothing,kind;map)*(log1p(after_stock[kind])-log1p(stock[kind]))
    gradient=LW.trade_compound_gradient(stock,after_stock,material,valuation)
    rows=LW.configured_surplus_candidates(map,body,nothing,stock)
    eligible=any(row->row["kind"]==kind,rows)
    # Same seeds enter the real buy/sell/hold call selector, with the ordinary
    # opportunity cost enabled. No forced sale or assumed buyer/payment.
    modes=Dict("sell"=>0,"buy"=>0,"hold"=>0)
    for seed in 1:64
        state=LW.incidental_item_state(SURPLUS_ACTOR,seed)
        LW.configured_trade_opportunity_enable!(state)
        event=LW.configured_camp_trade_call!(state,deepcopy(map),body,nothing,copy(stock),SURPLUS_NOW_US,SURPLUS_DAY_US;surplus_calls=true)
        modes[event===nothing ? "hold" : get(event,"direction","buy")]+=1
    end
    opportunity=LW.incidental_item_state(SURPLUS_ACTOR,1)
    LW.configured_trade_opportunity_enable!(opportunity)
    score=LW.configured_trade_opportunity_score(opportunity,"sell:$kind",gradient["total"])
    LW.D("kind"=>kind,"future_stock"=>future,"stock"=>copy(stock),"survival"=>LW.food_storage_survival(map,kind,1),
        "gradient"=>gradient,"candidate"=>eligible,"candidate_count"=>length(rows),
        "legacy_gate_would_pass"=>LW.RDLBody.food_edible(kind) && gradient["waste_relief"]>0 && gradient["total"]>0,
        "opportunity_priority"=>score.priority,"call_modes_64_seeds"=>modes)
end
const surplus_report=LW.D("conditions"=>LW.D("body"=>"full legacy-body fixture", "food_stock"=>"same fresh replacement stock in both arms",
    "learned_episode"=>"one observed fish spoilage; before and after at identical decision time",
    "forecast_need"=>3.,"today_need_in_stock_model"=>0.,"seeds"=>"1:64 paired; opportunity cost ON",
    "limits"=>"Function-level comparison, not a long-run. No counterparty/payment invented; raw-fish eligibility unchanged."),"cases"=>Any[])
@testset "spoilage experience enters the compound sale evaluation" begin
    for kind in (5,7), future in (false,true)
        pair=surplus_experience_pair(kind);body=LW.Body(10.,0.,100.,0.)
        stock=zeros(Int,8);stock[kind]=6
        for map in (pair.before,pair.after);surplus_refresh!(map,body,stock;future);end
        stock_before=copy(stock)
        before=surplus_diagnostic(pair.before,body,stock,kind;future)
        after=surplus_diagnostic(pair.after,body,stock,kind;future)
        @test after["survival"]<before["survival"]
        @test after["gradient"]["material"]==before["gradient"]["material"]
        @test stock==stock_before
        if kind==5
            @test !before["candidate"] && !after["candidate"] # existing raw-food restriction
        elseif future
            @test before["gradient"]["waste_relief"]==after["gradient"]["waste_relief"]==0.
            @test before["gradient"]["total"]<0 && after["gradient"]["total"]<0
            @test !before["candidate"] && !after["candidate"] # a nonpositive total is still rejected
            @test before["call_modes_64_seeds"]["sell"]==after["call_modes_64_seeds"]["sell"]==0
        else
            @test before["candidate"] && after["candidate"]
            @test after["gradient"]["total"]>before["gradient"]["total"]
            @test after["opportunity_priority"]>before["opportunity_priority"]
        end
        push!(surplus_report["cases"],LW.D("before"=>before,"after"=>after))
    end
end
@testset "positive compound value does not require separate waste relief" begin
    # A known unpleasant raw acorn with ample alternative food: removal has
    # positive subjective material value even without a separate spoilage bonus.
    map=LW.mb_map_state(SURPLUS_ACTOR);body=LW.Body(10.,0.,100.,0.)
    LW.food_remember_taste!(map,3,2,-1.,0);LW.food_remember_taste!(map,1,2,.5,0)
    stock=zeros(Int,8);stock[3]=1;stock[1]=10
    surplus_refresh!(map,body,stock)
    row=surplus_diagnostic(map,body,stock,3)
    @test row["gradient"]["waste_relief"]==0.
    @test row["gradient"]["total"]>0
    @test !row["legacy_gate_would_pass"] && row["candidate"]
    @test row["call_modes_64_seeds"]["sell"]>0
    @test stock[3]==1 && stock[1]==10 # calling is not physical transfer
    io=IOBuffer();serialize(io,map);seekstart(io)
    @test LW.configured_surplus_candidates(deserialize(io),body,nothing,stock)==LW.configured_surplus_candidates(map,body,nothing,stock)
    @test isempty(LW.configured_surplus_candidates(LW.D(),body,nothing,stock))
    empty_stock=zeros(Int,8)
    @test isempty(LW.configured_surplus_candidates(map,body,nothing,empty_stock))
    surplus_report["positive_other_component"]=row
end
if !isempty(ARGS)
    mkpath(dirname(abspath(ARGS[1])))
    write(ARGS[1],JSON3.write(surplus_report))
end
println(JSON3.write(surplus_report))
