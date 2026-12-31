include("checks.jl")

@testset "Depth evidence is local and limited by the visible prefix" begin
    target=LW.D("right"=>0.,"forward"=>1.5,"distance"=>1.5)
    ray(a,d,status="hit")=LW.D("angle"=>a,"distance"=>d,"status"=>status)
    view=LW.D("coverage"=>"complete","output_limited"=>false,"samples"=>
        [ray(-15,.8),ray(0,2.),ray(15,.8)])
    detect()=LW.entry_depth_samples(view,target,.6,.2)
    @test only(detect()).bounded # back wall behind a gap
    view["output_limited"]=true
    @test isempty(detect())
    view["output_limited"]=false
    view["samples"][2]=ray(0,.7,"clear")
    @test isempty(detect()) # insufficient light
    view["samples"][2]=ray(0,.8)
    @test isempty(detect()) # continuous wall
    view["samples"]=[ray(0,2.),ray(15,.8)]
    @test !only(detect()).bounded
    view["samples"]=[ray(-15,3.,"clear"),ray(0,3.,"clear"),ray(15,3.,"clear")]
    @test isempty(detect()) # no nearby edge
    view["samples"]=[ray(45,.8),ray(60,2.),ray(75,.8)]
    @test isempty(detect()) # unrelated direction
end

@testset "A: recorded poses, fresh observations, no known entrance" begin
    base=JSON3.read(read(ARGS[1]))
    geometry=JSON3.read(read(joinpath(OUT,"geometry.json")))
    scene=LW.island_village(NamedTuple(base.scene),"four_houses")
    houses=LW.personal_houses(scene,LW.IDS)
    spec=merge(scene,(positions=[h.entrance for h in houses],))
    layers=LW.village_obstacle_layers(spec,geometry)
    w=LW.moving_world(spec)
    w.obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in vcat(layers.high,layers.low)]
    actor=first(LW.IDS)
    ground=p->1.
    ctx=(world=w,actor=actor,ground=ground,resistance=ground,objects=layers.high,window=nothing,
        source="observed",illumination=1.,lighting=nothing)
    # Omit entrance, wall orientation and owner entirely.
    h=first(houses)
    target=(;h.x,h.z,h.radius)
    poses=JSON3.read(read(joinpath(OUT,"connected-views.json")))
    for sec in (379,382,510,511)
        obs=only(o for o in poses if o.actor==actor && o.sec==sec)
        p=w.positions[actor]=Tuple(obs.p)
        rows=[LW.D("cost"=>o.clear ? 1. : nothing,"clear"=>o.clear,"ref"=>string(i-1))
            for (i,o) in enumerate(obs.probes)]
        make(r,c)=LW.configured_house_plan!(LW.configured_house_state(),target,p,obs.heading,0,1,r;
            eligible=true,entry_context=c)
        plan=make(rows,ctx)
        @test !haskey(make(rows,nothing),"entry_focus")
        if sec==379
            @test plan==make(rows,nothing)
            continue
        end
        focus=plan["entry_focus"]
        @test focus.rays==73 && focus.opening!==nothing
        @test plan["approach_span"]<=.5
        angle=plan["approach_angle"]
        q=p.+plan["approach_span"].*sincosd(obs.heading+angle)
        @test LW.movement_clear(w,p,q,ground)
        @test make(Any[],ctx)["approach_angle"]==angle # bypass the long probe gate
        if sec==511
            @test !LW.movement_clear(w,p,p.+sincosd(obs.heading+angle),ground)
        end
        println((;sec,focus,angle,clear_from_step=LW.movement_clear(w,q,(h.x,h.z),ground)))
    end
end
