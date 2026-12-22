# Deterministic guard and accounting checks, separate from wall-time trials.
include("life_async_walk_501.jl")

function check_world_step(;phase="exploration",age=1_000_000,forward=4.,
        obstacles=LW.RDLMigrationProbe.Circle[],kind="landmark",load=0)
    actor="probe"
    bridge=LW.RDLBody.MacroBridge(100.,DAY)
    body=LW.HumanBody(bridge.body,bridge.hours_per_second)
    world=(;positions=Dict(actor=>(0.,0.)),bodies=Dict(actor=>body),inventory=Dict(actor=>load),obstacles)
    ground=LW.DistrictGround(_->1.,(-10.,10.,-10.,10.))
    wear=LW.GroundWear(DAY*1_000_000)
    LW.advance_wear!(wear,age)
    distance=Dict(actor=>0.)
    plans=LW.D()
    previous=LW.D()
    counts=Dict(actor=>Dict{String,Int}())
    events=Any[]
    stride=LW.configured_async_stride()
    stride.forecast=(;kind,leg="food",phase="exploration",now=0,forward,side=0.,speed=.5,load=0)
    moved=LW.configured_stride_tick!(stride,world,actor,0.,phase,age,ground,ground,wear,age,
        _->true,(0.,0.),distance,Dict(actor=>0.),plans,counts,previous,events)
    if moved
        expected,status,travel,_=LW.step(body,"walk",load,1.,true)
        @test status=="performed" && world.bodies[actor]===expected
        @test world.positions[actor]==(0.,travel)==stride.shifted_to
        @test distance[actor]==stride.travel==travel
        @test stride.steps==wear.operations==counts[actor]["walk"]==length(events)==1
        @test plans[actor]["action"]=="walk" && previous[actor][5]=="performed"
        @test only(events)["configured_rule"]=="async_walk"
        return "walk"
    end
    @test stride.forecast===nothing && world.positions[actor]==(0.,0.)
    @test world.bodies[actor]===body && wear.operations==0
    @test isempty(plans) && isempty(events) && isempty(counts[actor])
    only(keys(stride.stops))
end

@testset "501 movement while thinking" begin
    stride_checks()
    @test check_world_step(age=8_000_000)=="walk"
    @test check_world_step(age=9_000_000)=="age"
    @test check_world_step(phase="night")=="phase"
    @test check_world_step(load=1)=="load"
    @test check_world_step(forward=1.5)=="near"
    @test check_world_step(forward=.4,kind="ray")=="ray_end"
    @test check_world_step(obstacles=[LW.RDLMigrationProbe.Circle(0.,.5,.05)])=="blocked"
end
