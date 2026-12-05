using Test, Serialization
include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:learning_parent_begin!) || Base.include(LW,joinpath(@__DIR__,"../../src/lw/decision/learning_parent.jl"))

@testset "retained learning parent belongs to its own task" begin
    map=LW.D("parent_mb"=>LW.D("H"=>7.),"meal_goal"=>LW.D("H"=>2.))
    unrelated=deepcopy(map)
    @test LW.learning_parent_active(map)===nothing
    @test !LW.learning_parent_step!(map,"term",0)
    @test !LW.learning_parent_review!(map,0).needs_review
    @test_throws ErrorException LW.learning_parent_begin!(map,"term",0;forecast_seconds=0.,strength=4.)
    @test_throws ErrorException LW.learning_parent_begin!(map,"term",0;forecast_seconds=10.,strength=true)
    @test !haskey(map,"social_learning_parent")
    active=LW.learning_parent_begin!(map,"term",0;forecast_seconds=10.,strength=4.)
    @test active===LW.learning_parent_begin!(map,"term",1;forecast_seconds=10.,strength=4.)
    @test active["goal"]=="learn"
    @test_throws ErrorException LW.learning_parent_begin!(map,"other",1;forecast_seconds=10.,strength=4.)
    @test_throws ErrorException LW.learning_parent_begin!(map,"term",1;forecast_seconds=20.,strength=4.)
    @test LW.learning_parent_step!(map,"term",1;elapsed=5.,energy=.2,stage="approach")
    @test !LW.learning_parent_step!(map,"term",1;elapsed=5.,energy=.2)
    @test active["trial"]["elapsed"]==5.
    @test active["trial"]["energy"]==.2
    @test !LW.learning_parent_review!(map,1).needs_review
    @test_throws ErrorException LW.learning_parent_step!(map,"other",2)
    @test_throws ErrorException LW.learning_parent_step!(map,"term",0)
    @test_throws ErrorException LW.learning_parent_step!(map,"term",2;elapsed=NaN)
    @test LW.learning_parent_pause!(map,2,"meal")
    @test !LW.learning_parent_pause!(map,100_000_000,"meal")
    @test active["trial"]["elapsed"]==5. && active["trial"]["H"]==0.
    @test !LW.learning_parent_review!(map,100_000_000).needs_review
    @test LW.learning_parent_review!(map,100_000_000;interrupt=true).reason=="interrupted"
    @test LW.learning_parent_step!(map,"term",100_000_001;elapsed=5.,stage="listen")
    @test active["mode"]=="active" && active["pause_reason"]===nothing
    @test !LW.learning_parent_review!(map,100_000_001).needs_review
    @test LW.learning_parent_step!(map,"term",100_000_002;elapsed=5.,stage="child_success")
    @test LW.learning_parent_review!(map,100_000_002).H==0.
    @test LW.learning_parent_step!(map,"term",100_000_002+1;elapsed=5.,stage="child_success")
    review=LW.learning_parent_review!(map,100_000_003)
    @test review.H==.5 && review.score==3.5 && review.needs_review
    @test !active["confirmed"]
    @test !LW.learning_parent_confirm!(map,"term",100_000_003,LW.D("source"=>"seen","understood"=>true))
    @test !LW.learning_parent_confirm!(map,"term",100_000_003,LW.D("source"=>"use","self_use"=>true,"understood"=>false))
    @test_throws ErrorException LW.learning_parent_confirm!(map,"other",100_000_003,LW.D())
    @test LW.learning_parent_close!(map,100_000_003,"lesson_ended")
    closed=last(map["social_learning_parent"]["records"])["details"]
    @test closed["status"]=="interrupted" && closed["trial"]["H"]==.5
    @test LW.learning_parent_active(map)===nothing
    @test !LW.learning_parent_step!(map,"term",100_000_004)
    @test !LW.learning_parent_close!(map,100_000_004,"again")
    @test map["parent_mb"]==unrelated["parent_mb"] && map["meal_goal"]==unrelated["meal_goal"]
end

@testset "confirmed parent releases only its own gap and supporting work does not reopen it" begin
    map=LW.D("parent_mb"=>LW.D("H"=>7.),"meal_goal"=>LW.D("H"=>2.))
    unrelated=deepcopy(map)
    active=LW.learning_parent_begin!(map,"exchange",0;forecast_seconds=2.,strength=4.)
    LW.learning_parent_step!(map,"exchange",1;elapsed=10.,energy=.2,stage="self_use")
    @test active["trial"]["H"]==2.
    evidence=LW.D("source"=>"confirmed-new-use","self_use"=>true,"understood"=>true)
    @test LW.learning_parent_confirm!(map,"exchange",2,evidence)
    @test active["trial"]["H"]==0.
    confirmation=last(map["social_learning_parent"]["records"])
    @test confirmation["event"]=="confirmed" && confirmation["details"]["released_H"]==2.
    @test LW.learning_parent_step!(map,"exchange",3;elapsed=10.,energy=.3,stage="teach_next")
    @test active["trial"]["elapsed"]==20. && active["trial"]["energy"]==.5
    @test LW.learning_parent_review!(map,3).H==0.
    @test !LW.learning_parent_confirm!(map,"exchange",3,evidence)
    @test count(row->row["event"]=="confirmed",map["social_learning_parent"]["records"])==1
    @test !haskey(active,"reward") && !haskey(active["trial"],"reward") &&
        !haskey(confirmation["details"],"reward")
    @test map["parent_mb"]==unrelated["parent_mb"] && map["meal_goal"]==unrelated["meal_goal"]
    @test LW.learning_parent_close!(map,4,"class_finished")
    closed=last(map["social_learning_parent"]["records"])["details"]
    @test closed["trial"]["H"]==0. && closed["trial"]["status"]=="achieved"
end

@testset "confirmed new self-use and restore are distinct from observation" begin
    map=LW.D();LW.learning_parent_begin!(map,"accept",0;forecast_seconds=10.,strength=4.)
    LW.learning_parent_step!(map,"accept",1;elapsed=2.)
    LW.learning_parent_pause!(map,2,"safety")
    stream=IOBuffer();serialize(stream,map);seekstart(stream);restored=deserialize(stream)
    @test restored==map
    evidence=LW.D("source"=>"new-use-receipt","self_use"=>true,"understood"=>true)
    for target in (map,restored)
        @test LW.learning_parent_step!(target,"accept",100;elapsed=1.,stage="self_use")
        @test LW.learning_parent_confirm!(target,"accept",101,evidence)
        @test !LW.learning_parent_confirm!(target,"accept",101,evidence)
        @test LW.learning_parent_review!(target,101).reason=="completed"
        @test LW.learning_parent_close!(target,102,"used_and_understood")
        closed=last(target["social_learning_parent"]["records"])["details"]
        @test closed["status"]==closed["trial"]["status"]=="achieved"
        @test closed["confirmation"]==evidence
        @test closed["trial"]["elapsed"]==3.
    end
    @test map==restored
    evidence["source"]="mutated later"
    @test last(map["social_learning_parent"]["records"])["details"]["confirmation"]["source"]=="new-use-receipt"
    @test !haskey(map,"reward")
end
