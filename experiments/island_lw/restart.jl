# Launched by checks.jl with a fresh, temporary scene and checkpoint directory.
using JSON3, Test
include("../../src/lw/LW.jl")

@testset "Short-clock daily restart / three default people" begin
    dir=only(ARGS)
    scene=JSON3.read(read(joinpath(dir,"scene.json"),String))
    clock=merge(LW.native_clock(),(day_us=12_000_000,
        phase_boundaries_us=[0,8_000_000,10_000_000,12_000_000],
        quiet_night_us=11_000_000,sleep_rest_us=1_000_000))
    config=(days=2,learning="full",food="renewable",hazards="off",seed=97,
        mb_simulation="on",ground="patches",ground_wear="on",running="on")
    input=JSON3.read(JSON3.write((;scene,clock,config)))
    whole,_=LW.run_integrated(input;checkpoint_dir=dir)
    replay,_=LW.run_integrated(input;resume_from=joinpath(dir,"day-001.jls"))
    @test length(whole["daily"])==2
    for k in ("counts","replenishments","food_resources","consumed","ground","events")
        @test isequal(whole[k],replay[k])
    end
    @test whole["world_checkpoint"]["stock"]==replay["world_checkpoint"]["stock"]
    @test all(id->whole["final_agents"][id]["position"]==replay["final_agents"][id]["position"],LW.IDS)
end
