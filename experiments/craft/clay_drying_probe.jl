# Called after the real branch lesson. No clay recipe, drying duration or
# teacher is supplied. The local fixture sets the goal, position, sight,
# heat-source phase and observation window, not the selected motion.
function check_clay_drying(lesson)
    (;school,pupil,distracted,no_failure) = lesson
    (;demo,world,b) = school
    M = LW.Materials
    station = (id=1,site=:camp,position=(.4,.8))
    function wet_lump()
        materials = M.World(1,M.CLAY_RULES.forming_water)
        @test M.wet!(materials,1) == :wetted
        materials
    end
    function attempt!(person,materials,source,window;rho=:fine,yaw=0.)
        LW.clay_drying_step!(materials,station,source,world,person,yaw,
            LW.BasicLoop("dry"),source.now_s+window;rho)
    end
    dry_state(person) = person[LW.processing_observation_key(LW.DRY_WORK)]
    # Fork the clock at the end of B's earlier attempt. Keep the same hearth.
    @test LW.fire_phase(demo) == :flame
    glow = deepcopy(demo)
    @test LW.advance_fire!(glow,glow.now_s+glow.dry_wood) == :embers
    @test LW.fire_heat_at(demo,station.position) == M.CLAY_RULES.firing_heat
    @test 0 < LW.fire_heat_at(glow,station.position) < M.CLAY_RULES.firing_heat

    checkpoint = IOBuffer()
    serialize(checkpoint,pupil)
    restore() = deserialize(seekstart(checkpoint))
    original = deepcopy(dry_state(pupil)["relations"])
    branch_key = only(keys(original))
    branch = original[branch_key]
    @test branch["demonstrations"] == branch["self_successes"] == 1

    @testset "No visible wetness, setting or gesture" begin
        hidden = deepcopy(world)
        push!(hidden.obstacles,LW.RDLMigrationProbe.Circle(.2,.4,.08))
        unseen = LW.clay_drying_scene(wet_lump(),station,glow,hidden,b,0.;rho=:fine)
        @test unseen.surface === unseen.moisture === nothing
        @test length(LW.drying_candidates(pupil,unseen)) == 1
        for (person,rho,yaw) in ((distracted,:fine,0.),(pupil,:coarse,0.),(pupil,:fine,180.))
            source, batch = deepcopy(glow), wet_lump()
            before = deepcopy(person)
            result = attempt!(person,batch,source,64;rho,yaw)
            @test result.selected["action"] == "defer" && result.trial === nothing
            @test source.now_s == glow.now_s && batch.evaporated == 0
            @test dry_state(before) == dry_state(person)
        end
        batch = wet_lump()
        cold = LW.Hearth(0.,1.;now_s=glow.now_s)
        @test attempt!(pupil,batch,cold,64).trial === nothing
        batch.transport.piece_sites[1] = :bank
        @test attempt!(pupil,batch,glow,64).trial === nothing
        batch.transport.piece_sites[1] = :camp
        push!(batch.transport.cargo,1)
        @test attempt!(pupil,batch,glow,64).trial === nothing
    end

    # Identical wet surface, gesture and appearance of a nearby visible fire.
    # Only the world uses heat. Compare independent branches of the same MB.
    fresh = wet_lump()
    scene(source) = LW.clay_drying_scene(fresh,station,source,world,b,0.;rho=:fine)
    @test scene(glow) == scene(demo) && scene(glow).moisture == :wet
    @test propertynames(scene(glow)) == (:actor,:surface,:moisture,:place)
    @test_throws ArgumentError LW.drying_candidates(LW.mb_map_state(school.a),scene(glow))
    hypothesis = LW.remembered_drying(pupil,scene(glow))
    @test hypothesis.source == :transfer && hypothesis.basis == branch_key
    @test hypothesis.motion == LW.craft_motion(only(branch["craft_inputs"]))
    @test hypothesis.key != branch_key && !haskey(original,hypothesis.key)
    @test dry_state(pupil)["relations"] == original
    @test hypothesis.seconds == 128 && hypothesis.expected == 2/3
    # A different copy saw C's drying without practicing it.
    witness = LW.remembered_drying(no_failure,scene(glow))
    @test witness !== nothing && witness.source == :transfer && witness.expected == 1/2

    hot_actor, hot_source, hot_batch = restore(),deepcopy(demo),wet_lump()
    hot = attempt!(hot_actor,hot_batch,hot_source,64)
    @test hot.selected["action"] == "spread" && hot.trial["status"] == "interrupted"
    @test hot.trial["evidence"] == "moist"
    @test hot_batch.evaporated == 0 && M.clay_water(only(hot_batch.pieces)).fraction == 1.
    @test dry_state(hot_actor)["relations"] == original
    @test hot_source.burned-demo.burned == 64

    # Same initial flame without the short observation cutoff. The actor
    # never receives a heat level, nor a signal telling it when to switch.
    extended_source, extended_batch = deepcopy(demo), wet_lump()
    extended = attempt!(restore(),extended_batch,extended_source,200)
    @test extended.trial["status"] == "achieved" && extended.trial["source"] == "transfer"
    @test extended.trial["elapsed"] == 144 && extended.trial["forecast"] == 128
    @test extended_source.burned-demo.burned == demo.dry_wood
    @test LW.fire_phase(extended_source) == :embers
    @test extended_batch.evaporated == M.CLAY_RULES.forming_water
    @test only(extended_batch.pieces).substance == :clay

    person, source = restore(), deepcopy(glow)
    completed = attempt!(person,fresh,source,64)
    trial = completed.trial
    @test completed.selected["plan"] == hot.selected["plan"] == hypothesis
    @test trial["status"] == "achieved" && trial["evidence"] == "dry"
    @test trial["key"] == hypothesis.key && trial["basis"] == branch_key
    @test trial["source"] == "transfer" && trial["forecast"] == 128
    @test trial["motion"] == hypothesis.motion == extended.trial["motion"]
    @test trial["elapsed"] == 32 && glow.ember_s-source.ember_s == 32
    lump = only(fresh.pieces)
    @test lump.moisture == 0 && fresh.evaporated == M.CLAY_RULES.forming_water
    @test lump.substance == :clay && lump.shape == :lump && lump.firing_seconds == 0
    @test length(dry_state(person)["relations"]) == 2
    @test dry_state(person)["relations"][branch_key] == branch
    @test !any(r->r["event"]=="concept_lookup",dry_state(person)["records"])
    learned = dry_state(person)["relations"][trial["key"]]
    @test learned["self_successes"] == 1 && learned["demonstrations"] == 0
    @test only(learned["craft_inputs"]).self_trial
    @test LW.processing_relation_forecast(learned).seconds == trial["elapsed"]
    @test !haskey(person,"processing_mb") && fire_lesson(person) == fire_lesson(pupil)
    @test attempt!(person,fresh,source,64).trial === nothing
    @test_throws ArgumentError attempt!(person,wet_lump(),deepcopy(glow),64)
    next_attempt = attempt!(person,wet_lump(),source,64)
    @test next_attempt.trial["source"] == "personal" && next_attempt.trial["forecast"] == 32
    @test learned["self_successes"] == 2 && dry_state(person)["relations"][branch_key] == branch
    @test LW.processing_relation_forecast(branch).seconds == 128

    println((;hypothesis=hypothesis.source,expected=hypothesis.expected,
              branch_s=hypothesis.seconds, flame=hot.trial["status"], glow_s=trial["elapsed"],
              from_flame_s=extended.trial["elapsed"],next_estimate=next_attempt.trial["forecast"],
              water_lost=fresh.evaporated))
end
