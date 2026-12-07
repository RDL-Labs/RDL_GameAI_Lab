using Test
include("../../src/lw/LW.jl")
const CONDITION_OBSERVER=first(LW.IDS)
const CONDITION_DAY_US=17_280_000_000

@testset "public rejection changes appearance evidence only" begin
    observer_map=LW.mb_map_state(CONDITION_OBSERVER)
    observer_map["acquisition"]=LW.D("methods"=>LW.D("fishing"=>LW.D("H"=>2.,"energy_successes"=>1,"spent_energy"=>3.)))
    fresh_stock=[0,0,0,0,2,0,0,0]
    changed_stock=[0,0,0,0,0,2,0,0]
    LW.food_condition_observe!(observer_map,Int[],fresh_stock,true,0,CONDITION_DAY_US)
    LW.food_condition_observe!(observer_map,Int[],changed_stock,true,CONDITION_DAY_US,CONDITION_DAY_US)
    condition_state=observer_map["food_conditions"]
    @test length(condition_state["pending"])==1
    @test !only(condition_state["pending"])["confirmed"]
    pending_before=deepcopy(condition_state["pending"])
    storage_before=deepcopy(condition_state["storage"])
    views_before=deepcopy(condition_state["views"])
    acquisition_before=deepcopy(observer_map["acquisition"])
    clock_before=observer_map["food_clock"]
    taste_before=deepcopy(get(observer_map,"food_taste_experiences",nothing))
    survival_before=[LW.food_storage_survival(observer_map,kind,1) for kind in LW.RDLBody.FOOD_KIND_IDS]

    observed_record=LW.food_condition_appearance_result!(observer_map,"grey_flesh",false,
        CONDITION_DAY_US+1;evidence="teacher_rejection")
    @test observed_record==LW.D("us"=>CONDITION_DAY_US+1,"appearance"=>"grey_flesh",
        "usable"=>false,"samples"=>1,"evidence"=>"teacher_rejection")
    @test observed_record===only(condition_state["records"])
    @test LW.food_condition_usable(observer_map,LW.RDLBody.SPOILED_FOOD)==0.
    @test condition_state["pending"]==pending_before
    @test condition_state["storage"]==storage_before
    @test condition_state["views"]==views_before
    @test observer_map["acquisition"]==acquisition_before
    @test observer_map["food_clock"]==clock_before
    @test get(observer_map,"food_taste_experiences",nothing)==taste_before
    @test [LW.food_storage_survival(observer_map,kind,1) for kind in LW.RDLBody.FOOD_KIND_IDS]==survival_before
    # A fresh fish is processable, not directly edible. Rejecting the displayed
    # grey material must not teach either edibility or rejection for silver fish.
    @test LW.food_condition_usable(observer_map,LW.RDLBody.FISH_FOOD)==.5
    @test !haskey(condition_state["conditions"],"silver_fish")
    @test !LW.RDLBody.food_edible(LW.RDLBody.FISH_FOOD)
    @test LW.RDLBody.FOOD_PROCESS_OUTPUT[LW.RDLBody.FISH_FOOD]!=0

    @test LW.food_condition_result!(observer_map,LW.RDLBody.SPOILED_FOOD,false,CONDITION_DAY_US+2)===false
    @test only(condition_state["pending"])["confirmed"]
    @test condition_state["storage"]==storage_before # no second loss for this episode
    @test last(condition_state["records"])==LW.D("us"=>CONDITION_DAY_US+2,
        "appearance"=>"grey_flesh","usable"=>false,"samples"=>2)
end

@testset "ordinary inspection retains result and bounded-history contract" begin
    observer_map=LW.mb_map_state(CONDITION_OBSERVER)
    condition_state=get!(LW.food_condition_state,observer_map,"food_conditions")
    # A restored unconfirmed episode still learns storage on own inspection.
    push!(condition_state["pending"],LW.D("source_kind"=>LW.RDLBody.FISH_FOOD,
        "appearance"=>"grey_flesh","confirmed"=>false,"observed_after_days"=>2))
    @test LW.food_condition_result!(observer_map,LW.RDLBody.FRUIT_FOOD,true,1)===false
    @test !only(condition_state["pending"])["confirmed"]
    @test isempty(condition_state["storage"])
    @test LW.food_condition_result!(observer_map,LW.RDLBody.SPOILED_FOOD,false,2)===false
    @test only(condition_state["pending"])["confirmed"]
    @test condition_state["storage"]["5"]["unusable_episodes"]==1
    @test condition_state["storage"]["5"]["shortest_observed_days"]==2
    inspection_results=[LW.food_condition_result!(observer_map,LW.RDLBody.SPOILED_FOOD,false,observation_us) for observation_us in 3:64]
    @test all(inspection_result->inspection_result===false,inspection_results)
    oldest_record=first(condition_state["records"])
    @test LW.food_condition_result!(observer_map,LW.RDLBody.SPOILED_FOOD,false,65)===oldest_record
    @test length(condition_state["records"])==64
    @test first(condition_state["records"])["us"]==2
    @test all(!haskey(record,"evidence") for record in condition_state["records"])
    @test condition_state["storage"]["5"]["unusable_episodes"]==1
end
