using Test, Serialization
include("../../src/lw/LW.jl")

function acquisition_fixture(;seed=1)
    map=LW.mb_map_state(first(LW.IDS));state=get!(LW.acquisition_state,map,"acquisition")
    loop=LW.BasicLoop("duration-band";probabilistic=true,seed)
    band=LW.time_forecast(12.)
    state["choice"]=LW.D("method"=>"pickup:2","technique"=>"pickup","ref"=>2,
        "selected_us"=>0,"site_state"=>nothing,"seconds"=>12.,"acquire_seconds"=>12.,
        "uncertainty"=>0.,"time_forecast"=>band,"observed_keys"=>String[],
        "execution"=>LW.execution_commitment("pickup:2",0,12.;forecast=band))
    state["next_us"]=12_000_000
    (;map,state,loop)
end

@testset "retained trial uses an elapsed-time band, not a timestamp deadline" begin
    commitment=LW.execution_commitment("pickup:2",0,12.)
    frozen=deepcopy(commitment["time_forecast"])
    for elapsed in (12.,18.,20.)
        @test LW.execution_review_reason(commitment,Int(elapsed*1e6);elapsed_seconds=elapsed)===nothing
    end
    @test LW.execution_review_reason(commitment,21_000_000;elapsed_seconds=21.)=="forecast_residual_changed"
    LW.execution_reconsidered!(commitment,21_000_000;elapsed_seconds=21.)
    @test commitment["started_us"]==0 && commitment["time_forecast"]==frozen
    @test LW.execution_review_reason(commitment,22_000_000;elapsed_seconds=22.)===nothing
    @test LW.execution_review_reason(commitment,24_000_000;elapsed_seconds=24.)=="forecast_residual_changed"
    @test LW.execution_review_reason(commitment,1_000_000_000;elapsed_seconds=18.)===nothing
    @test LW.execution_review_reason(commitment,1;contradiction=true)=="contradicted"
    @test LW.execution_review_reason(commitment,1;interrupted=true)=="interrupted"
    @test LW.execution_review_reason(commitment,1;completed=true)=="completed"
end

@testset "acquisition ignores the nominal deadline and retains a reconsidered target" begin
    fixture=acquisition_fixture();(;map,state,loop)=fixture
    LW.acquisition_result!(map,"pickup",2,12.,18.,false;now=18_000_000)
    @test state["active"]["H"]==0.
    @test state["sites"]["pickup:2"]["H"]==0.
    before_rng=copy(loop.rng);before_choice=deepcopy(state["choice"])
    visible=Any[LW.D("ref"=>2,"distance"=>2.,"appearance"=>"red_round_fruit")]
    @test length(LW.acquisition_targets!(map,visible,loop,18_000_000))==1
    @test state["choice"]==before_choice
    @test rand(copy(loop.rng))==rand(before_rng)
    @test isempty(state["records"])

    # A re-evaluation may retain the target. It must retain the original start,
    # trial id and frozen belief, rather than buy another fresh tolerance band.
    retained=false
    for seed in 1:32
        (;map,state,loop)=acquisition_fixture(;seed)
        LW.acquisition_result!(map,"pickup",2,12.,21.,false;now=21_000_000)
        trial_before=deepcopy(state["active"])
        LW.acquisition_targets!(map,visible,loop,21_000_000)
        @test length(state["records"])==1
        @test last(state["records"])["review_reason"] in ("pressure_increased","forecast_residual_changed")
        if state["choice"]["method"]=="pickup:2"
            retained=true
            @test state["active"]["id"]==trial_before["id"]
            @test state["active"]["elapsed"]==21.
            @test state["active"]["time_forecast"]==trial_before["time_forecast"]
            @test state["choice"]["execution"]["started_us"]==0
            @test LW.execution_review_reason(state["choice"]["execution"],22_000_000;
                elapsed_seconds=22.,pressure=state["sites"]["pickup:2"]["H"])===nothing
            break
        end
    end
    @test retained
end

@testset "acquisition learns the next estimate once, not the active estimate" begin
    (;map,state,loop)=acquisition_fixture()
    LW.acquisition_result!(map,"pickup",2,12.,6.,false;now=6_000_000)
    frozen=deepcopy(state["active"]["time_forecast"])
    @test LW.acquisition_finish!(map,"achieved","observed_pickup")
    @test !LW.acquisition_finish!(map,"achieved","duplicate")
    completed_trial=last(state["trials"])
    @test completed_trial["time_forecast"]==frozen
    learned=state["time_models"][completed_trial["time_model_key"]]
    @test learned["completed"]==1 && learned["censored"]==0
    @test LW.acquisition_time_forecast(map,"pickup",2,12.)["center_seconds"]<12.
    @test LW.acquisition_time_forecast(map,"pickup",3,12.)["center_seconds"]==12.
    @test LW.acquisition_time_forecast(map,"fishing",2,12.)["center_seconds"]==12.
    @test LW.acquisition_time_forecast(map,"pickup",2,128.)["center_seconds"]==128.
    # Nearby coarse distances share a ratio; exact seconds need not be identical.
    @test LW.acquisition_time_forecast(map,"pickup",2,11.)["center_seconds"]<11.
end

@testset "old saved ledgers acquire a band without erasing old H" begin
    old_commitment=LW.D("key"=>"pickup:2","started_us"=>0,"review_us"=>12_000_000,
        "context"=>nothing,"pressure"=>0.)
    @test LW.execution_review_reason(old_commitment,12_000_000)===nothing
    @test old_commitment["time_forecast"]["upper_seconds"]==18.
    for existing_balance in (false,true)
        (;map,state,loop)=acquisition_fixture()
        trial=LW.acquisition_begin!(map,"pickup",2,12.)
        delete!(trial,"time_forecast")
        trial["elapsed"]=10.;trial["published_elapsed"]=10.
        for (table,key) in ((state["sites"],"pickup:2"),(state["methods"],"pickup"))
            summary=LW.acquisition_episode(120.) # old unresolved scope differs from this 12-second trial
            summary["elapsed"]=10.;summary["H"]=2.;summary["trial_id"]=trial["id"]
            if existing_balance
                summary["forecast_balance"]=LW.D("expected"=>5.,"observed"=>3.,"H"=>2.)
            end
            table[key]=summary
        end
        LW.acquisition_publish!(state,trial)
        @test state["sites"]["pickup:2"]["H"]==2.
        @test state["methods"]["pickup"]["H"]==2.
        @test state["sites"]["pickup:2"]["forecast"]==120.
        @test state["methods"]["pickup"]["forecast"]==120.
        LW.acquisition_publish!(state,trial)
        @test state["sites"]["pickup:2"]["H"]==2.
        io=IOBuffer();serialize(io,map);seekstart(io);restored=deserialize(io)
        @test restored["acquisition"]==state
    end
end

@testset "empty-source contradiction still ends the old acquisition" begin
    (;map,state,loop)=acquisition_fixture()
    LW.acquisition_result!(map,"pickup",2,12.,1.,false;now=1_000_000)
    LW.mb_food_site_observe!(map,2,0,2_000_000,"visible_empty")
    LW.acquisition_targets!(map,Any[],loop,2_000_000)
    @test last(state["records"])["review_reason"]=="contradicted"
    @test state["choice"]["technique"]=="explore"
    @test last(state["trials"])["status"]=="interrupted"
    @test last(state["trials"])["time_learned"]
    old_model=state["time_models"][last(state["trials"])["time_model_key"]]
    @test old_model["completed"]==0 && old_model["censored"]==1
end
