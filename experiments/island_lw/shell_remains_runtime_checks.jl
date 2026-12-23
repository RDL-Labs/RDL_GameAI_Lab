using Test, Serialization
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

@testset "LW meal leaves one physical shell, including after resume" begin
    # No initial item list. Two hungry actors have different ready meals.
    # An uneaten raw portion must not create a shell, even when it spoils.
    B=LW.RDLBody
    scene=merge(LW.native_scene(97),(typed_food=true,food_batch_expiry=true,
        food=Any[],initial_inventory=[1,1,1],reserve=[50.,50.,100.],
        initial_inventory_kinds=[[B.COOKED_SHELLFISH],[B.FRUIT_FOOD],[B.RAW_SHELLFISH]]))
    clock=merge(LW.native_clock(),(day_us=8_000_000,
        phase_boundaries_us=[0,4_000_000,6_000_000,8_000_000],
        quiet_night_us=7_000_000,sleep_rest_us=1_000_000))
    mktempdir() do dir
        full=joinpath(dir,"full");resumed=joinpath(dir,"resumed")
        LW.lw_day(scene,clock;days=2,checkpoint_dir=full)
        first_day=joinpath(full,"day-001.jls")
        day1=deserialize(first_day).state
        meals=day1[:foods].meals
        @test day1[:foods].consumed[B.FRUIT_FOOD]==1
        @test day1[:foods].consumed[B.COOKED_SHELLFISH]==1
        @test day1[:foods].consumed[B.RAW_SHELLFISH]==0
        meal=only(m for m in meals if m.kind==B.COOKED_SHELLFISH)
        @test meal.actor==first(LW.IDS) && meal.us==0
        shell=only(values(day1[:items]["items"]))
        @test shell["kind"]==LW.SHELL_ITEM && shell["origin"]["source"]=="shellfish_meal"
        @test shell["location"]==LW.ITEM_GROUND && shell["owner"]===nothing
        @test shell["position"]==Tuple(first(scene.positions))
        @test LW.item_audit!(day1[:items],day1[:w])===nothing

        LW.lw_day(scene,clock;days=2,resume_from=first_day,checkpoint_dir=resumed)
        day2=deserialize(joinpath(full,"day-002.jls")).state
        continuation=deserialize(joinpath(resumed,"day-002.jls")).state
        @test day2[:foods].game.expired_by_kind[B.RAW_SHELLFISH]==1
        # A transfer can change which person ultimately stores the raw portion.
        owner=only(a for a in LW.IDS if day2[:foods].personal[a][B.SPOILED_FOOD]==1)
        @test sum(day2[:foods].personal[owner])==1
        @test !LW.food_can_retrieve(day2[:foods],owner,false,0)
        @test LW.food_can_retrieve(day2[:foods],owner,false,B.SPOILED_FOOD)
        @test continuation[:items]["items"]==day2[:items]["items"]==day1[:items]["items"]
        @test continuation[:foods].consumed==day2[:foods].consumed==day1[:foods].consumed
        @test LW.item_audit!(continuation[:items],continuation[:w])===nothing
    end
end
