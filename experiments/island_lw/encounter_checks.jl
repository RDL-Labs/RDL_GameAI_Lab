using Test
include("four_actors.jl")

# Stationary instruments in the four-person world. Five LW from camp in the
# four cardinal directions, looking outwards in degrees. Local test only.
const WATCH_POSITIONS=((5.,6.),(0.,11.),(-5.,6.),(0.,1.))
const WATCH_YAWS=Dict(zip(LW.IDS,(90.,0.,-90.,180.)))

function encounter_checks()
    n=64
    land=(n=n,cell=2,extent=[-64,64,-58,70],origin=[888.,128.],seed=1,
        island_n=2048,rule=LW.ISLAND_DISTRICT_RULE,surface=fill(LW.LWGrazing.H.GRASSLAND,n*n))
    rock=LW.RDLMigrationProbe.Circle(10.,6.,.4)
    window=(landscape=land,obstacles=[rock],deer=NamedTuple[])
    camp=LW.island_encounter_camp(window,WATCH_POSITIONS)
    @test length(camp.people.bodies)==length(camp.houses)==length(LW.IDS)==4
    @test all(iszero,values(camp.people.inventory))
    @test_throws ArgumentError LW.island_encounter_camp(window,fill((5.,6.),4))
    @test_throws ArgumentError LW.island_encounter_camp(window,((10.,6.),WATCH_POSITIONS[2:end]...))
    for point in ((5.,6.),(0.,8.),(-4.,2.))
        resident=merge(window,(deer=[(x=point[1],z=point[2])],))
        @test_throws ArgumentError LW.island_encounter_camp(resident,WATCH_POSITIONS)
    end
    # A dead and a live body at the same point. The third is outside the district.
    function scene(x;tick=0,gaze=pi)
        (animals=(x=888. .+ [x,x,70.],z=fill(134.,3)),alive=Bool[false,true,true],
            gaze=fill(Float64(gaze),3),tick=tick)
    end
    see(x;gaze=pi,yaw=90.,light=1.)=LW.island_encounters(camp,scene(x;gaze),
        merge(WATCH_YAWS,Dict("npc_a"=>yaw)),light)
    function visible_pair(frame)
        (!isempty(frame.human_views["npc_a"]),!isempty(frame.deer_views[2]))
    end
    start=see(8.)
    @test visible_pair(start)==(true,true)
    @test only(start.pairs).deer==2
    @test collect(keys(start.deer_views))==[2]
    @test only(start.human_views["npc_a"])["moving"]===nothing
    @test only(start.deer_views[2]).moving===nothing
    @test visible_pair(see(8.;yaw=-90.))==(false,true)
    @test visible_pair(see(8.;gaze=0.))==(true,false)
    @test visible_pair(see(11.))==(false,false) # rock
    @test isempty(see(14.).pairs)
    @test visible_pair(see(14.))==(false,false)
    @test !isnothing(LW.island_person_view(camp,(27.5,6.),pi,(20.,6.),nothing,1.))
    @test isnothing(LW.island_person_view(camp,(28.,6.),pi,(20.,6.),nothing,1.))
    @test !isnothing(LW.island_deer_view(camp,(20.,6.),90.,(28.,6.),nothing,1.))
    @test isnothing(LW.island_deer_view(camp,(20.,6.),90.,(28.1,6.),nothing,1.))
    # Compare an unlit field with camp illumination, use the target's light.
    @test visible_pair(see(7.;light=0.))==(true,true)
    @test visible_pair(see(8.;light=0.))==(false,true)
    @test visible_pair(see(9.5;light=0.))==(false,true)
    @test isnothing(LW.island_person_view(camp,(25.,6.),pi,(20.,6.),(0.,0.),0.))
    @test isnothing(LW.island_deer_view(camp,(20.,6.),90.,(25.,6.),(0.,0.),0.))
    @test !isnothing(LW.island_person_view(camp,(25.,6.),pi,(20.,6.),(0.,0.),1.))
    @test !isnothing(LW.island_deer_view(camp,(20.,6.),90.,(25.,6.),(0.,0.),1.))
    @test isnothing(LW.island_person_view(camp,(0.,7.),pi/2,(0.,11.),(0.,0.),1.))
    @test isnothing(LW.island_deer_view(camp,(0.,11.),180.,(0.,7.),(0.,0.),1.))
    camp.people.positions["npc_a"]=(5.1,6.)
    next=LW.island_encounters(camp,scene(8.1;tick=1),WATCH_YAWS,1.;previous=start.positions)
    human=only(next.human_views["npc_a"])
    animal=only(next.deer_views[2])
    @test human["moving"] && animal.moving && only(next.pairs).visible_motion
    @test human["forward"]≈3. && animal.forward≈3.
    @test human["appearance"]=="long_legged_four_footed_body" && human["height"]==.12
    @test animal.appearance=="upright_two_legged_body"
    @test Set(keys(human))==Set(String.(keys(animal)))==
        Set(["forward","right","distance","moving","height","appearance"])
    after=LW.island_encounters(camp,scene(8.1;tick=2),WATCH_YAWS,1.;previous=next.positions)
    @test !only(after.human_views["npc_a"])["moving"] && !only(after.deer_views[2]).moving
    missed=LW.island_encounters(camp,scene(8.1;tick=3),WATCH_YAWS,1.;previous=next.positions)
    @test isnothing(only(missed.human_views["npc_a"])["moving"])
end

if abspath(PROGRAM_FILE)==@__FILE__
    @testset "Eastern camp and reciprocal sight" encounter_checks()
end
