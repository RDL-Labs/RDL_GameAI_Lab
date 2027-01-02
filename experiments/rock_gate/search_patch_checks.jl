using Test, JSON3, Serialization
include("../julia_migration/lw_integrated/native.jl")

function patch_fixture()
    memory=mb_map_state("walker")
    memory["acquisition"]=D("choice"=>D("technique"=>"explore"))
    rows=[D("status"=>"performed","distance"=>.5) for angle in ANGLES]
    move=D("food_coverage"=>"complete","visible"=>Any[],"energy"=>D("rows"=>rows))
    mb_observe!(memory,patch_view(0),0)
    plan=patch_choice(memory,move,0)
    mb_patch_bind!(memory,move,plan,0,true)
    (;memory,move,plan,state=memory["food_search_resistance"]["patch_goal"])
end
patch_view(now)=D("source"=>"ob:$now:walker","coverage"=>"complete","features"=>Any[])

function patch_choice(memory,move,now)
    plan=D("method"=>"step_0","action"=>"walk","direction"=>2,"priority"=>1.5,
           "question"=>"target_observed","purpose_family"=>"food")
    only(mb_search_frontier_project!(memory,[plan],"food",nothing,move,now))
end

function advance_patch!(case,plan,sec;forward=.5,turn=0.,status="performed",methods=Dict("step_0"=>true))
    (;memory,move)=case
    now=sec*1_000_000
    receipt=D("action"=>"walk","status"=>status,"before_us"=>now-1_000_000,"after_us"=>now,
              "forward"=>forward,"right"=>0.,"yaw"=>turn)
    plan["purpose_family"]="food"
    mb_search_frontier_step!(memory,receipt,plan)
    mb_patch_receipt!(memory,plan,receipt,.01)
    mb_patch_receipt!(memory,plan,receipt,.01)
    obs=patch_view(now)
    mb_observe!(memory,obs,now)
    mb_search_resistance_observe!(memory,move,obs,nothing,now;rho="fine")
    mb_patch_continue!(memory,move,now,methods)
end

@testset "Hold an observed frontier choice without redrawing direction" begin
    case=patch_fixture()
    (;plan,memory,state)=case
    @test plan["frontier_goal"]=="0,1"
    food=BasicLoop("food";probabilistic=true)
    choose_method!(food,[plan],"first")
    resolve_method!(food,"first",true,false)
    food.H=5.
    next_step=advance_patch!(case,plan,1;turn=45.)
    @test next_step["frontier_continued"] && next_step["steering_angle"]≈-45.
    @test state["active"]["elapsed"]==1.
    @test state["active"]["energy"]==.01
    previous_rng=copy(food.rng)
    bind_method_step!(food,next_step,"continue")
    @test food.rng==previous_rng
    @test food.trial.question=="movement_progress"
    @test food.H==5.
    io=IOBuffer()
    serialize(io,case)
    restored=deserialize(seekstart(io))
    for run in (case,restored)
        step2=advance_patch!(run,next_step,2;turn=-45.)
        @test step2["frontier_goal"]=="0,1"
        @test advance_patch!(run,step2,3)===nothing
        @test run.state["achieved"]==1 && run.state["active"]===nothing
        @test run.state["last"]["elapsed"]==3.
        @test run.memory["food_search_resistance"]["observations"]==3
        @test run.memory["food_search_resistance"]["frontier"]["cells"]["0,1"]["seen"]>0
    end
    @test food.H==5.
end

@testset "Shortfall reopens choice; the same key keeps its elapsed time" begin
    case=patch_fixture()
    (;memory,move,state)=case
    trial=state["active"]
    start=trial["execution"]["started_us"]
    step=case.plan
    for sec in 1:5
        step=advance_patch!(case,step,sec;forward=0.)
        @test (step===nothing)==(sec==5)
    end
    @test state["reviews"]==1 && state["review"] && trial["H"]≈.25
    same=patch_choice(memory,move,5_000_000)
    @test same["frontier_travel_H"]≈.25
    mb_patch_bind!(memory,move,same,5_000_000,true)
    @test state["reselected"]==1 && state["active"]===trial && trial["elapsed"]==5.
    @test trial["execution"]["started_us"]==start
    @test advance_patch!(case,same,6;forward=0.)===nothing
    mb_patch_bind!(memory,move,D("action"=>"scan"),6_000_000,true)
    @test state["interrupted"]==1 && state["active"]===nothing
end

@testset "Interruption, visible food and non-novel cells" begin
    case=patch_fixture()
    @test advance_patch!(case,case.plan,1;methods=Dict())===nothing
    @test case.state["last"]["evidence"]=="method_expired"
    case=patch_fixture()
    mb_patch_pause!(case.memory)
    mb_patch_pause!(case.memory)
    @test case.state["interrupted"]==1 && case.state["last"]["evidence"]=="inactive"
    case=patch_fixture()
    @test advance_patch!(case,case.plan,1;forward=0.,status="blocked")===nothing
    @test case.state["interrupted"]==1
    case=patch_fixture()
    push!(case.move["visible"],D("ref"=>1))
    mb_patch_bind!(case.memory,case.move,D("action"=>"pickup"),0,false)
    @test case.state["handed_off"]==1 && case.state["active"]===nothing
    empty!(case.move["visible"])
    known=patch_choice(case.memory,case.move,0)
    known["mb_search_resistance"]["unknown"]=.5
    mb_patch_bind!(case.memory,case.move,known,0,true)
    @test case.state["active"]===nothing
end
