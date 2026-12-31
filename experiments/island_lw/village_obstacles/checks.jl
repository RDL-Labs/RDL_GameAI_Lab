using JSON3, Test
include("../four_actors.jl")
const OUT=joinpath(@__DIR__,"../../../outputs/village-obstacles")

@testset "Four-house passage, visibility and local final approach" begin
    geometry=JSON3.read(read(joinpath(OUT,"geometry.json")))
    base=JSON3.read(read(ARGS[1]))
    scene=LW.island_village(NamedTuple(base.scene),"four_houses")
    houses=LW.personal_houses(scene,LW.IDS)
    spec=merge(scene,(positions=[h.entrance for h in houses],))
    layers=LW.village_obstacle_layers(spec,geometry)
    circle(o)=LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius)
    high=circle.(layers.high)
    w=LW.moving_world(spec)
    w.obstacles=vcat(high,circle.(layers.low))
    ground=p->1.
    @test length(high)+length(layers.low)==length(spec.obstacles)+
        count(part->!any(o->o.x==part.x && o.z==part.z,spec.obstacles),geometry.obstacles)
    @test length(layers.trunks)==count(o->o.forage,geometry.obstacles)>0
    @test count(o->(o.x,o.z)==(0.,8.),w.obstacles)==1
    for house in houses
        center=house.rest_position
        outside=center.+2 .* (house.entrance.-center)
        back=center.-2 .* (house.entrance.-center)
        @test LW.movement_clear(w,center,outside,ground)
        @test !LW.movement_clear(w,center,back,ground)
        @test !any(o->LW.segment_hit(center,outside,o,0.),high)
        @test any(o->LW.segment_hit(center,back,o,0.),high)
        # At the rear, the near-house shortcut must leave the previously
        # selected direction intact. At the door it can still take effect.
        plan=Dict{String,Any}("direction"=>2,"approach_angle"=>90.)
        for (point,ok) in ((back,false),(outside,true))
            w.positions[house.owner]=point
            heading=atand((center.-point)...)
            target=Dict("right"=>0.,"forward"=>1.2,"distance"=>1.2)
            saved=copy(plan)
            @test LW.configured_house_approach!(plan,target,house,w,house.owner,heading,ground,true)==ok
            @test ok ? plan["approach_angle"]==0 : plan==saved
        end
    end
    # A low log obstructs walking, but not the other person's face. The
    # synthetic perpendicular crossing checks the real climb sensor only.
    logparts=filter(o->startswith(o.id,"log:1:"),geometry.obstacles)
    point(o)=(o.x,o.z)
    middle=(point(first(logparts)).+point(last(logparts)))./2
    dx,dz=point(last(logparts)).-point(first(logparts))
    normal=(-dz,dx)./hypot(dx,dz)
    a,b=LW.IDS[1:2]
    p=middle .- 0.5 .* normal
    q=middle .+ 0.5 .* normal
    w.positions[a]=p
    w.positions[b]=q
    heading=atand(normal...)
    @test !LW.movement_clear(w,p,q,ground)
    @test any(o->o["ref"]==b,LW.social_sight(w,a,heading,0;visual_obstacles=high,illumination=1.)["peers"])
    @test LW.climb_sample(w,a,heading,2,layers.low,high,ground)["clear"]
    @test !LW.movement_clear(w,(0.,5.),(0.,6.),ground)
    @test !any(o->LW.segment_hit((0.,5.),(0.,6.),o,0.),high)
    sites=LW.village_food_sites(spec.food,layers.trunks)
    for site in sites
        hasproperty(site,:target_trunk) || continue
        target=LW.food_point(site)
        origin=target.+(.75,0.)
        trunk=site.target_trunk
        @test LW.food_segment_clear(origin,target,site,[trunk])
        @test !LW.food_segment_clear(origin,target,site,[trunk,LW.RDLMigrationProbe.Circle(target[1]+.4,target[2],.1)])
        @test !LW.movement_clear(w,origin,target,ground)
        @test !LW.food_segment_clear(origin,target.-(.75,0.),(;),[trunk])
    end
end
