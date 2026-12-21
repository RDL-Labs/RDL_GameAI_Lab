using Test
include("../../src/lw/LW.jl")

fixture(x,z,r;h=2.,light=0.,color="gray")=
    (x=Float64(x),z=Float64(z),radius=r,height=h,light_source=light,color=color)
circle(o)=LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius)
const land=(extent=(-128.,128.,-128.,128.),)

@testset "Move between windows without changing sensory packets" begin
    w=LW.world(true)
    a=first(LW.IDS)
    wear=LW.GroundWear(17_280_000_000)
    obstacles=[fixture(0,49,1.;color="blue"),fixture(0,49,1.;color="red"),
        fixture(-8,12.5,.5),fixture(7.8,-1.,.5),fixture(9.25,0,.2),
        fixture(7.8,4.,.25;h=.6),fixture(-40,35,1.2),fixture(112,3,.2)]
    high=circle.(obstacles)
    w.obstacles=[high;circle(fixture(-.1,1.,.25;h=.3))]
    objects=[obstacles;fixture(-4,6,1.2;h=5.,light=16.,color="orange")]
    index=LW.prepare_district_windows(land,obstacles,w.obstacles,objects)
    lighting=LW.prepare_local_lighting(objects)
    food=[(x=x,z=z) for (x,z) in ((0.,1.),(0.,12.),(7.,0.),(8.,6.),(-8.,9.),(112.,1.))]
    stock=[0,1,1,1,1,1]
    sites=LW.prepare_food_points(food)
    origin=(0.,0.)
    window=LW.district_window(index,origin)
    @test length(window.physical)<length(w.obstacles)
    @test length(window.shapes)<length(objects)
    @test window.physical !== LW.district_window(index,(-.01,0.)).physical
    @test LW.landmark_shape_hit(window.shapes,origin,(0.,1.),48.)==(1,48.)
    @test isempty(LW.district_window(index,(-120.,-120.)).physical)
    for p in (origin,(-.01,0.),(-8.,0.),(prevfloat(-8.),0.),(7.75,-2.),(8.,0.),
              (nextfloat(8.),0.),(63.,-7.),(111.,0.),(-120.,-120.))
        w.positions[a]=p
        win=LW.district_window(index,p)
        for angle in (0.,37.,90.,195.), illumination in (0.,.3,1.)
            night=illumination==0.
            yaw=Dict(a=>angle)
            vision=(;illumination,lighting)
            args=(w,a,yaw,food,stock)
            options=(;vision...,running=true,known_food_sites=(0,),food_points=sites)
            full=LW.perceive_movement(args...;options...,visual_obstacles=high)
            @test isequal(full,LW.perceive_movement(args...;options...,
                visual_obstacles=win.high,physical_obstacles=win.physical))
            if p==origin && angle==0. && illumination==1.
                @test full.empty_sites==[0]
                @test any(f->f["ref"]==1,full.visible)
                @test any(step->!step.clear,full.walks)
            end
            @test isequal(LW.ground_appearance(w,a,yaw,wear,0;vision...),
                LW.ground_appearance(w,a,yaw,wear,0;vision...,occluders=win.physical))
            @test isequal(LW.lateral_obstacles(obstacles,p,angle,a;vision...),
                LW.lateral_obstacles(obstacles,p,angle,a;vision...,circles=win.lateral))
            indexed=(;shapes=win.shapes,light_index=index.lights)
            @test isequal(LW.landmark_fan(objects,p,angle,a;night,all_colors=true,vision...),
                LW.landmark_fan(objects,p,angle,a;night,all_colors=true,vision...,indexed...))
            @test isequal(LW.configured_camp_landmark_view(objects,p,angle;night,lighting),
                LW.configured_camp_landmark_view(objects,p,angle;night,lighting,indexed...))
        end
    end
end

@testset "Light can be blocked beyond the shape horizon" begin
    p=(0.,0.)
    for (z,d) in ((20.,30.),(80.,105.)), blocked in (true,false)
        objects=[fixture(blocked ? 0. : 5.,z,.8),
            fixture(0.,d,1.2;light=16.,h=5.,color="orange")]
        index=LW.prepare_district_windows(land,objects,circle.(objects),objects)
        shapes=LW.district_window(index,p).shapes
        z>48 && @test isempty(shapes)
        full=LW.light_fan(objects,p,0.;night=true)
        @test isempty(full)==blocked
        @test isequal(full,LW.light_fan(objects,p,0.;night=true,shapes,light_index=index.lights))
        @test isequal(full,LW.landmark_fan(objects,p,0.,"dark";night=true,light_index=index.lights)["lights"])
    end
end
