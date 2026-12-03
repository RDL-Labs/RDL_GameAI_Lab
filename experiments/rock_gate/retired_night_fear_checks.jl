using Test, Serialization, Random, JSON3
include("../../src/lw/LW.jl")

@testset "retired night fear cannot be enabled" begin
    for setting in ("on",true,false,"unknown")
        @test_throws r"config.night_fear is retired" LW.run_integrated((config=(night_fear=setting,),))
    end
    @test_throws r"night_fear_enabled is retired" LW.lw_day(nothing,nothing;night_fear_enabled=true)
    for name in (:night_fear_state,:night_return_estimate!,:night_fear_update!,:night_fear_request!)
        @test !isdefined(LW,name)
    end
end

# A short day includes ordinary navigation, public expressions and the night
# boundary. The fixture does not demand a particular return or exchange count.
const RETIRED_FEAR_CLOCK=merge(LW.native_clock(),(day_us=48_000_000,
    phase_boundaries_us=[0,0,32_000_000,48_000_000],quiet_night_us=40_000_000))
const RETIRED_FEAR_SCENE=merge(LW.native_scene(19),
    (positions=[[0.,0.],[.1,0.],[0.,.1]],home=[0.,0.],food=Any[],
     obstacles=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
     initial_inventory=[0,0,0],reserve=[95.,95.,95.],social_relationships=true))
const RETIRED_FEAR_CONFIG=(days=2,seed=33,learning="off",food="finite",hazards="off",mb_simulation="on")
retired_fear_input(config)=JSON3.read(JSON3.write((scene=RETIRED_FEAR_SCENE,clock=RETIRED_FEAR_CLOCK,config=config)))
retired_fear_normalize(value)=JSON3.read(JSON3.write(value),Any)

@testset "omitted and historical off keep the same state and random streams" begin
    mktempdir() do directory
        missing_input=retired_fear_input(RETIRED_FEAR_CONFIG)
        off_input=retired_fear_input(merge(RETIRED_FEAR_CONFIG,(night_fear="off",)))
        result,_=LW.run_integrated(missing_input;checkpoint_dir=joinpath(directory,"missing"))
        disabled,_=LW.run_integrated(off_input;checkpoint_dir=joinpath(directory,"off"))
        for key in ("events","counts","final_agents","daily","mb_map","home_activity","social_relationships")
            @test retired_fear_normalize(result[key])==retired_fear_normalize(disabled[key])
        end
        for actor in LW.IDS
            @test !haskey(result["mb_map"][actor],"night_fear")
            @test !haskey(disabled["mb_map"][actor],"night_fear")
        end
        missing_state=deserialize(joinpath(directory,"missing/day-002.jls")).state
        off_state=deserialize(joinpath(directory,"off/day-002.jls")).state
        for actor in LW.IDS, family in keys(missing_state[:loops][actor])
            @test rand(deepcopy(missing_state[:loops][actor][family].rng),UInt64,8)==
                  rand(deepcopy(off_state[:loops][actor][family].rng),UInt64,8)
        end
        resumed,_=LW.run_integrated(off_input;resume_from=joinpath(directory,"off/day-001.jls"))
        for key in ("events","counts","final_agents","daily","mb_map","home_activity","social_relationships")
            @test retired_fear_normalize(disabled[key])==retired_fear_normalize(resumed[key])
        end
        # Direct legacy API callers may still explicitly disable the removed path.
        direct=LW.lw_day(missing_input.scene,missing_input.clock;days=2,basic_loop=true,
            landmark_routes=true,mb_simulation=true,choice_seed=33,night_fear_enabled=false)
        for key in ("events","counts","final_agents","mb_map")
            @test retired_fear_normalize(result[key])==retired_fear_normalize(direct[key])
        end
    end
end
