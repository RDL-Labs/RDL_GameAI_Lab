include("camp_trade_processing_checks.jl")
@testset "normal adapter future consent and settlement" begin
    successes=0
    for seed in 1:16
        f=processing_fixture(seed);a,b,c=f.ids
        LW.configured_camp_trade_tick!(f.states,f.maps,f.w,f.foods,nothing,nothing,1_000_000,x->true,x->false,x->false;kitchen_for=f.kitchen,processing_requests=true,items=f.items,future_products=true)
        m=f.states[a]["camp_trade"]["meeting"]
        m===nothing && continue
        @test haskey(m,"future")
        @test haskey(f.states[b]["camp_trade"]["meeting"],"future")
        @test f.foods.personal[a][7]==0
        io=IOBuffer();serialize(io,f.states);seekstart(io)
        @test deserialize(io)[a]["camp_trade"]["meeting"]==m
        view=LW.item_visible(f.items,f.w,(0.,0.),a,0.,2_000_000;foods=f.foods)
        wait=LW.configured_camp_trade_plan!(f.states[a],view,f.w.bodies[a],nothing,f.foods.personal[a],2_000_000)
        @test wait["action"]=="scan"
        now,ticks=prepare_supplier!(f,b,3_000_000)
        m["future"]["question_us"]=now-1
        LW.configured_future_questions!(f.states,f.w,f.foods,now,x->true,x->x==b)
        @test haskey(m["future"],"question_us")
        LW.configured_future_questions!(f.states,f.w,f.foods,now,x->true,x->false)
        @test !haskey(m["future"],"question_us")
        @test last(f.states[a]["camp_trade"]["records"])["category"]=="soon"
        LW.configured_camp_processing_ready!(f.states,f.foods,now)
        view=LW.item_visible(f.items,f.w,(0.,0.),a,0.,now;foods=f.foods)
        plan=LW.configured_camp_trade_plan!(f.states[a],view,f.w.bodies[a],nothing,f.foods.personal[a],now)
        @test plan["action"]=="item_offer"
        offered=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),a,"future-offer","item_offer",now;target=b,give_food=plan["give_food"],want_food=plan["want_food"])
        @test offered["status"]=="offered"
        LW.configured_camp_trade_result!(f.states,a,offered,now;items=f.items)
        viewb=LW.item_visible(f.items,f.w,(0.,0.),b,0.,now+1;foods=f.foods)
        reply=LW.configured_camp_trade_plan!(f.states[b],viewb,f.w.bodies[b],nothing,f.foods.personal[b],now+1)
        @test reply["action"]=="item_accept"
        receipt=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),b,"future-receive","item_accept",now+1;offer_id=reply["offer_id"])
        @test receipt["status"]=="exchanged"
        LW.configured_camp_trade_result!(f.states,b,receipt,now+1;items=f.items)
        @test f.states[a]["camp_trade"]["meeting"]===nothing
        @test f.states[b]["camp_trade"]["meeting"]===nothing
        LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
        successes+=1
    end
    @test successes>0
    println("future settlements: ",successes)
end
