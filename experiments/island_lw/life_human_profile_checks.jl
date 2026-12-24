# No checkpoint required. Compare the selected controls with the frozen ordinary input.
using Test, JSON3
include("life_berries.jl")

@testset "Ordinary human settings on the seasonal island" begin
    @test island_human_profile("island")===(config=LIFE_CONFIG,lessons=LIFE_COURSE)
    @test_throws ArgumentError island_human_profile("unknown")
    ordinary=island_human_profile("ordinary")
    settings=JSON3.read(JSON3.write(ordinary),Dict{String,Any})
    fixture=joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json")
    legacy=JSON3.read(read(fixture,String),Dict{String,Any})
    for (key,value) in settings["config"]
        key in ("days","food","dropping") && continue
        @test value==legacy["config"][key]
    end
    for (key,value) in settings["lessons"]
        key in ("configured_camp_guide","configured_camp_guide_heading") && continue
        @test value==legacy["scene"][key]
    end
    config,scene=ordinary.config,ordinary.lessons
    @test (config.days,config.food,config.dropping)==(1,"finite","off")
    @test Set(string.(keys(config.mb_sensitivities)))==Set(LW.IDS)
    @test config.home_observation=="off" && !scene.configured_camp_guide &&
          !scene.configured_camp_landmark && !scene.configured_camp_experience
    @test scene.mb_navigation_mode=="goal_cues" && scene.mb_exploration_relations &&
          scene.goal_arrival && scene.gradient_roll && config.relation_field=="on"
    @test config.daily_delivery=="on" && scene.food_security_provision &&
          scene.activity_capacity && scene.personal_house_idle
    @test !any(key->haskey(scene,key),(:food,:landscape,:initial_personal_stock,
        :learned_mb_transfer,:food_exchange,:social_vocabulary_training,:symbol_diary))
end
