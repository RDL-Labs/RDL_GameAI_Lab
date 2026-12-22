# The original updater is evaluated in its own module, with the same sensor
# types. Do not accidentally compare two copies of the optimized updater.
using Random, Test
isdefined(Main,:LW) || include("four_actors.jl")
module OriginalStructureUpdate
    using Main.LW: D, ground_neighbors
    using SHA
    isempty(ARGS) && error("supply the trusted checkout of eaeeeeef")
    let path=abspath(ARGS[1],"src/lw/perception/local_structures.jl")
        code=replace(read(path,String),"\r\n"=>"\n")
        bytes2hex(sha256(code))=="76e5bc24bdd568d80fe5207914839962f761b8f1948dc8fad16571d27beafb34" ||
            error("unexpected local_structures.jl, use eaeeeeef")
        Base.include_string(@__MODULE__,code,path)
    end
end

function test_structure_matches()
    origin=(0.,0.)
    @testset "Count observations, not pairs" begin
        @test !LW.structure_points_match([origin],[origin,origin])
        @test !LW.structure_points_match([origin,(2.,0.)],[origin,origin])
        @test LW.structure_points_match([origin,(.1,0.)],[origin])
        for d in (prevfloat(.6),.6,nextfloat(.6))
            @test LW.structure_points_match([origin,(d,0.)],[origin])==(d<=.6)
        end
        rng=Xoshiro(501)
        for _ in 1:200
            observed=[(rand(rng),rand(rng)) for _ in 1:rand(rng,0:8)]
            remembered=[(rand(rng),rand(rng)) for _ in 1:rand(rng,0:8)]
            expected=count(p->any(q->hypot(p[1]-q[1],p[2]-q[2])<=.6,remembered),observed)>=2
            @test LW.structure_points_match(observed,remembered)==expected
            @test LW.structure_points_match(Any[observed...],Any[remembered...])==expected
        end
    end

    old=LW.structure_memory("a")
    new=LW.structure_memory("a")
    function step(t,groups;rho="coarse",boxes=false,yaw=0.,right=0.,forward=0.,linked=true)
        source=LW.D("actor"=>"a","observation"=>"ob:$t","capture_us"=>t)
        ob=LW.D("source"=>source,"groups"=>groups,"rho"=>rho,
            "boundary_representation"=>boxes ? "observed_group_boxes" : "sample_points")
        receipt=linked ? LW.D("source"=>new["source"],"actor"=>"a","before_us"=>new["capture_us"],
            "after_us"=>t,"yaw"=>yaw,"right"=>right,"forward"=>forward) : nothing
        untouched=deepcopy(ob)
        @test OriginalStructureUpdate.update_structures!(old,ob,receipt)===old
        @test LW.update_structures!(new,ob,receipt)===new
        @test isequal(old,new) && isequal(untouched,ob)
        @test old["observation"]===new["observation"]
        @test all(zip(old["models"],new["models"])) do (a,b)
            a["current"]===b["current"] && typeof(a["points"])===typeof(b["points"]) &&
                (b["current"]===nothing || b["points"]!==b["current"]["points"])
        end
    end
    group(x;kind="water")=LW.D("kind"=>kind,"points"=>[(x,0.),(x+.1,0.)])
    @testset "Receipt transforms, shared references, age and ambiguity" begin
        step(0,[group(0.)];linked=false)
        first_model=only(new["models"])
        step(1,[group(0.)])
        @test only(new["models"])===first_model
        step(1,[group(1.)]) # duplicate observation: ignore the replacement
        step(1,[group(0.)];boxes=true)
        @test new["observation"]["boundary_representation"]=="observed_group_boxes"
        step(1,[group(0.),group(.1)];rho="fine")
        @test new["events"]==["split_or_merge","split_or_merge"]
        step(2,[group(0.)])
        @test new["events"]==["split_or_merge"]
        prior=only(new["models"])["points"]
        step(8_000_002,Any[];yaw=71.5,right=-.4,forward=1.25)
        @test only(new["models"])["points"]!==prior
        @test prior==group(0.)["points"]
        step(8_000_003,Any[])
        @test isempty(new["models"])
        step(9_000_000,[group(2.0*i) for i in 1:9])
        @test length(new["models"])==8 && new["events"]==["capacity"]
        step(9_000_001,[group(0.;kind="obstacle")];linked=false)
        @test new["events"]==["body_correspondence_unavailable"]
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    test_structure_matches()
end
