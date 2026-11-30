using Test, Random, Serialization
include("../../src/lw/LW.jl")

function arrival_penalty_fixture(pressure;forward=5.,right=0.,blocked=false,loop=nothing)
    arrival=LW.goal_arrival_state()
    LW.goal_arrival_update!(arrival,LW.D("forward"=>forward,"right"=>right),"home",.9,0)
    arrival["H"]=pressure
    candidates=Any[
        LW.D("method"=>"side","action"=>"walk","steering_angle"=>45.,"direction"=>0,
            "priority"=>3.,"forecast_H"=>.5,"question"=>"target_observed"),
        LW.D("method"=>"survey","action"=>"scan","scan_angle"=>60.,"priority"=>1.,
            "question"=>"target_observed"),
        LW.D("method"=>"hold","action"=>"rest","priority"=>0.,"question"=>"rested")]
    move=LW.D("energy"=>LW.D("rows"=>Any[LW.D("ref"=>string(i),"cost"=>blocked ? nothing : 1.)
        for i in 0:length(LW.ANGLES)-1]))
    LW.goal_arrival_project!(arrival,candidates,move,"home",1;loop)
    (;arrival,candidates,move)
end

@testset "arrival residual belongs to its own proposal" begin
    for geometry in ((forward=5.,right=0.,blocked=false),
                     (forward=-5.,right=5.,blocked=false),
                     (forward=5.,right=0.,blocked=true))
        clear=arrival_penalty_fixture(0.;geometry...)
        unresolved=arrival_penalty_fixture(4.;geometry...)
        @test clear.arrival["mode"]==unresolved.arrival["mode"]=="approach"
        @test clear.candidates[1:3]==unresolved.candidates[1:3]
        @test get.(clear.candidates,"goal_alignment",nothing)==get.(unresolved.candidates,"goal_alignment",nothing)
        @test clear.candidates[end]["forecast_H"]==0.
        @test unresolved.candidates[end]["forecast_H"]==4.
        @test unresolved.candidates[1]["forecast_H"]==.5
        @test !haskey(unresolved.candidates[2],"forecast_H")
        @test !haskey(unresolved.candidates[3],"forecast_H")
        @test LW.goal_arrival_rho(unresolved.arrival,"coarse")=="fine"
        for h_mode in (:forecast_difference,:legacy)
            loop=LW.BasicLoop("home";probabilistic=true,seed=37,h_mode)
            loop.H=32.
            rng_before=copy(loop.rng)
            clear=arrival_penalty_fixture(0.;loop,geometry...)
            unresolved=arrival_penalty_fixture(4.;loop,geometry...)
            clear_probability=LW.method_distribution(loop,clear.candidates)
            unresolved_probability=LW.method_distribution(loop,unresolved.candidates)
            @test LW.method_score_parts(loop,unresolved.candidates[end]).penalty==2.
            @test LW.method_score_parts(loop,clear.candidates[end]).penalty==0.
            @test unresolved_probability[end]<clear_probability[end]
            @test unresolved_probability[1]/unresolved_probability[2]≈clear_probability[1]/clear_probability[2]
            @test unresolved_probability[2]/unresolved_probability[3]≈clear_probability[2]/clear_probability[3]
            @test LW.method_score_parts(loop,clear.candidates[1]).score==LW.method_score_parts(loop,unresolved.candidates[1]).score
            @test rand(copy(loop.rng))==rand(rng_before)
            io=IOBuffer();serialize(io,(loop,unresolved));seekstart(io)
            restored_loop,restored=deserialize(io)
            @test LW.method_distribution(restored_loop,restored.candidates)==unresolved_probability
        end
    end
end

@testset "arrival projection retains existing movement evidence" begin
    for h_mode in (:forecast_difference,:legacy)
        for (hypothesis_H,movement_H,expected_H) in ((0.,20.,20.),(4.,1.,4.),(4.,20.,20.),(4.,4.,4.),(0.,0.,0.))
            loop=LW.BasicLoop("home";probabilistic=true,seed=37,h_mode)
            loop.methods["goal_arrival:home"]=LW.MethodNode(movement_H,2.,0)
            loop.H=32.
            before=LW.loop_snapshot(loop)
            fixture=arrival_penalty_fixture(hypothesis_H;loop)
            proposal=fixture.candidates[end]
            @test proposal["forecast_H"]==expected_H
            @test LW.method_score_parts(loop,proposal).penalty==expected_H/2
            @test LW.loop_snapshot(loop)==before
        end
    end
    loop=LW.BasicLoop("home";probabilistic=true,seed=37)
    loop.methods["goal_arrival:home"]=LW.MethodNode(0.,2.,0)
    # Real forecast ledger used by the navigation result path.
    @test LW.loop_forecast_difference!(loop,"goal_arrival:home",4.,1.)
    @test loop.methods["goal_arrival:home"].H==3.
    fixture=arrival_penalty_fixture(0.;loop)
    @test fixture.candidates[end]["forecast_H"]==3.
    @test LW.method_score_parts(loop,fixture.candidates[end]).penalty==1.5
    LW.loop_forecast_difference!(loop,"goal_arrival:home",0.,2.)
    recovered=arrival_penalty_fixture(0.;loop)
    @test recovered.candidates[end]["forecast_H"]==1.
    @test LW.method_distribution(loop,recovered.candidates)[end]>LW.method_distribution(loop,fixture.candidates)[end]
end

@testset "arrival completion, contradiction and overdue keep their lifecycle" begin
    fixture=arrival_penalty_fixture(4.)
    LW.goal_arrival_update!(fixture.arrival,nothing,nothing,0.,2;completed=true)
    @test fixture.arrival["mode"]=="search"
    @test fixture.arrival["target"]===nothing
    @test fixture.arrival["completed"]==1
    @test LW.goal_arrival_rho(fixture.arrival,"coarse")=="coarse"
    contradicted=arrival_penalty_fixture(4.)
    LW.goal_arrival_update!(contradicted.arrival,LW.D("forward"=>50.,"right"=>0.),"home",.9,2)
    @test contradicted.arrival["mode"]=="search"
    @test contradicted.arrival["rejections"]==1
    @test last(contradicted.arrival["records"])["kind"]=="contradicted"
    overdue=arrival_penalty_fixture(0.)
    overdue.arrival["ticks"]=ceil(Int,overdue.arrival["budget"])+241
    candidates=Any[]
    LW.goal_arrival_project!(overdue.arrival,candidates,overdue.move,"home",2)
    @test isempty(candidates)
    @test overdue.arrival["mode"]=="search"
    @test overdue.arrival["rejections"]==1
    @test last(overdue.arrival["records"])["kind"]=="arrival_overdue"
end

@testset "short LW day with arrival projection enabled" begin
    # Test-only shortened clock; verifies the production call signature and state
    # wiring, not successful navigation or an autonomous arrival transition.
    clock=merge(LW.native_clock(),(day_us=10_000_000,
        phase_boundaries_us=fill(10_000_000,4),quiet_night_us=10_000_000))
    scene=merge(LW.native_scene(19),(goal_arrival=true,))
    result=LW.lw_day(scene,clock;basic_loop=true,landmark_routes=true,mb_simulation=true)
    @test result["ended_us"]==10_000_000
    @test length(result["final_agents"])==length(LW.IDS)
    @test all(haskey(result["mb_map"][actor],"goal_arrival") for actor in LW.IDS)
end
