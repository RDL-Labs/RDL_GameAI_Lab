# Local trial only. Supply the placement, rain, repeated view and delivery
# to separate cold hearths. No teacher, stock-moving policy or weather hint.
include("branch_weather_outlook_checks.jl")

function shelter_trial()
    (;island,world,district,trees,obstacles,branch,other)=branch_rain_fixture()
    a,b=LW.IDS[1:2]
    spec=(home=LW.ISLAND_DISTRICT.local_home,personal_houses=true,landscape=district,
          obstacles=obstacles,food=[])
    roofs=LW.personal_houses(spec,[a])
    house=only(roofs)
    @test house.owner!=b
    inside=(house.x+.15,house.z+.24)
    outside=(house.x+.85,house.z+.24)
    point=(house.x+.5,house.z+.96)
    observer=(positions=Dict(b=>point),obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius)
                                                for o in obstacles])
    @test LW.under_roof(roofs,inside) && !LW.under_roof(roofs,outside)
    @test !LW.under_roof([],inside)
    @test LW.under_roof([(x=0.,z=0.,height=.5,radius=1.)],(1.,0.))
    cell=LW.island_cell_from_district(district,point)
    @test all(p->LW.island_cell_from_district(district,p)==cell,(inside,outside))
    @test cell!=branch.id
    @test :roof in only(LW.hearth_sources(:overhead_cover)).needs
    @test only(LW.hearth_sources(:rain_blocked)).needs==(:rain,:overhead_cover)
    @test only(LW.hearth_sources(:kept_dry)).needs==(:dry,:rain_blocked)
    surface=WetIsland.SurfaceWetness(WetIsland.island_vegetation(island,world;
        first_day=136,weather_seed=WetIsland.ISLAND_WATER.seed,moving_clouds=true))
    branch_sky!(surface,cell)
    pieces=LW.tree_parts(trees,branch.id,:branch,surface.day)
    place(piece,p)=LW.store_island_branch!(surface,district,trees,piece,p)
    sheltered=place(pieces[1],inside)
    exposed=place(pieces[2],outside)
    stock=[sheltered,exposed]
    @test place(pieces[1],outside)===nothing
    @test !LW.feed_island_branch!(LW.Hearth(0.,0.),trees,pieces[1],surface.day,surface)
    @test all(item->LW.stored_fraction(item,surface)==0,stock)
    view(items=stock;overhead=true,yaw=180.,rho=:fine)=
        LW.stored_branch_view(surface,items,roofs,observer,b,yaw;overhead_visible=overhead,rho)
    sky()=LW.island_weather_view(surface,district,observer,b;sky_visible=true)
    memory=LW.mb_map_state(b)
    watch!(m,frame;weather=sky())=LW.observe_surface_exposure!(m,frame;weather)
    before=view()
    @test length(before.sightings)==2 && all(s->s.moisture==:dry,before.sightings)
    @test all(s->propertynames(s)==(:anchor,:surface,:moisture,:place),before.sightings)
    @test isempty(view(;yaw=0.).sightings) && isempty(view(;rho=:coarse).sightings)
    @test watch!(memory,before)==0
    previous=deepcopy(memory)
    restored=rain_roundtrip(memory)
    yesterday=sky()

    # Swap placements before the rain in a separate copy. With a weaker
    # shower the exposed item is only partly wet, even if listed twice.
    light_day,(now_out,now_in)=rain_roundtrip((surface,stock))
    now_out.position,now_in.position=outside,inside
    receive=LW.storage_weather_observer(light_day,district,roofs,[now_out,now_in,now_out])
    light_rain=branch_sky!(light_day,cell;rain=6.,shade=1.,observe=receive)
    @test 0<now_out.wet_mm==light_day.wet_mm[cell]<WetIsland.SURFACE_WETNESS_MM
    @test now_in.wet_mm==0
    @test now_out.wet_mm≈light_rain.rain-light_rain.demand
    println((;light_rain_mm=light_rain.rain,swapped_open=now_out.wet_mm,swapped_roof=now_in.wet_mm))

    # The weather comes from the placement cell. No extra rain is drawn.
    apply=LW.storage_weather_observer(surface,district,roofs,[stock;exposed])
    rain=branch_sky!(surface,cell;rain=16.,shade=1.,observe=apply)
    @test rain.rain>0 && sky().cue==:precipitation
    @test surface.wet_mm[branch.id]==0
    @test sheltered.wet_mm==0 && exposed.wet_mm==surface.wet_mm[cell]>0
    @test LW.stored_fraction(exposed,surface)==1.
    @test_throws ArgumentError watch!(memory,view();weather=yesterday)
    @test_throws ArgumentError watch!(LW.mb_map_state(a),view())
    @test watch!(deepcopy(memory),view(;overhead=false))==0
    @test watch!(deepcopy(memory),view();weather=nothing)==0
    @test watch!(deepcopy(memory),view(;yaw=0.))==0
    @test watch!(deepcopy(memory),view([exposed,exposed]))==0
    @test watch!(deepcopy(memory),merge(view(),(;day=surface.day+1));
                 weather=merge(sky(),(;day=surface.day+1)))==0
    @test watch!(memory,view(reverse(stock)))==2
    @test watch!(restored,view())==2
    @test watch!(memory,view())==0
    channel=LW.processing_observation_key(LW.SURFACE_EXPOSURE)
    @test memory[channel]["relations"]==restored[channel]["relations"]
    @test length(memory[channel]["records"])==2
    @test !haskey(memory,LW.processing_observation_key(LW.DRY_WORK))
    @test !haskey(memory,LW.processing_observation_key(LW.FIRE_WORK))

    # Other dry branches at the two places can recall the first comparison.
    more=LW.tree_parts(trees,other,:branch,surface.day)
    fresh=[place(more[1],outside),place(more[2],inside)]
    current=view(fresh)
    @test all(s->s.moisture==:dry,current.sightings)
    predict(m,place;weather=sky())=LW.surface_exposure_outlook(m,current,
        only(s for s in current.sightings if s.place==place);weather)
    @test predict(previous,:roof)===predict(previous,:open)===nothing
    @test predict(memory,:roof;weather=nothing)===nothing
    @test predict(memory,:roof)==(observations=1,dry_fraction=1.)
    @test predict(memory,:open)==(observations=1,dry_fraction=0.)
    @test predict(memory,:open;weather=merge(sky(),(;cue=:sunny)))===nothing
    println((;day=surface.day,rain_mm=rain.rain,roof=sheltered.wet_mm,open=exposed.wet_mm,
              observed=[(s.place,s.moisture) for s in view().sightings],
              next_roof=predict(memory,:roof),next_open=predict(memory,:open)))

    # No instant drying if an already wet item is moved under a roof.
    moved=deepcopy(exposed)
    moved.position=inside
    replay=rain_roundtrip(surface)
    apply_again=LW.storage_weather_observer(replay,district,roofs,[moved])
    branch_sky!(replay,cell;rain=16.,shade=1.,observe=apply_again)
    @test LW.stored_fraction(moved,replay)==1.
    @test_throws ArgumentError LW.storage_weather_observer(replay,district,roofs,stock)

    # Test the preserved property against the actual existing starter.
    home=(0.,0.)
    fire_world=LW.world(true)
    for actor in LW.IDS
        fire_world.positions[actor]=home
        fire_world.inventory[actor]=0
    end
    stores=Dict(actor=>0 for actor in LW.IDS)
    kit=(;home,fire_starter_item_id=92,portable_items=[(id=92,kind=6,x=0.,z=.25)],
         item_kinds=[(id=6,label="fire_starter",color="brown")])
    tools=LW.portable_items(kit,fire_world)
    @test LW.item_execute!(tools,nothing,fire_world,stores,home,b,"pick","item_pickup",
                           1_000_000;item_id=92)["status"]=="picked_up"
    function try_ignition(item)
        fire=LW.Hearth(0.,.5;now_s=1)
        @test LW.feed_stored_branch!(fire,item,surface)
        @test !LW.feed_stored_branch!(fire,item,surface)
        @test LW.fire_water(fire).fraction≈LW.stored_fraction(item,surface)
        @test fire.supplied==round(Int,item.piece.size*LW.HEARTH_RULES.wood_per_size)
        LW.ignite!(fire,kit,tools,fire_world,b)
    end
    @test !try_ignition(exposed)
    @test try_ignition(sheltered)
    @test isempty(view().sightings)
end

@testset "Shelter preserves dry material in rain without teaching a movement" begin
    shelter_trial()
end
