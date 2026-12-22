# Load a verified copy of the pre-change ground updater alongside LW.
using Test, Random
isdefined(Main,:LW) || include("four_actors.jl")
module OriginalGroundUpdate
    using Main.LW: D, ground_patterns, structure_memory
    using SHA
    isempty(ARGS) && error("supply the trusted checkout of 9e9aca5a")
    let path=abspath(ARGS[1],"src/lw/perception/ground_continuity.jl")
        code=replace(read(path,String),"\r\n"=>"\n")
        bytes2hex(sha256(code))=="78e88d2b5b5308e834f5f9bfd71be7f46522d412e7b5189a3f8b59942240a73c" ||
            error("unexpected ground_continuity.jl, use 9e9aca5a")
        Base.include_string(@__MODULE__,code,path)
    end
end

function test_ground_updates()
    @testset "Current points first, extension and cap" begin
        rng=Xoshiro(501)
        function compare_merge(ps,old)
            near(p,q)=LW.point_near(p,q,.25)
            expected=vcat(ps,[q for q in old if all(p->!near(p,q),ps)])
            extended=any(p->all(q->!near(p,q),old),ps)
            actual,gained=LW.merge_ground_points(ps,old)
            @test isequal(actual,expected[1:min(32,end)]) && gained==extended
            @test actual!==ps && actual!==old
        end
        for d in (prevfloat(.25),.25,nextfloat(.25))
            compare_merge([(0.,0.)],[(d,0.)])
        end
        compare_merge([(0.,0.),(.1,0.)],[(Float64(i),0.) for i in 31:-1:0])
        for _ in 1:100
            points()=(rand(rng),rand(rng))
            compare_merge([points() for _ in 1:rand(rng,1:15)],[points() for _ in 1:rand(rng,1:32)])
        end
    end

    old=LW.ground_memory("a")
    new=LW.ground_memory("a")
    function step(t,bands;linked=true,yaw=0.,right=0.,forward=0.)
        source=LW.D("actor"=>"a","observation"=>"ob:$t","capture_us"=>t)
        cells=Any[]
        groups=Any[]
        for (kind,distances) in bands
            indices=length(cells).+(0:length(distances)-1)
            append!(cells,[LW.D("angle"=>0,"distance"=>d) for d in distances])
            push!(groups,LW.D("appearance"=>kind,"pattern_ref"=>string(t,"/",length(groups)),
                "shape"=>"sampled_band_candidate","sample_indices"=>collect(indices)))
        end
        observation=LW.D("source"=>source,"cells"=>cells)
        patterns=LW.D("groups"=>groups)
        receipt=linked ? LW.D("actor"=>"a","source"=>new["source"],"before_us"=>new["capture_us"],
            "after_us"=>t,"right"=>right,"forward"=>forward,"yaw"=>yaw) : nothing
        @test OriginalGroundUpdate.update_ground!(old,observation,receipt,patterns)===old
        @test LW.update_ground!(new,observation,receipt,patterns)===new
        @test isequal(old,new)
        @test all(zip(old["models"],new["models"])) do (a,b)
            typeof(a["points"])===typeof(b["points"]) &&
                (a["points"]===a["current_points"])==(b["points"]===b["current_points"])
        end
    end
    band=("bare_ground",[1.,2.,4.])
    @testset "Ambiguity, context, motion and bounded histories" begin
        step(0,[band];linked=false)
        step(1,[("trampled_grass",[1.,2.,4.])])
        @test length(new["models"])==1
        step(1,[]) # same observation
        step(2,[band,band])
        @test new["events"]==fill("ambiguous_correspondence",2)
        step(3,[("grass",[1.]),("grass",[4.])])
        @test only(new["models"])["status"]=="observed_context_changed"
        step(4,[("grass",[1.,1.1])])
        @test only(new["models"])["status"]=="not_currently_supported"
        step(5,[band,band];linked=false)
        step(6,[band])
        @test new["events"]==["ambiguous_correspondence"]
        first_model,second_model=new["models"]
        @test first_model["pending_transforms"][1]!==second_model["pending_transforms"][1]
        step(8_000_005,[];yaw=27.,right=.1,forward=.3)
        @test length(new["models"])==2
        step(8_000_006,[])
        @test isempty(new["models"])
        step(9_000_000,fill(band,9))
        @test new["events"]==["active_model_capacity"]
        for t in 1:40
            step(10_000_000+t,[])
        end
        @test length(first(new["models"])["pending_transforms"])==32
        for t in 1:20
            step(11_000_000+t,[band];linked=t!=1)
        end
        @test length(only(new["models"])["links"])==16
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    test_ground_updates()
end
