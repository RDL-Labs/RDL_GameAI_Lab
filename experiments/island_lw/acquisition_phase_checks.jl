using Test
include("../../src/lw/LW.jl")

function acquisition_phase_fixture()
    actor_map = LW.mb_map_state("observer")
    actor_map["goal_arrival"] = LW.D("food"=>LW.goal_arrival_state())
    acquisition = actor_map["acquisition"] = LW.acquisition_state()
    LW.mb_search_frontier!(LW.mb_search_resistance_state!(actor_map))
    food_loop = LW.BasicLoop("food"; probabilistic=true, seed=12)
    actor_map, acquisition, food_loop
end

phase_shell(ref, distance) = LW.D("ref"=>ref, "appearance"=>"ridged_shell",
    "forward"=>distance, "right"=>0., "distance"=>distance)

@testset "An observed approach prices travel to reach and pickup work separately" begin
    for (distance, travel) in ((1.892, 2.), (1.046, 0.))
        actor_map, acquisition, food_loop = acquisition_phase_fixture()
        nut = LW.D("ref"=>1, "appearance"=>"brown_capped_ovoid", "right"=>0.,
            "forward"=>distance, "distance"=>distance, "reach_seconds"=>travel)
        preview = LW.acquisition_preview!(actor_map, [nut], food_loop, 0;
            rho="fine", visible_approach=true)
        @test preview.estimate["travel_seconds"] == travel
        @test preview.estimate["acquire_seconds"] ≈ travel + 1
        @test acquisition["choice"] === nothing
    end
end

@testset "Parent can estimate food and retain sightings without selecting a method" begin
    actor_map, acquisition, food_loop = acquisition_phase_fixture()
    food_rng = deepcopy(food_loop.rng)
    shell = phase_shell(11, 5.)
    river = LW.D("ref"=>12, "distance"=>3., "forward"=>3., "right"=>0., "acquisition"=>"fishing")
    observed = [river, shell]
    for now in (0, 1_000_000, 2_000_000)
        preview = LW.acquisition_preview!(actor_map, observed, food_loop, now;
            rho="fine", visible_approach=true)
        @test only(preview.targets)["ref"] == preview.estimate["ref"] == 11
        @test preview.estimate["acquire_seconds"] ≈ LW.mb_travel_seconds(shell["distance"]) + 1
        evidence = LW.mb_daily_evidence(actor_map, LW.D("visible"=>observed), 80., 0., now;
            estimate=preview.estimate)
        @test evidence["source"] == "visible" && evidence["site_ref"] == 11
        @test evidence["seconds"] == preview.estimate["acquire_seconds"]
        @test acquisition["sightings"][11]["observed_us"] == now
        @test acquisition["choice"] === nothing && acquisition["active"] === nothing
        @test isempty(acquisition["records"]) && isempty(acquisition["trials"])
    end
    @test only(LW.food_goal_sources(actor_map, Any[]))["ref"] == 11
    @test acquisition["next_us"] == 0 && acquisition["sequence"] == 0
    @test rand(deepcopy(food_loop.rng)) == rand(food_rng)
end

@testset "Execution uses the observation once and continues the same decision" begin
    actor_map, acquisition, food_loop = acquisition_phase_fixture()
    observed = [phase_shell(11, 5.), phase_shell(12, 8.)]
    food_rng = deepcopy(food_loop.rng)
    preview = LW.acquisition_preview!(actor_map, observed, food_loop, 0;
        rho="coarse", visible_approach=true)
    @test preview.ballot !== nothing && isempty(acquisition["records"])
    @test rand(deepcopy(food_loop.rng)) == rand(deepcopy(food_rng))
    # A second projection of the same observations would shift both sightings.
    sightings = deepcopy(acquisition["sightings"])
    grid = LW.food_sighting_grid(actor_map)
    grid["right"] += 1.
    target = only(LW.acquisition_commit!(actor_map, preview, food_loop, 0))
    grid["right"] -= 1.
    @test acquisition["sightings"] == sightings
    choice = acquisition["choice"]
    @test choice["ref"] == target["ref"]
    @test only(acquisition["records"])["choice"] == choice["method"]
    rand(food_rng) # One candidate draw for the two phases together.
    @test rand(deepcopy(food_loop.rng)) == rand(deepcopy(food_rng))
    LW.acquisition_result!(actor_map, "pickup", target["ref"], choice["acquire_seconds"], 1., false; now=0)
    trial = acquisition["active"]
    continued = LW.acquisition_preview!(actor_map, reverse(observed), food_loop, 1_000_000;
        rho="fine", visible_approach=true)
    @test continued.ballot === nothing
    @test only(LW.acquisition_commit!(actor_map, continued, food_loop, 1_000_000))["ref"] == target["ref"]
    @test acquisition["choice"] === choice && acquisition["active"] === trial
    @test length(acquisition["records"]) == 1 && isempty(acquisition["trials"])
    @test rand(deepcopy(food_loop.rng)) == rand(food_rng)
end

@testset "Discovery settles exploration before the pickup is selected" begin
    actor_map, acquisition, food_loop = acquisition_phase_fixture()
    LW.acquisition_targets!(actor_map, Any[], food_loop, 0)
    LW.acquisition_result!(actor_map, "explore", nothing, acquisition["choice"]["seconds"], 1., false; now=0)
    preview = LW.acquisition_preview!(actor_map, [phase_shell(11, 5.)], food_loop, 1_000_000;
        rho="fine", visible_approach=true)
    discovery = only(acquisition["trials"])
    @test discovery["status"] == "achieved" && discovery["evidence"]["ref"] == 11
    @test acquisition["choice"] === nothing && length(acquisition["records"]) == 1
    target = only(LW.acquisition_commit!(actor_map, preview, food_loop, 1_000_000))
    @test !haskey(acquisition["methods"], "pickup")
    LW.acquisition_result!(actor_map, "pickup", target["ref"], acquisition["choice"]["acquire_seconds"],
        1., true; now=1_000_000)
    @test last(acquisition["trials"])["predecessor"] == discovery["id"]
    @test acquisition["methods"]["explore"]["completed"] == acquisition["methods"]["pickup"]["completed"] == 1
end

@testset "An estimate can price spoilage and daylight without learning a site visit" begin
    actor_map, acquisition, food_loop = acquisition_phase_fixture()
    now, day_us = 1_000_000, 17_280_000_000
    observed = [phase_shell(11, 5.), phase_shell(12, 8.)]
    daily = actor_map["daily_plan"] = LW.mb_daily_plan_state("observer", 9)
    LW.mb_plan_context!(actor_map, now, day_us, 80., .001)
    LW.harvest_intake_pickup!(actor_map, "observer", 9, 0)
    preview = LW.acquisition_preview!(actor_map, observed, food_loop, now;
        rho="fine", visible_approach=true)
    estimate = preview.estimate
    context = (held=fill(LW.RDLBody.RAW_SHELLFISH, 2), targets=preview.targets, estimate,
        body=LW.Body(10., 0., 80., 0.), gut=LW.RDLBody.Digestion(), processing=true)
    LW.mb_daily_request!(actor_map, LW.D("visible"=>observed), LW.D("distance"=>5.),
        false, 2, 80., 0., now, day_us; estimate, intake_context=context)
    @test only(daily["decisions"])["intake"]["continue_penalty"] > 0
    @test daily["active"]["target_ref"] === nothing
    @test !haskey(daily["active"], "stage_technique")
    @test acquisition["choice"] === nothing && isempty(acquisition["records"])
    @test LW.harvest_next_kind(actor_map, Any[], estimate) == LW.RDLBody.RAW_SHELLFISH
    recalled = LW.mb_daily_evidence(actor_map, LW.D("visible"=>Any[]), 80., 0., now; estimate)
    @test recalled["source"] == "sighting" && recalled["site_ref"] == estimate["ref"]

    daylight = LW.predictability_state!(actor_map)
    LW.predictability_perceive!(actor_map, LW.D("distance"=>0.), true, "day", now, day_us, 13_000_000_000)
    forecast = LW.predictability_forecast!(actor_map, nothing, now, day_us; food_estimate=estimate)
    LW.predictability_selected!(actor_map, forecast, true, now)
    @test daylight["pending"]["site_ref"] == estimate["ref"]
    # Exercise a real draw of the other site. The preview must not narrow the ballot.
    @test estimate["ref"] == 11
    for _ in 1:64
        rand(copy(food_loop.rng)) >= preview.ballot.probabilities[1] && break
        rand(food_loop.rng)
    end
    other = only(LW.acquisition_commit!(actor_map, preview, food_loop, now))
    @test other["ref"] == 12
    LW.predictability_bind_acquisition!(actor_map, now, day_us)
    @test daylight["pending"]["site_ref"] == 12
    @test forecast["site_ref"] == 11 && daylight["learning_updates"] == 0
    daily["active"]["stage"] = "known_food"
    LW.mb_daily_acquisition!(actor_map, acquisition["choice"], now)
    @test daily["active"]["target_ref"] == 12
    @test daily["active"]["stage_technique"] == "pickup"
    @test !haskey(daily["models"], "known_food:pickup")
end
