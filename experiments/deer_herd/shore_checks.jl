using Test, Serialization
include("fixture.jl")

# A straight bank at x=0, unrelated to the legacy river at x≈12.
function shore_fixture(x;obstacles=NamedTuple[])
    surface=fill(H.BANK,8,8)
    surface[5:end,:].=H.WATER
    scene=(;landscape=(extent=(-8.,8.,-8.,8.),phase=0.,surface_grid=surface),
           obstacles,low_obstacles=NamedTuple[])
    herd=Deer.build(scene,[(x,0.)],[0];seed=42)
    herd.tick=1
    herd.gaze[1]=0.
    herd.animals.heading[1]=0.
    herd.animals.energy[1]=Deer.BODY.energy_limit
    (;herd,island=(elevation=zeros(size(surface)),))
end

@testset "Local shore evidence and condition" begin
    bank=shore_fixture(-.05)
    wet=shore_fixture(.05)
    wet.herd.gaze[1]=pi
    land_push=Deer.shore_gradient(bank.herd,1,bank.island)
    bank_pull=Deer.shore_gradient(wet.herd,1,wet.island)
    @test land_push[1]≈-Deer.DEER_SHORE.entry
    @test bank_pull[1]≈-Deer.DEER_SHORE.landing
    @test land_push[2]==bank_pull[2]==0.
    bank.herd.animals.energy[1]=20.
    @test Deer.shore_gradient(bank.herd,1,bank.island)[1]<land_push[1]
    for x in (-4.,4.)
        far=shore_fixture(x)
        @test Deer.shore_gradient(far.herd,1,far.island)==(0.,0.)
    end
    # No use of occluded samples or land outside the field of view.
    hidden=shore_fixture(-.7;obstacles=[(x=-.18,z=0.,radius=.2)])
    @test Deer.shore_gradient(hidden.herd,1,hidden.island)==(0.,0.)
    # A corner in front of the deer can be a single water ray.
    corner=shore_fixture(-.7)
    corner.herd.animals.z[1]=-.5
    corner.herd.animals.current_cell[1]=H.cell(corner.herd.world,-.7,-.5)
    corner.herd.world.material[H.cell(corner.herd.world,.3,-.5)]=H.BANK
    @test Deer.shore_gradient(corner.herd,1,corner.island)[1]<0
    corner.herd.gaze[1]=-3pi/4
    @test Deer.shore_gradient(corner.herd,1,corner.island)==(0.,0.)
end

@testset "A strong social cue can still carry the walker into water" begin
    (;herd,island)=shore_fixture(-.05)
    herd.animals.energy[1]=20.
    herd.world.grass.=0.
    herd.world.capacity.=0.
    obs=Deer.observe(herd,1,nothing,1.)
    walk=Deer.plan!(herd,1,obs,.1,0.;island)
    @test walk.state==H.SEARCH && cos(walk.heading)<0
    together=Deer.plan!(herd,1,(;obs...,pull=(1.,0.)),.1,0.;island)
    @test together.state==H.SEARCH && cos(together.heading)>0
    Deer.execute!(herd,1,together,island)
    @test herd.animals.x[1]>0 && iszero(herd.animals.next_sense[1])
end

@testset "Continuous river can end inside the same cell" begin
    scene=(landscape=(extent=(0.,24.,0.,16.),phase=0.),obstacles=NamedTuple[],
           low_obstacles=NamedTuple[])
    herd=Deer.build(scene,[(11.16,6.)],[0];seed=42)
    herd.tick=1
    herd.gaze[1]=pi
    a=herd.animals
    start_cell=a.current_cell[1]
    @test Deer.deer_in_water(herd.world,Deer.position(a,1),nothing)
    @test Deer.shore_gradient(herd,1,nothing)[1]<0
    Deer.execute!(herd,1,(state=H.SEARCH,heading=pi,request=0.,calling=false))
    @test a.current_cell[1]==start_cell
    @test !Deer.deer_in_water(herd.world,Deer.position(a,1),nothing)
    @test a.next_sense[1]==herd.tick+1
end

@testset "Reconsider only after an actual landing, even after restore" begin
    walk(angle)=(state=H.SEARCH,heading=angle,request=0.,calling=false)
    (;herd,island)=shore_fixture(.04)
    Deer.execute!(herd,1,walk(pi),island)
    herd.tick+=1
    @test herd.animals.x[1]<0 && herd.animals.next_sense[1]==herd.tick
    io=IOBuffer()
    serialize(io,herd)
    restored=deserialize(seekstart(io))
    decisions=Int[]
    track(i,args...)=push!(decisions,i)
    old=i->(gradient=false,recheck=false)
    control=deepcopy(herd)
    Deer.step!(control;island,on_choice=track,shore_response=old)
    @test isempty(decisions)
    Deer.step!(restored;island,on_choice=track)
    @test decisions==[1] && control.rng==restored.rng
    # Even another successful step in the same bank cell is not a new event.
    Deer.execute!(herd,1,walk(pi),island)
    herd.tick+=1
    empty!(decisions)
    Deer.step!(herd;island,on_choice=track)
    @test isempty(decisions)
    # A wet forecast shortens the step, but it starts and ends on land.
    probe=shore_fixture(-.15)
    Deer.execute!(probe.herd,1,walk(0.),probe.island)
    @test probe.herd.animals.x[1]≈-.05
    @test iszero(probe.herd.animals.next_sense[1])
    # A failed physical move cannot trigger a landing either.
    stuck=shore_fixture(.04;obstacles=[(x=-.30,z=0.,radius=.04)])
    Deer.execute!(stuck.herd,1,walk(pi),stuck.island)
    @test !stuck.herd.moved[1] && iszero(stuck.herd.animals.next_sense[1])
end
