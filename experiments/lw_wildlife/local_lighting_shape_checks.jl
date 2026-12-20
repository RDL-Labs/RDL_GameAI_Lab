using Test
include("../../src/lw/LW.jl")

@testset "Landmark surface radius, ties and independent light paths" begin
    origin=(0.,0.)
    edge=(x=0.,z=49.,height=1.,radius=1.,color="blue",light_source=0.)
    low=merge(edge,(z=2.,height=.99,))
    outside=merge(edge,(z=49.01,))
    objects=[low,outside,edge,merge(edge,(color="red",))]
    shapes=LW.landmark_shape_candidates(objects,origin)
    @test first.(shapes)==[3,4]
    view=LW.landmark_fan(objects,origin,0.,"edge")
    @test only(view["features"])["distance"]==48.
    @test only(view["features"])["color"]=="blue"
    @test isempty(LW.landmark_fan([outside],origin,0.,"far")["features"])
    @test isempty(LW.landmark_fan(objects,origin,0.,"dark";night=true,shapes)["features"])
    @test !isempty(LW.landmark_fan([outside],(0.,1.),0.,"moved")["features"])
    # Keep the original final comparison inside the numerical guard band.
    barely_outside=merge(edge,(z=nextfloat(49.),))
    @test isempty(LW.landmark_fan([barely_outside],origin,0.,"edge")["features"])
    beacon=merge(edge,(z=100.,height=5.,color="orange",light_source=4.))
    wall=merge(edge,(z=80.,))
    @test isempty(LW.landmark_shape_candidates([beacon,wall],origin))
    @test length(LW.landmark_fan([beacon],origin,0.,"far";night=true)["lights"])==1
    @test isempty(LW.landmark_fan([beacon,wall],origin,0.,"far";night=true)["lights"])
    @test LW.configured_camp_landmark_view([beacon],origin,0.;night=true)===nothing
end

@testset "local light reveals surfaces, not an observer-wide range" begin
    object(x,z;radius=.5,height=8.,color="red",light=0.,solid=true)=
        (x=Float64(x),z=Float64(z),radius=radius,height=height,color=color,solid=solid,light_source=light)
    target=object(0,8)
    torch=object(-1,7;radius=.08,height=1.4,color="orange",light=.04,solid=false)
    objects=[target,torch]
    lighting=LW.prepare_local_lighting(objects)
    plain=LW.landmark_fan(objects,(0.,0.),0.,"scene";illumination=0.,night=true,all_colors=true)
    lit=LW.landmark_fan(objects,(0.,0.),0.,"scene";illumination=0.,night=true,all_colors=true,lighting)
    @test !any(f->f["color"]=="red",plain["features"])
    @test any(f->f["color"]=="red",lit["features"])
    @test lit["lights"]==plain["lights"] # Point-light detection is unchanged.
    @test LW.landmark_fan(objects,(0.,0.),0.,"day";illumination=1.,all_colors=true,lighting)==
        LW.landmark_fan(objects,(0.,0.),0.,"day";illumination=1.,all_colors=true)
    for subrays in (false,true)
        @test isempty(LW.skyline_fan(objects,(0.,0.),0.,"night";illumination=0.,subrays)["features"])
        @test any(f->f["color"]=="red",LW.skyline_fan(objects,(0.,0.),0.,"night";illumination=0.,subrays,lighting)["features"])
        @test LW.skyline_fan(objects,(0.,0.),0.,"day";illumination=1.,subrays,lighting)==
            LW.skyline_fan(objects,(0.,0.),0.,"day";illumination=1.,subrays)
    end
    observer_torch=object(1,0;radius=.08,height=1.4,color="orange",light=.04,solid=false)
    observer_lighting=LW.prepare_local_lighting([target,observer_torch])
    @test LW.local_illumination(observer_lighting,(0.,0.),0.)>0
    @test LW.local_illumination(observer_lighting,(0.,7.5),0.)==0
    @test isempty(LW.landmark_fan([target],(0.,0.),0.,"night";illumination=0.,lighting=observer_lighting)["features"])
    @test isempty(LW.skyline_fan([target],(0.,0.),0.,"night";illumination=0.,lighting=observer_lighting)["features"])

    # The rear object is lit, but the ray first meets a dark foreground wall.
    foreground=object(0,4;radius=1.,height=10.,color="gray")
    blocked_lighting=LW.prepare_local_lighting([foreground,target,torch])
    @test LW.local_illumination(blocked_lighting,(0.,7.5),0.)>0
    @test LW.local_illumination(blocked_lighting,(0.,3.),0.)==0
    @test isempty(LW.landmark_fan([foreground,target],(0.,0.),0.,"blocked";illumination=0.,lighting=blocked_lighting)["features"])
    for subrays in (false,true)
        @test isempty(LW.skyline_fan([foreground,target],(0.,0.),0.,"blocked";illumination=0.,subrays,lighting=blocked_lighting)["features"])
    end

    # A narrow dark surface on the center ray must not erase an independently
    # visible object reached by a neighbouring subray of the same sector.
    narrow=object(0,4;radius=.1,height=10.,color="gray")
    off_axis=object(8sind(5),8cosd(5);radius=.15)
    side_torch=object(3,7;radius=.08,height=1.4,color="orange",light=.04,solid=false)
    subray_lighting=LW.prepare_local_lighting([narrow,off_axis,side_torch])
    @test LW.local_illumination(subray_lighting,(0.,3.9),0.)==0
    plain_ray=LW.skyline_fan([narrow,off_axis],(0.,0.),0.,"subray";illumination=0.,lighting=subray_lighting)
    fine_rays=LW.skyline_fan([narrow,off_axis],(0.,0.),0.,"subray";illumination=0.,subrays=true,lighting=subray_lighting)
    @test isempty(plain_ray["features"])
    @test any(f->f["ref"]=="ray:0:0" && f["color"]=="red",fine_rays["features"])
end
