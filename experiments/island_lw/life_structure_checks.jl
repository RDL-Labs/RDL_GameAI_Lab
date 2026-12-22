# Compare with a trusted local checkout of 691fab2d, without changing its files.
using Random, Test
isdefined(Main,:LW) || include("four_actors.jl")
module OriginalStructures
    using Main.LW: D, ground_neighbors
    using SHA
    isempty(ARGS) && error("supply the trusted checkout of 691fab2d")
    let path=abspath(ARGS[1],"src/lw/perception/local_structures.jl")
        code=replace(read(path,String),"\r\n"=>"\n")
        bytes2hex(sha256(code))=="8d414e7184513564d3f2a2e6aa1464d32f681ca8582b4101865ad53b45a44dc7" ||
            error("unexpected local_structures.jl, use 691fab2d")
        Base.include_string(@__MODULE__,code,path)
    end
end

function check_structure_map(old,new,ground,compact)
    @test isequal(old,new)
    @test new["source"]===ground["source"]
    @test all(zip(old["groups"],new["groups"])) do (before,after)
        all(key->typeof(before[key])===typeof(after[key]),("points","samples","links","boundaries"))
    end
    @test all(new["groups"]) do group
        compact && return isnothing(group["links"]) && isnothing(group["boundaries"])
        expected=filter(b->any(i->i in group["samples"],b["samples"]),new["boundaries"])
        actual=group["boundaries"]
        length(expected)==length(actual) && all(a===b for (a,b) in zip(expected,actual))
    end
end

function test_structure_maps()
    rng=Xoshiro(501)
    for trial in 1:100
        cells=Any[]
        for angle in LW.ANGLES, distance in LW.GROUND_SAMPLE_DISTANCES
            kind=trial<=2 ? "grass" : rand(rng,("grass","bare_ground","trampled_grass","water",nothing))
            push!(cells,LW.D("angle"=>angle,"distance"=>distance,"appearance"=>kind,
                "status"=>isnothing(kind) ? "occluded" : "sampled"))
        end
        ground=LW.D("cells"=>cells,"source"=>LW.D("observation"=>trial))
        rays=Any[LW.D("angle"=>a,"distance"=>trial<=2 ? 1. : rand(rng)*6,
            "status"=>trial<=2 ? "hit" : rand(rng,("hit","unknown","clear"))) for a in -90:30:90]
        trial==2 && (rays[4]["status"]="clear")
        trial==3 && empty!(rays)
        trial==4 && empty!(cells)
        obstacles=LW.D("samples"=>rays)
        for compact in (false,true), max_link in (1.,2.5)
            old=OriginalStructures.local_structures(ground,obstacles;compact,max_link)
            new=LW.local_structures(ground,obstacles;compact,max_link)
            check_structure_map(old,new,ground,compact)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    @testset "Ordered groups, shared boundaries and observed gaps" test_structure_maps()
end
