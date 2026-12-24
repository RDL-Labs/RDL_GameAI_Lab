using Test
include("../../src/lw/LW.jl")
const B=LW.RDLBody

function field_deferral()
    actor="npc_a"
    foods=(inventory=Dict(actor=>UInt8[B.RAW_ACORN]),)
    stores=zeros(Int,length(B.FOOD_KIND_IDS))
    stores[B.RAW_SHELLFISH]=4
    facilities=[(id=1,x=0.,z=0.,work_radius=2.,processing_kinds=[B.RAW_SHELLFISH])]
    gut=B.Digestion()
    body=B.Body(10.,0.,80.,0.)
    # Select a reproducible defer from an ordinary food loop, without
    # manufacturing a wait state or depending on an exact Julia RNG stream.
    for seed in 1:128
        loop=LW.BasicLoop("food";probabilistic=true,seed)
        mb=LW.D("owned_food_outlook_enabled"=>true)
        choose(sec,home;requested=true,processing=true)=LW.food_desire_plan!(
            mb,loop,foods,actor,gut,body,home,stores,facilities,
            home ? (0.,0.) : (8.,0.),sec*1_000_000;requested,processing)
        choose(5250,false)
        state=mb["food_desire"]
        last(state["records"])["selected"]=="meal:defer" || continue
        return (;choose,mb,loop,foods,actor,gut,stores,state)
    end
    error("no field deferral")
end

@testset "Field deferral and newly accessible meals at home" begin
    (;choose,loop,state,gut)=field_deferral()
    @test state["next_us"]==5314_000_000
    expected_rng=copy(loop.rng)
    @test choose(5280,false)===nothing
    @test choose(5281,true;requested=false)===nothing
    gut.gut=B.GUT_CAPACITY
    @test choose(5282,true)===nothing
    gut.gut=0.
    @test rand(copy(loop.rng))==rand(copy(expected_rng))
    choose(5283,true)
    @test length(state["records"])==2
    row=last(state["records"])
    @test row["us"]==5283_000_000
    @test row["review_reason"]=="new_meal_on_return"
    @test any(c->get(c,"raw_kind",0)==B.RAW_SHELLFISH && c["prepare"],row["candidates"])
    @test all(>(0),row["probabilities"])
    rand(expected_rng)
    choose(5284,true)
    @test length(state["records"])==2
    @test rand(copy(loop.rng))==rand(expected_rng)
end

@testset "Unchanged options, unavailable recipes and non-choice waits" begin
    for scenario in (:same,:no_processing,:inspection,:old_save)
        (;choose,loop,mb,state,stores)=field_deferral()
        expected_rng=copy(loop.rng)
        if scenario==:same
            stores[B.RAW_SHELLFISH]=0
            stores[B.RAW_ACORN]=4
        elseif scenario==:inspection
            LW.food_desire_result!(mb,LW.D(),"food_rejected",B.RAW_ACORN,0.,5251_000_000)
        elseif scenario==:old_save
            delete!(state,"deferred_field_meals")
        end
        nrecords=length(state["records"])
        until_us=state["next_us"]
        for sec in 5283:5288
            @test choose(sec,true;processing=scenario!=:no_processing)===nothing
        end
        @test state["next_us"]==until_us
        @test length(state["records"])==nrecords
        @test rand(copy(loop.rng))==rand(copy(expected_rng))
        choose(until_us÷1_000_000,true)
        @test length(state["records"])==nrecords+1
        @test !haskey(last(state["records"]),"review_reason")
    end
end
