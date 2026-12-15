using Test, Serialization, Random
include("feeding.jl")
@testset "Island preserves the central pasture and clips natural obstacles" begin
    wide=family(first(SEEDS))
    w=wide.world
    core=family(first(SEEDS);side=ORIGINAL_SIDE,indexed=false).world
    @test DEFAULT_SIDE==4096
    @test H.island_world(w) && !H.island_world(core)
    @test !default_island(WIDE_SIDE)
    @test w.xmin+w.xmax==core.xmin+core.xmax && w.zmin+w.zmax==core.zmin+core.zmax
    @test w.obstacles[1:length(core.obstacles)]==core.obstacles
    @test wide.obstacle_grid.source===w.obstacles
    @test w.initial==sum(w.grass)
    @test_throws ArgumentError deer_scene(ORIGINAL_SIDE+1)
    @test_throws ArgumentError deer_scene(ORIGINAL_SIDE;island=true)
    @test_throws ArgumentError deer_scene(2ORIGINAL_SIDE;island=true)
    cells=[H.cell(w,H.center(core,k)...) for k in eachindex(core.grass)]
    for key in (:material,:walkable,:grass,:capacity)
        @test getproperty(w,key)[cells]==getproperty(core,key)
    end
    for key in (:color,:density,:height)
        @test getproperty(w.traits,key)[cells]==getproperty(core.traits,key)
    end
    @test sum(w.capacity)>sum(core.capacity)
    natural=count(o->o.kind in (H.WorldFeatures.TREE,H.WorldFeatures.ROCK) && get(o,:solid,true),
        vcat(collect(SCENE.obstacles),collect(SCENE.low_obstacles)))
    @test length(core.obstacles)<length(w.obstacles)<length(core.obstacles)+natural*((DEFAULT_SIDE÷ORIGINAL_SIDE)^2-1)
    @test all(o->w.xmin<=o.x<w.xmax && w.zmin<=o.z<w.zmax,w.obstacles)
    @test all(o->H.ocean_clear(w,(o.x,o.z),(o.x,o.z),o.radius),w.obstacles)
    sea=reshape(w.material.==H.OCEAN,w.nx,w.nz)
    @test all(sea[1,:]) && all(sea[end,:]) && all(sea[:,1]) && all(sea[:,end])
    @test all(k->!sea[k] || (!w.walkable[k] && iszero(w.capacity[k]) && iszero(w.grass[k])),eachindex(w.grass))
    @test H.grass!(w,1,DAY)==0
    @test !H.clear(w,H.center(w,1),H.center(w,1),wide.obstacle_grid)
    # The existing river can still be entered. Approaching open sea cannot.
    @test any(eachindex(w.material)) do k
        w.material[k]==H.WATER && H.clear(w,H.center(w,k),H.center(w,k),wide.obstacle_grid)
    end
    coast=findfirst(k->w.walkable[k] && sea[k-1],eachindex(w.material))
    @test coast!==nothing
    x,z=H.center(w,coast)
    @test !H.clear(w,(x,z),(x-w.cellsize,z),wide.obstacle_grid)
    @test !H.clear(w,(x,z),(x-w.cellsize,z))
    Deer.P.configured_predator_terrain_enable!(w)
    @test !Deer.P.configured_predator_terrain_clear(w,(x,z),(x-w.cellsize,z))
    Deer.P.configured_predator_terrain_enable!(w;enabled=false)
    @test !H.ocean_clear(w,(x,z),(x-w.cellsize/2+.1,z),.25)
    @test H.ocean_clear(w,(x,z),(x,z),.25)
    # Two land endpoints on opposite sides of a one-cell inlet.
    k=H.cell(w,0.,6.)
    w.material[k]=H.OCEAN
    @test !H.ocean_clear(w,H.center(w,k-1),H.center(w,k+1),.25)
    @test H.ocean_clear(w,H.center(w,k-1+w.nx),H.center(w,k+1+w.nx),.25)
    original_wide=family(first(SEEDS);side=WIDE_SIDE).world
    @test !H.island_world(original_wide)
    @test length(original_wide.obstacles)==length(core.obstacles)+natural*((WIDE_SIDE÷ORIGINAL_SIDE)^2-1)
end

@testset "Circular broad phase preserves occlusion, movement and draws" begin
    seed=first(SEEDS)
    original=family(seed;side=ORIGINAL_SIDE,indexed=false)
    indexed=family(seed;side=ORIGINAL_SIDE)
    @test indexed.world.walkable==original.world.walkable
    @test indexed.world.grass==original.world.grass
    for t in 0:WINDOW-1
        @test isequal(Deer.step!(original;stimulus=disturbance(t)),
                      Deer.step!(indexed;stimulus=disturbance(t)))
    end
    @test all(k->isequal(getfield(original.animals,k),getfield(indexed.animals,k)),fieldnames(H.Animals))
    @test indexed.world.grass==original.world.grass
    @test rand(copy(indexed.rng))==rand(copy(original.rng))
    # Tangent at the endpoint, centre outside the sight disk, across a bucket edge.
    obstacles=[H.RDLMigrationProbe.Circle(8.,0.,.5)]
    grid=H.ObstacleGrid()
    @test !H.segment_clear(obstacles,(-8.,0.),(7.5,0.),0.,grid)
    @test H.segment_clear(obstacles,(-8.,0.),(7.25,0.),0.,grid)
    @test !H.segment_clear(obstacles,(-8.,0.),(7.25,0.),.25,grid)
    @test !H.segment_clear(obstacles,(7.5,0.),(7.5,0.),0.,grid)
    empty!(obstacles)
    @test H.segment_clear(obstacles,(-8.,0.),(7.5,0.),0.,grid)
    # Repeatable probes across both signs, including bodies, empty space and obstacles.
    rng=Xoshiro(seed)
    for margin in (0.,.25)
        @test all(1:1000) do _
            p=(128rand(rng)-64,128rand(rng)-58)
            q=p.+(44rand(rng)-22,44rand(rng)-22)
            objects=indexed.world.obstacles
            H.segment_clear(objects,p,q,margin,indexed.obstacle_grid)==H.segment_clear(objects,p,q,margin,nothing)
        end
    end
end
@testset "Observed agreement changes the choice without a leader" begin
    rates=feeding_probe.(0:5)
    @test all(diff(rates).>0)
    alone=feeding_probe(5;synchrony=false)
    @test alone<feeding_probe(1;n=1)<rates[end]<1
    @test feeding_probe(0;synchrony=false)==alone
    @test feeding_probe(5;energy=Deer.BODY.energy_limit)==rates[end]
    @test feeding_probe(5;grass=false)==feeding_probe(5;grass=false,synchrony=false)
    @test feeding_probe(5;danger=true)<alone
    herd,obs=feeding_scene(5)
    @test obs.grazers_seen==5
    grazing=Deer.plan!(herd,1,obs,.5,0.)
    @test grazing.state==H.GRAZE
    @test grazing.request==Deer.BODY.bite==.025/4
    @test Deer.RUMEN.chew==.00625 && Deer.BODY.gut_limit==4. && Deer.BODY.yield==3.
    herd.synchrony=false
    @test Deer.plan!(herd,1,obs,.5,0.).state==H.REST
    # A coarse stationary silhouette is not evidence of another deer's meal.
    herd,obs=feeding_scene(1;n=1)
    herd.animals.z[2]=herd.animals.z[1]+Deer.SENSE.detail_range+1
    far=Deer.observe(herd,1,nothing,1.)
    @test far.nearby==1 && far.grazers_seen==0 && far.feeding==far.resting==far.walking==far.ruminating==0
    @test Deer.routine_support(obs,1.,0.,0.).feeding==0
    @test Deer.routine_support(obs,1.,1.,1.).feeding==0
    @test Deer.routine_support(obs,0.,1.,0.).feeding==0
end
@testset "Coherent walking is local, directional and persistent" begin
    still=(0.,0.)
    one=Deer.collective_motion(still,(1.,0.),20.)
    brief=Deer.collective_motion(still,(12.,0.),20.)
    steady=Deer.collective_motion((.6,0.),(12.,0.),20.)
    @test 0<one.support<brief.support<steady.support<1
    @test steady.support≈.6^2*20/(20+Deer.CHOICE.half_support)
    @test steady.alignment[1]>0 && steady.alignment[2]==0
    @test Deer.collective_motion(steady.trend,(-12.,0.),20.).support==0
    lost=Deer.collective_motion(steady.trend,still,0.)
    @test lost.alignment==still && lost.support==0 && 0<lost.trend[1]<steady.trend[1]

    # Two equidistant companions in sight, one moving each way.
    positions=[(-6.,26.),(-7.,27.),(-5.,27.)]
    herd=Deer.build(SCENE,positions,[0,0,0];seed=first(SEEDS),collective_walk=true)
    herd.gaze[1]=pi/2
    herd.animals.state.=H.SEARCH
    herd.moved[2:3].=true
    herd.animals.heading[2:3].=(0.,pi)
    observe()=Deer.observe(herd,1,nothing,1.)
    opposed=observe()
    @test opposed.nearby==2 && opposed.walking>0
    @test opposed.motion.support<eps()
    herd.animals.heading[3]=0.
    together=observe()
    @test together.walking==opposed.walking && together.motion.support>0
    @test herd.attention[1].walk_trend==still
    Deer.plan!(herd,1,together,.5,0.)
    @test herd.attention[1].walk_trend==together.motion.trend
    @test observe().motion.support>together.motion.support
    @test Deer.routine_support(together,1.,1.,1.).walking==0
    herd.moved[3]=false
    @test 0<observe().motion.support<together.motion.support
    herd.animals.state[2]=H.FLEE
    flight=Deer.observe(herd,1,nothing,1.;flight_mode=:sync)
    @test flight.runner_weight>0 && flight.motion.support==0 && flight.alignment==still
    herd.animals.state[2]=H.SEARCH
    herd.animals.x[2]=positions[1][1]+2Deer.SENSE.companion_range
    @test observe().nearby==1 && observe().motion.support==0
    herd.synchrony=false
    @test observe().motion===nothing
    @test_throws ArgumentError Deer.build(SCENE,positions,[0,0,0];seed=1,attraction=-1.)
end
@testset "Energy shortfall still matters when five companions rest" begin
    body=Deer.BODY
    half=body.gut_limit/2
    join_energy=body.target-body.hunger_span
    for energy in (body.energy_limit,body.target,body.target-body.hunger_span/2,join_energy)
        old_deficit=clamp((body.target-energy)/body.hunger_span,0.,1.)
        base=Deer.CHOICE.vacancy_drive
        @test Deer.feeding_pressure(energy,half).drive==.5*(base+(1-base)*old_deficit)
    end
    @test Deer.feeding_pressure(1.,body.gut_limit).drive==0.
    # Same grass, stomach, neighbors and draw. Only the observer's energy changes.
    herd,obs=feeding_scene(0;gut=half)
    @test obs.resting>0 && obs.feeding==0
    probes=map((join_energy,70.,50.,30.,10.)) do energy
        herd.animals.energy[1]=energy
        snapshot=Ref{NamedTuple}()
        function record(i,state,draw,scores,social,drive)
            rates=H.relational_score_distribution(collect(scores))
            snapshot[]=(;social,drive,graze=rates[GRAZE_INDEX],rest=rates[REST_INDEX])
        end
        Deer.plan!(herd,1,obs,.5,0.;on_choice=record)
        snapshot[]
    end
    @test all(p->p.social==first(probes).social,probes)
    @test all(diff([p.drive for p in probes]).>0)
    @test all(diff([p.graze for p in probes]).>0)
    @test all(diff([p.rest for p in probes]).<0)
    @test last(probes).rest>0 && last(probes).graze<1
end
@testset "Rumen storage, continuous fermentation, delayed absorption" begin
    herd,obs=feeding_scene(5;gut=Deer.BODY.gut_limit)
    a=herd.animals
    rumen=herd.rumens[1]
    # Chewing alone does not free capacity, digest, or supply energy.
    before=a.energy[1]
    chew=Deer.plan!(herd,1,obs,.5,0.)
    @test chew.request==0
    @test chew.state==Deer.RUMINATE
    Deer.execute!(herd,1,chew)
    @test rumen.fine==Deer.RUMEN.chew && a.gut[1]==Deer.BODY.gut_limit
    @test a.energy[1]==before-Deer.BODY.quiet_cost && a.digested[1]==0
    @test herd.rumens[2].fine==0
    # Even away from chewing, both sizes ferment. Only fines pass, and
    # particles that just passed cannot also be absorbed on this tick.
    a.state[1]=H.SEARCH
    expected=(a.gut[1]-rumen.fine)*Deer.RUMEN.coarse_fermentation+
             rumen.fine*Deer.RUMEN.fine_fermentation
    before=a.energy[1]
    Deer.digest!(a,1,rumen)
    @test a.digested[1]≈expected && a.energy[1]≈before+Deer.BODY.yield*expected
    @test rumen.downstream≈Deer.RUMEN.chew*Deer.RUMEN.passage
    @test a.gut[1]+a.digested[1]+rumen.downstream≈Deer.BODY.gut_limit
    a.gut[2]=1.
    Deer.digest!(a,2,herd.rumens[2])
    @test a.digested[2]>0 && herd.rumens[2].downstream==0
    herd.rumens[3].downstream=1.
    Deer.digest!(a,3,herd.rumens[3])
    @test a.digested[3]==Deer.RUMEN.absorption && a.gut[3]==0
    @test a.digested[3]+herd.rumens[3].downstream≈1
end
@testset "Own contents and visible posture independently affect synchrony" begin
    half=Deer.BODY.gut_limit/2
    @test all(diff([feeding_probe(5;gut) for gut in (0.,half,Deer.BODY.gut_limit)]).<0)
    @test feeding_probe(5;gut=half,energy=70.)>feeding_probe(5;gut=half)
    @test activity_probe(0;gut=half,ruminating=5).ruminate>activity_probe(0;gut=half).ruminate
    @test activity_probe(0;gut=half,fine=half,ruminating=5).ruminate==0
    @test activity_probe(0;ruminating=5).ruminate==0
    @test activity_probe(0;gut=half,ruminating=5,synchrony=false)==
          activity_probe(0;gut=half,synchrony=false)
    herd,obs=feeding_scene(0;n=1,ruminating=1,gut=half)
    @test obs.ruminating>0 && obs.resting==obs.feeding==obs.walking==0
    herd.animals.gut[2]=half
    herd.rumens[2].fine=half/2
    @test Deer.observe(herd,1,nothing,1.)==obs
    herd.animals.z[2]=herd.animals.z[1]+Deer.SENSE.detail_range+1
    @test Deer.observe(herd,1,nothing,1.).ruminating==0
    herd.animals.state[1]=Deer.RUMINATE
    danger=Deer.observe(herd,1,(-6.,27.),1.)
    @test Deer.plan!(herd,1,danger,.5,0.).state in (H.ALERT,H.FLEE)
end
@testset "LW habitat and local sensory boundary" begin
    herd=family(first(SEEDS))
    w=herd.world
    @test w.xmax-w.xmin==w.zmax-w.zmin==DEFAULT_SIDE
    @test !isempty(w.obstacles)
    @test all(p->H.clear(w,p,p),START)
    @test all(t->H.clear(w,disturbance(t),disturbance(t)),PULSE)
    herd.gaze[1]=pi
    @test Deer.observe(herd,1,disturbance(0),1.).direct
    @test !Deer.observe(herd,1,disturbance(0),0.).direct
    herd.gaze[1]=0.
    @test !Deer.observe(herd,1,disturbance(0),1.).direct
    herd.gaze[1]=pi
    push!(w.obstacles,H.RDLMigrationProbe.Circle(-13.,26.,.5))
    @test !Deer.observe(herd,1,disturbance(0),1.).direct
    herd.calling[2]=true
    @test Deer.observe(herd,1,nothing,1.).heard>0
    herd.animals.x[2]=20.
    @test Deer.observe(herd,1,nothing,1.).heard==0
    @test Deer.observe(herd,5,nothing,1.).contact===nothing
    @test_throws ArgumentError Deer.build(SCENE,START,[0,1,1,0,2,6];seed=1)
end
@testset "No hidden mother tracking or same-tick alarm propagation" begin
    herd=family(first(SEEDS))
    herd.gaze[1]=pi
    herd.gaze[5]=pi/2
    obs=Deer.step!(herd;stimulus=disturbance(0))
    @test all(o->o.heard==0,obs)
    @test obs[5].contact==START[2]
    @test !obs[5].direct
    herd.animals.x[2]=20.
    herd.animals.current_cell[2]=H.cell(herd.world,20.,herd.animals.z[2])
    herd.calling[1]=true # Inject an audible event, no forced receiver action.
    other=deepcopy(herd)
    other.synchrony=false
    obs=Deer.step!(herd)
    Deer.step!(other)
    @test obs[5].contact===nothing && herd.attention[5].remembered_mother==START[2]
    @test obs[5].heard>0 && herd.attention[5].risk>other.attention[5].risk
    @test herd.attention[5].escape==(0.,0.)
    @test rand(copy(herd.rng))==rand(copy(other.rng))
end
@testset "A mother checks the last sighting, without tracking a hidden child" begin
    herd=family(first(SEEDS))
    mother,child=2,5
    herd.gaze[mother]=-pi/2
    att=herd.attention[mother]
    @test isempty(herd.attention[1].young) # B and C are already adults
    @test only(att.young).child==child
    @test Deer.young_gaze_offset(att,START[mother],0.,0,herd.young_gaze_weight)==0.
    obs=Deer.observe(herd,mother,nothing,1.)
    @test obs.young_contacts==[(1,START[child])]
    @test only(att.young).seen_tick<0
    Deer.plan!(herd,mother,obs,.5,0.)
    @test only(att.young).point==START[child]
    offset(t)=Deer.young_gaze_offset(att,START[mother],0.,t,herd.young_gaze_weight)
    @test offset(0)==0
    peak=Deer.HERD.memory_seconds÷2
    @test offset(peak)≈-herd.young_gaze_weight
    @test offset(peak)<offset(1)<offset(Deer.HERD.memory_seconds)==0.
    @test offset(1)≈offset(Deer.HERD.memory_seconds-1)
    @test abs(Deer.young_gaze_offset(att,START[mother],pi/2,peak,herd.young_gaze_weight))<1e-12
    att.risk=1.
    @test offset(1)==0.
    att.risk=0.
    herd.tick=1
    # A trunk breaks sight. The concealed child can move or disappear without
    # changing the planned action, gaze shift or mother's stored coordinates.
    push!(herd.world.obstacles,H.RDLMigrationProbe.Circle(-7.,27.,.3))
    other=deepcopy(herd)
    other.animals.z[child]=24.
    other.animals.current_cell[child]=H.cell(other.world,-7.,24.)
    @test Deer.observe(herd,mother,nothing,1.).young_contacts===nothing
    for model in (herd,other)
        hidden=Deer.observe(model,mother,nothing,1.)
        @test hidden.young_contacts===nothing
        Deer.plan!(model,mother,hidden,.5,0.)
        @test only(model.attention[mother].young)==Deer.YoungTrace(child,START[child],0)
    end
    # Compare the next scan under an identical rest, including the turn limit.
    for model in (herd,other)
        model.gaze[mother]=Deer.SENSE.scan_amplitude*sin(model.tick/Deer.SENSE.scan_period+mother)
        model.animals.heading[mother]=0.
    end
    control=deepcopy(herd)
    control.young_gaze_weight=0.
    rest=(state=H.REST,heading=0.,calling=false,request=0.)
    for model in (herd,other,control)
        Deer.execute!(model,mother,rest)
    end
    @test herd.gaze[mother]==other.gaze[mother]<control.gaze[mother]
    @test abs(herd.gaze[mother]-control.gaze[mother])<=pi/6
    @test herd.animals.energy==control.animals.energy
    @test rand(copy(herd.rng))==rand(copy(control.rng))
    pop!(herd.world.obstacles)
    herd.gaze[mother]=-pi/2
    Deer.plan!(herd,mother,Deer.observe(herd,mother,nothing,1.),.5,0.)
    @test only(att.young).seen_tick==1 && offset(1)==0.
    herd.bonds=false
    @test Deer.observe(herd,mother,nothing,1.).young_contacts===nothing
    @test_throws ArgumentError Deer.build(SCENE,START,MOTHERS;seed=1,young=(7,))
    @test_throws ArgumentError Deer.build(SCENE,START,MOTHERS;seed=1,young_gaze_weight=1.1)
end
@testset "Contact calls use familiar sound, not alarm, sight, or sender identity" begin
    herd=family(first(SEEDS))
    mother,child=2,5
    voices=(.10,.25,.75,.50,.30,.60)
    @test herd.calls===nothing
    @test_throws ArgumentError Deer.enable_contact_calls!(herd,(1.,))
    next_draw=rand(copy(herd.rng))
    calls=Deer.enable_contact_calls!(herd,voices)
    @test rand(copy(herd.rng))==next_draw
    @test all(isnothing,calls.familiar[1:4])
    @test calls.familiar[child]==voices[mother]
    att=herd.attention[mother]
    memory=Deer.HERD.memory_seconds
    @test Deer.contact_probability(att,2memory,0)==0.
    att.young[1]=Deer.YoungTrace(child,START[child],0)
    @test Deer.contact_probability(att,memory,0)==0.
    peak=Deer.contact_probability(att,2memory,0)
    @test 0<Deer.contact_probability(att,4memory,0)<peak<1
    @test Deer.contact_probability(att,2memory,2memory-1)<peak
    att.risk=1.
    @test Deer.contact_probability(att,2memory,0)==0.
    att.risk=0.
    # Simulate one acoustic event without bypassing the child's senses.
    herd.gaze[child]=pi/2
    push!(herd.world.obstacles,H.RDLMigrationProbe.Circle(-7.,27.,.3))
    calls.emitted[mother]=herd.tick
    listen()=Deer.observe(herd,child,nothing,1.)
    @test listen().voice_level==0.
    herd.tick+=1
    obs=listen()
    @test obs.contact===nothing && obs.voice_level>0 && obs.heard==0
    @test obs.voice_cue[2]>0 && abs(obs.voice_cue[1])<1e-12
    @test Deer.observe(herd,6,nothing,1.).voice_cue==(0.,0.)
    calls.timbre[mother]=voices[3]
    @test listen().voice_level==obs.voice_level && listen().voice_cue==(0.,0.)
    calls.timbre[mother]=voices[2]+Deer.CONTACT.timbre_span/2
    @test listen().voice_cue[2]≈obs.voice_cue[2]/2
    calls.timbre[mother]=voices[2]
    herd.bonds=false
    @test listen().voice_level==0.
    herd.bonds=true
    herd.animals.z[mother]=START[child][2]+Deer.SENSE.call_range
    @test 0<listen().voice_level<obs.voice_level
    herd.animals.z[mother]+=1
    @test listen().voice_level==0.
    herd.animals.z[mother]=START[mother][2]
    child_att=herd.attention[child]
    # A call changes the normal choice scores. It cannot create a sighting.
    snapshot=deepcopy(herd)
    plan=Deer.plan!(herd,child,obs,0.,0.)
    @test plan.state==H.SEARCH && sin(plan.heading)>0 && !plan.calling
    @test Deer.plan!(snapshot,child,obs,1.,0.).state!=H.SEARCH
    @test child_att.last_contact<0 && child_att.risk==0.
    @test calls.matched_at[child]==herd.tick
    herd.tick+=1
    quiet=listen()
    @test quiet.voice_level==0.
    pull=Deer.voice_pull!(calls,child,herd.tick,quiet,child_att)
    @test 0<pull[2]<Deer.HERD.mother_weight*obs.voice_cue[2]
    @test Deer.voice_pull!(calls,child,1+memory,quiet,child_att)===nothing
    pop!(herd.world.obstacles)
    seen=listen()
    @test seen.contact==START[mother]
    @test Deer.voice_pull!(calls,child,herd.tick,seen,child_att)===nothing
    @test calls.bearing_cue[child]==(0.,0.)
    io=IOBuffer()
    serialize(io,snapshot)
    resumed=deserialize(seekstart(io))
    for _ in 1:4memory
        @test Deer.step!(snapshot)==Deer.step!(resumed)
    end
    @test snapshot.calls.emitted==resumed.calls.emitted
    @test snapshot.calls.matched_at==resumed.calls.matched_at
    @test rand(copy(snapshot.calls.rng))==rand(copy(resumed.calls.rng))
end
@testset "Shared grass ration, nonnegative stock, day replay" begin
    herd=family(first(SEEDS))
    w=herd.world
    k=herd.animals.current_cell[1]
    stock=w.grass[k]
    @test stock>0
    herd.demand[k]=2stock
    H.allocate_grass!(w,herd.demand,herd.ratio,[k])
    @test herd.ratio[k]≈.5 && w.grass[k]==0 && w.eaten≈stock
    @test w.initial+w.grown≈sum(w.grass)+w.eaten
    herd=family(first(SEEDS))
    # Checkpoint with both digestive stages populated. The first chewing
    # decision can move in time; passage only begins on a later tick.
    has_passage(r)=r.fine>0 && r.downstream>0
    while herd.tick<DAY÷2 && !any(has_passage,herd.rumens)
        Deer.step!(herd;stimulus=disturbance(herd.tick))
    end
    @test any(has_passage,herd.rumens)
    io=IOBuffer()
    serialize(io,herd)
    resumed=deserialize(seekstart(io))
    # Verify resumption and a decision diagnostic consuming no simulation RNG.
    inspected=Ref(0)
    function inspect_choice(i,state,draw,scores,social,drive)
        inspected[]+=1
        @assert state==Deer.choose_activity(collect(scores),draw)
    end
    for model in (herd,resumed)
        for t in model.tick:DAY-1
            Deer.step!(model;stimulus=disturbance(t),on_choice=model===herd ? nothing : inspect_choice)
        end
    end
    @test inspected[]>0
    a=herd.animals
    w=herd.world
    @test all(>=(0),w.grass)
    @test w.initial+w.grown≈sum(w.grass)+w.eaten
    @test w.eaten≈sum(a.consumed)>0
    @test all(0 .<= getfield.(herd.rumens,:fine) .<= a.gut .<= Deer.BODY.gut_limit)
    @test all(r->r.downstream>=0,herd.rumens)
    @test a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    @test all(==(DAY),sum(a.counts;dims=2))
    @test all(i->H.clear(w,Deer.position(a,i),Deer.position(a,i)),eachindex(a.x))
    @test all(f->getfield(a,f)==getfield(resumed.animals,f),fieldnames(H.Animals))
    @test all(f->getfield.(herd.attention,f)==getfield.(resumed.attention,f),fieldnames(Deer.Attention))
    @test all(f->getfield.(herd.rumens,f)==getfield.(resumed.rumens,f),fieldnames(Deer.Rumen))
    @test w.grass==resumed.world.grass && w.updated==resumed.world.updated
    @test herd.alive==resumed.alive && herd.calling==resumed.calling &&
        herd.gaze==resumed.gaze && herd.moved==resumed.moved
    @test rand(copy(herd.rng))==rand(copy(resumed.rng))
end
@testset "Depleted animal leaves the active roster" begin
    herd=family(first(SEEDS))
    herd.animals.energy[1]=Deer.BODY.quiet_cost/2
    Deer.step!(herd)
    @test !herd.alive[1] && !herd.calling[1]
    consumed=herd.animals.consumed[1]
    @test Deer.step!(herd;stimulus=disturbance(1))[1]===nothing
    @test herd.animals.consumed[1]==consumed && sum(herd.animals.counts[1,:])==1
end
@testset "Rabbit two-layer allocation after extracting the common allocator" begin
    herd=family(first(SEEDS))
    w=herd.world
    H.enable_grass_layers!(w)
    k=herd.animals.current_cell[1]
    short=w.layers.short[k]
    tall=w.layers.long[k]
    herd.demand[k]=short/2
    w.layers.long_demand[k]=2tall
    H.allocate_grass!(w,herd.demand,herd.ratio,[k])
    @test herd.ratio[k]==1 && w.layers.long_ratio[k]==.5
    @test w.layers.short_eaten≈short/2 && w.layers.long_eaten≈tall
    @test w.grass[k]≈short/2 && w.eaten≈short/2+tall
    @test w.initial≈sum(w.grass)+w.eaten
end
