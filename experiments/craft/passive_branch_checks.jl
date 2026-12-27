# The fixture supplies showers, viewing opportunities and the chosen branch.
# No person demonstrates a gesture. The observer gets no weather or item IDs.
include("island_branch_rain_checks.jl")

function passive_branch_trial()
    (;island,world,trees,obstacles,branch)=branch_rain_fixture()
    b=LW.IDS[2]
    memory=LW.mb_map_state(b)
    k=branch.id
    trunk=only(o for o in obstacles if o.world_id==k)
    sight_world=(positions=Dict(b=>(trunk.x,trunk.z-1.)),
                 obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in obstacles])
    vegetation=WetIsland.island_vegetation(island,world;first_day=136,
        weather_seed=WetIsland.ISLAND_WATER.seed,moving_clouds=true)
    surface=WetIsland.SurfaceWetness(vegetation)
    look(piece=branch;rho=:fine,yaw=0.,illumination=1.) =
        LW.island_branch_view(surface,trees,piece,trunk,sight_world,b,yaw;rho,illumination)
    channel=LW.processing_observation_key(LW.SURFACE_CHANGE)
    known(m)=m[channel]["relations"]

    branch_sky!(surface,k;rain=16.,shade=1.)
    wet=look()
    @test wet.sighting.moisture==:wet
    @test propertynames(wet)==(:actor,:day,:sighting)
    @test propertynames(wet.sighting)==(:anchor,:moisture,:surface,:place)
    @test propertynames(wet.sighting.anchor)==(:shape,:forward,:right,:size)
    @test look(;rho=:coarse).sighting===nothing
    @test look(;yaw=180.).sighting===nothing
    push!(sight_world.obstacles,LW.RDLMigrationProbe.Circle(trunk.x,trunk.z-.5,.1))
    @test look().sighting===nothing
    pop!(sight_world.obstacles)
    @test LW.surface_change_outlook(memory,wet)===nothing
    @test LW.observe_surface_change!(memory,wet)===nothing
    @test isempty(known(memory))
    before=deepcopy(memory)

    branch_sky!(surface,k)
    damp=look()
    @test damp.sighting.moisture==:damp
    @test LW.observe_surface_change!(memory,damp)===nothing
    @test LW.surface_change_outlook(memory,damp)===nothing
    @test isempty(known(memory))
    restored=rain_roundtrip(memory)
    unseen=look(;yaw=180.)

    branch_sky!(surface,k)
    dry=look()
    @test dry.sighting.moisture==:dry
    @test dry.sighting.anchor==wet.sighting.anchor
    learned=LW.observe_surface_change!(memory,dry)
    @test learned!==nothing && learned==LW.observe_surface_change!(restored,dry)
    @test memory[channel]==restored[channel]
    @test LW.observe_surface_change!(memory,dry)===nothing
    @test_throws ArgumentError LW.observe_surface_change!(memory,damp)
    @test_throws ArgumentError LW.observe_surface_change!(LW.mb_map_state(LW.IDS[1]),wet)
    relation=only(values(known(memory)))
    @test relation["input"]=="moist" && relation["output"]=="dry"
    @test relation["changes"]==1 && isempty(relation["teachers"])
    @test relation["demonstrations"]==relation["self_successes"]==relation["self_failures"]==0
    @test !haskey(relation,"craft_inputs")
    evidence=only(memory[channel]["records"])
    @test (evidence["first_cue"],evidence["last_same_cue"],evidence["cue"])==(:wet,:damp,:dry)
    @test (evidence["first_day"],evidence["last_same_day"],evidence["day"])==(136,137,138)
    @test LW.surface_change_outlook(memory,dry)===nothing

    # Each control has its own observer history. A different-looking branch
    # on the very same tree is dry too, but it does not close B's episode.
    another=first(p for p in LW.tree_parts(trees,k,:branch,surface.day)
                  if look(p).sighting.anchor!=dry.sighting.anchor)
    different=look(another)
    @test different.sighting.moisture==:dry
    for frames in ((wet,dry),(wet,unseen,dry),(wet,damp,different),
                   (wet,damp,look(;rho=:coarse)),(dry,))
        control=LW.mb_map_state(b)
        for frame in frames
            LW.observe_surface_change!(control,frame)
        end
        @test isempty(known(control)) && isempty(control[channel]["records"])
    end
    taken=deepcopy(trees)
    @test LW.take_tree_piece!(taken,branch,surface.day)
    @test LW.island_branch_view(surface,taken,branch,trunk,sight_world,b,0.;rho=:fine).sighting===nothing

    # A different wet branch, with no desired outcome passed to recall.
    branch_sky!(surface,k;rain=16.,shade=1.)
    novel=look(another)
    @test novel.sighting.moisture==:wet
    # Check the opposite direction without a preceding drying episode.
    # The same observer code must learn what was seen, not always predict dry.
    reverse_memory=LW.mb_map_state(b)
    LW.observe_surface_change!(reverse_memory,dry)
    @test LW.observe_surface_change!(reverse_memory,look())!==nothing
    @test only(values(known(reverse_memory)))["output"]=="moist"
    @test LW.surface_change_outlook(reverse_memory,novel)===nothing
    @test LW.surface_change_outlook(before,novel)===nothing
    forecast=LW.surface_change_outlook(memory,novel)
    @test forecast==(input="moist",output="dry",changes=1,last_same_days=1.,first_changed_days=2.)
    @test LW.remembered_drying(memory,merge(novel.sighting,(actor=b,place=LW.DRY_PLACE)))===nothing
    @test !haskey(memory,LW.processing_observation_key(LW.DRY_WORK))
    @test !haskey(memory,LW.processing_observation_key(LW.FIRE_WORK))
    @test LW.observe_surface_change!(memory,novel)===nothing
    @test LW.surface_change_outlook(memory,novel)==forecast
    cues=Symbol[novel.sighting.moisture]
    for _ in 1:4
        branch_sky!(surface,k;shade=1.)
        frame=look(another)
        push!(cues,frame.sighting.moisture)
        LW.observe_surface_change!(memory,frame)===nothing || break
    end
    @test cues[3]!=:dry && last(cues)==:dry
    @test length(known(memory))==1 && relation["changes"]==2
    @test isempty(trees.ready)
    branch_sky!(surface,k;rain=16.,shade=1.)
    revised=LW.surface_change_outlook(memory,look())
    @test revised.first_changed_days==(2+length(cues)-1)/2
    @test revised.first_changed_days>forecast.first_changed_days
    # Reinspection of an unrelated dry branch can now recall wetting
    # in the control that saw only the reverse, without leaking to B.
    branch_sky!(surface,k)
    branch_sky!(surface,k)
    dry_again=look(another)
    @test dry_again.sighting.moisture==:dry
    @test LW.surface_change_outlook(reverse_memory,dry_again).output=="moist"
    @test LW.surface_change_outlook(memory,dry_again)===nothing
    println((;actor=b,first=evidence,forecast,cloudy=cues,revised))

    # Fresh memory with unmodified seasonal clouds. Count changes in
    # appearances, not days since rain or the water hidden in the cell.
    seasonal=WetIsland.SurfaceWetness(WetIsland.island_vegetation(island,world;
        first_day=1,weather_seed=WetIsland.ISLAND_WATER.seed,seasonal_weather=true))
    yearly=LW.mb_map_state(b)
    for _ in 1:WetIsland.ISLAND_YEAR.days
        WetIsland.advance_vegetation!(seasonal)
        daily=LW.island_branch_view(seasonal,trees,branch,trunk,sight_world,b,0.;rho=:fine)
        LW.observe_surface_change!(yearly,daily)
    end
    changes=Dict(r["output"]=>r["changes"] for r in values(known(yearly)))
    @test length(known(yearly))==2
    @test changes["moist"]>0 && changes["dry"]>0
    @test abs(changes["moist"]-changes["dry"])<=1
    @test length(yearly[channel]["records"])<=LW.PROCESSING_OBSERVATION_RULES.history_limit
    @test !haskey(yearly,LW.processing_observation_key(LW.DRY_WORK))
    println((;days=seasonal.day,natural_changes=changes))
end

@testset "B observes wet branches outdoors without a teacher" begin
    passive_branch_trial()
end
