using JSON3, Test
include("../four_actors.jl")

const LAYOUT_OUTPUTS=joinpath(@__DIR__,"../../../outputs")
layout_point(site)=(site.x,site.z)

function layout_trial(base,geometry)
    scene=LW.island_village(merge(base,(village_geometry=geometry,)),"four_houses")
    houses=LW.personal_houses(scene,LW.IDS)
    spec=merge(scene,(positions=[h.entrance for h in houses],))
    layers=LW.village_obstacle_layers(spec,geometry)
    (;spec,houses,layers)
end

@testset "Four-house layout and exported geometry" begin
    base=NamedTuple(JSON3.read(read(ARGS[1])).scene)
    original=JSON3.read(read(joinpath(LAYOUT_OUTPUTS,"village-obstacles","geometry.json")))
    path=length(ARGS)>1 ? ARGS[2] : joinpath(LAYOUT_OUTPUTS,"village-spacious","geometry.json")
    geometry=JSON3.read(read(path))
    @test original.schema==1 && geometry.schema==2
    baseline=layout_trial(base,original)
    edited=layout_trial(base,geometry)
    layout=geometry.layout
    home=Tuple(base.home)
    position(offset)=home.+Tuple(offset)

    @testset "Same fire, owners and equipment" begin
        @test home==Tuple(edited.spec.home)==(0.,6.)
        @test edited.spec.food===base.food
        @test layout_point.(edited.spec.visual_landmarks)==
            [home,position(layout.workshop),position(layout.statue)]
        @test [h.rest_position for h in edited.houses]==
            [position(getproperty(layout.houses,key)) for key in (:A,:B,:C,:D)]
        for (owner,house) in zip(LW.IDS,edited.houses)
            @test house.owner==house.storage_owner==owner
            heading=home.-house.rest_position
            @test collect(house.entrance.-house.rest_position) ≈
                collect(heading).*house.radius./hypot(heading...)
        end
        previous,disposal=baseline.spec.food_facilities
        station,bin=edited.spec.food_facilities
        delta=position(layout.workshop).-layout_point(baseline.spec.visual_landmarks[2])
        @test collect(layout_point(station)) ≈ collect(layout_point(previous).+delta)
        @test merge(NamedTuple(station),(x=previous.x,z=previous.z))==NamedTuple(previous)
        @test bin==disposal && bin.accepts_waste
        tower=position(layout.tower)
        for obstacles in (edited.spec.obstacles,edited.layers.high)
            @test count(o->layout_point(o)==tower,obstacles)==1
            @test count(o->layout_point(o)==(0.,8.),obstacles)==Int(tower==(0.,8.))
        end
    end

    @testset "Doorway open and rear wall solid in both layouts" begin
        for trial in (baseline,edited)
            world=LW.moving_world(trial.spec)
            circle(o)=LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius)
            high=circle.(trial.layers.high)
            world.obstacles=vcat(high,circle.(trial.layers.low))
            for house in trial.houses
                center=house.rest_position
                through_door=2 .* (house.entrance.-center)
                outside=center.+through_door
                back=center.-through_door
                @test LW.movement_clear(world,center,outside,p->1.)
                @test !LW.movement_clear(world,center,back,p->1.)
                @test !any(o->LW.segment_hit(center,outside,o,0.),high)
                @test any(o->LW.segment_hit(center,back,o,0.),high)
            end
        end
    end

    @testset "Reject invalid plans and stale cylinders" begin
        plan=NamedTuple(layout)
        apply_change(change)=LW.island_village(merge(base,(village_geometry=
            merge(NamedTuple(geometry),(layout=merge(plan,change),)),)),"four_houses")
        overlap=merge(NamedTuple(layout.houses),(D=layout.houses.A,))
        for change in ((schema=0,),(houses=overlap,),(workshop=(NaN,0.),),
                (tower=(0.,),),(statue=(0.,Inf),),(seat2=(true,0.),),
                (tower=(base.landscape.extent[2]+1.,0.),))
            @test_throws ArgumentError apply_change(change)
        end
        for id in ("fire:1","tower:1","workshop:2","statue:1","log:1:1","log:2:6","house:D:24")
            parts=Any[geometry.obstacles...]
            i=only(findall(o->o.id==id,parts))
            parts[i]=merge(NamedTuple(parts[i]),(x=parts[i].x+.1,))
            stale=merge(NamedTuple(geometry),(obstacles=parts,))
            @test_throws ArgumentError LW.village_obstacle_layers(edited.spec,stale)
        end
    end

    @testset "Original input and unedited replay remain unchanged" begin
        @test !hasproperty(base,:personal_house_settings)
        @test layout_point(first(base.obstacles))==(0.,8.)
        @test layout_point(first(base.food_facilities))==(-.8,6.)
        @test baseline.spec.obstacles===base.obstacles
        @test baseline.spec.food_facilities===base.food_facilities
        @test layout_point.(baseline.spec.visual_landmarks)==[home,(-2.2,6.),(-4.2,5.4)]
        @test [h.rest_position for h in baseline.houses]==[(-3.4,8.),(-2.8,3.2),(3.4,7.8),(2.8,3.2)]
        @test LW.personal_houses(LW.island_village(base,"four_houses"),LW.IDS)==baseline.houses
    end
end
