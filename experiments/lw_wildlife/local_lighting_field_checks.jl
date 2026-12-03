using Test, Random
include("../../src/lw/LW.jl")
isdefined(LW,:local_visual_range) || Base.include(LW,joinpath(@__DIR__,"../../src/lw/perception/local_lighting.jl"))

@testset "local illumination world field" begin
    torch=(x=0.,z=0.,radius=.08,height=1.4,solid=false,light_source=.04)
    field=LW.prepare_local_lighting([torch])
    @test field isa LW.LocalLightingField
    @test only(field.emitters).radius_squared≈16.
    @test LW.local_illumination(field,(0.,0.),0.)==1.
    @test LW.local_illumination(field,(2.,0.),0.)≈.5625
    @test 0<LW.local_illumination(field,(3.,0.),0.)<LW.local_illumination(field,(2.,0.),0.)
    @test LW.local_illumination(field,(4.,0.),0.)==0.
    @test LW.local_illumination(field,(8.,0.),0.)==0.
    @test LW.local_illumination(field,(3.,0.),.5)==.5
    @test LW.local_illumination(field,(8.,0.),1.)==1.
    @test LW.local_visual_range(field,(0.,0.),0.,12.)==12.
    @test LW.local_visual_range(field,(8.,0.),0.,12.)≈.6
    @test LW.local_visual_range(nothing,(0.,0.),0.,12.)≈.6
    @test LW.local_visual_range(field,(0.,0.),1.,12.)==12.
    @test LW.prepare_local_lighting([torch];enabled=false)===nothing
    @test LW.prepare_local_lighting([merge(torch,(light_source=0.,))])===nothing
    @test only(LW.prepare_local_lighting([merge(torch,(light_source=16.,))]).emitters).radius_squared==144.
    @test only(LW.prepare_local_lighting([torch];settings=(radius_scale=10.,)).emitters).radius_squared≈4.
    @test LW.local_illumination(LW.prepare_local_lighting([torch,torch]),(2.,0.),0.)==LW.local_illumination(field,(2.,0.),0.)
    @test_throws ArgumentError LW.prepare_local_lighting([torch];settings=(max_radius=-1.,))
    @test_throws ArgumentError LW.prepare_local_lighting([merge(torch,(light_source=NaN,))])
    @test_throws ArgumentError LW.local_illumination(field,(0.,0.),-1.)
    @test_throws ArgumentError LW.local_illumination(nothing,(0.,0.),2.)
    Random.seed!(92);expected=rand();Random.seed!(92)
    LW.local_illumination(field,(1.,0.),0.)
    @test rand()==expected
end

@testset "light source to target occlusion, separate from observer sight" begin
    torch=(x=0.,z=0.,radius=.08,height=1.4,solid=false,light_source=.04)
    rock=(x=1.,z=0.,radius=.25,height=2.,solid=true,light_source=0.)
    field=LW.prepare_local_lighting([torch,rock])
    @test LW.local_illumination(field,(2.,0.),0.)==0.
    @test LW.local_illumination(field,(2.,0.),.2)==.2
    @test LW.local_illumination(field,(.75,0.),0.)>0 # near surface receives light
    @test LW.local_illumination(field,(1.25,0.),0.)==0 # far surface is shadowed
    @test LW.local_illumination(field,(0.,2.),0.)>0
    # An emitter's own opaque housing must not extinguish its emitted light.
    @test LW.local_illumination(LW.prepare_local_lighting([merge(torch,(solid=true,))]),(2.,0.),0.)>0
    # A small non-solid flame does not turn into an opaque wall.
    second=merge(torch,(x=1.,light_source=.000001,))
    @test LW.local_illumination(LW.prepare_local_lighting([torch,second]),(2.,0.),0.)>0
    # Illuminate the target from the opposite side of the occluder.
    far_light=merge(torch,(x=3.,))
    @test LW.local_illumination(LW.prepare_local_lighting([torch,rock,far_light]),(2.,0.),0.)>0
end
