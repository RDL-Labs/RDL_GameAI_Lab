# Static comparison only. The actor poses are fixtures, never movement rules.
include("village.jl")

# Isolate the exposure pass from Godot, readback and recognition. Morning
# leaves object colours and depth intact, so reuse that same pair for each
# sky. Restore both inputs outside the timing window after a night exposure.
function exposure_cost(state,pair,p,yaw)
    work=deepcopy(pair)
    times=Float64[]
    for batch in 0:3
        elapsed=0.
        for _ in 1:24
            for side in 1:2
                copyto!(work[side].rgb,pair[side].rgb)
                copyto!(work[side].depth,pair[side].depth)
            end
            elapsed+=@elapsed for side in 1:2
                heading=yaw+(side==1 ? -GroveEye.PANEL.yaw : GroveEye.PANEL.yaw)
                VillageLight.expose(state,work[side],p,heading,GroveEye.PANEL.down,
                    GroveEye.PANEL.hfov,(0,0))
            end
        end
        batch>0 && push!(times,elapsed*1000/24)
    end
    times
end

function scene_lights(base,geometry)
    scene=day_tree_forms(NamedTuple(base.scene))
    world=geometry_with_stems(geometry,scene.food)
    scene=LW.island_village(merge(scene,(village_geometry=world,)),"four_houses")
    land=LW.prepare_ground_lookup(scene.landscape)
    scene=merge(scene,(landscape=land,))
    houses=LW.personal_houses(scene,LW.IDS)
    torches=LW.camp_torches(scene,houses)
    layers=LW.village_obstacle_layers(scene,world)
    shapes=vcat(collect(layers.high),collect(scene.visual_landmarks),
        LW.food_facility_visuals(LW.food_facilities(scene)),LW.personal_house_visuals(houses),torches)
    field=LW.prepare_local_lighting(shapes;enabled=get(scene,:local_lighting,true),
        settings=get(scene,:local_lighting_settings,(;)))
    food=LW.village_food_sites(scene.food,layers.trunks)
    dry=p->!(LW.landscape_material(land,p) in ("water","outside"))
    (;field,torches,scene.home,food,dry)
end

function lighting_views(source,out)
    with_gathering_cameras(source,out) do base,geometry,backend,common
        (;field,torches,home,food,dry)=scene_lights(base,geometry)
        clock=base.clock
        dusk=clock.phase_boundaries_us[3]
        quarter=VillageLight.LUNATION÷4
        exposures=[(1,dusk÷6,:all),(1,dusk÷2,:all),(1,5dusk÷6,:all)]
        for i in 0:3
            for mode in (:all,:hearth,:off)
                mode==:hearth && i!=2 && continue
                push!(exposures,(1+i*quarter,dusk,mode))
            end
        end
        # Same four bodies per scene, no change to memory, movement, or stock.
        cases=((scene="square",actor="npc_a",yaw=114.,positions=((-4.,8.1),(-1.3,5.),(1.1,7.),(1.9,10.5))),
            (scene="edge",actor="npc_b",yaw=100.,positions=((-5.8,1.65),(-11.8,2.2),(-2.,1.5),(0.,10.2))))
        width=last(GroveEye.WIDTHS)
        stock=[f.stock for f in food]
        wear=LW.GroundWear(clock.day_us)
        views=NamedTuple[]
        exposure_ms=NamedTuple[]
        conditions=(;common.source_sha,common.mesh_sha,common.godot,home,torches,cases,
            width,panels=2,hfov=GroveEye.PANEL.hfov,down=GroveEye.PANEL.down,
            emitters=[(;e.position,radius=sqrt(e.radius_squared)) for e in field.emitters],
            fixed="camera poses & exposure times only. No action or memory updates.")
        println(JSON3.write(conditions))
        flush(stdout)
        GroveEye.reset!(true,backend)
        GroveEye.PLANTS[]=GroveEye.plant_parts.(food)
        for test in cases
            (;scene,actor,yaw)=test
            people=Dict(zip(LW.IDS,test.positions))
            for (day,local_us,mode) in exposures
                now=(day-1)*clock.day_us+local_us
                state=VillageLight.sync!(backend,clock,now,field,torches,home;mode)
                phase=state.sky.phase
                GroveEye.prepare!(backend,(actor,),people,Dict(actor=>yaw),Dict(actor=>width))
                pair=GroveEye.render(GroveEye.MESH[],GroveEye.PLANTS[],stock,people,actor,
                    people[actor],yaw,width,dry,wear,backend)
                obs=GroveEye.decode(pair)
                peers=GroveEye.social(obs,actor,now)["peers"]
                cues=GroveEye.edibles!(GroveEye.Tracks(),obs,(0.,0.),yaw)
                # The lesson requires separate ground confirmation of loose nuts.
                sites=filter(c->c["appearance"]!=GroveEye.APP[2],cues.visible)
                row=(;scene,actor,phase,mode,day,sec=local_us÷1_000_000,
                    moon=state.sky.dark ? state.sky.fraction : nothing,
                    shape_lw=GroveEye.PANEL.far*state.sky.unaided,
                    color_lw=VillageLight.DETAIL_RANGE*state.sky.unaided,
                    pixels=sum(count(>(0),i.depth) for i in pair),
                    peers=length(peers),foods=length(sites),torches=length(obs.beacons),
                    camp=GroveEye.camp(obs)!==nothing,
                    marks=length(GroveEye.features(obs,"ob:$now:$actor",false)["features"]),
                    unknown=count(s->s["status"]=="unknown",GroveEye.lateral(obs,"camera")["samples"]),
                    people=[p["ref"] for p in peers],food=[s["appearance"] for s in sites])
                println(row)
                images=map(i->(;rgb=collect(eachrow(i.light_rgb))),pair)
                push!(views,(;row...,images))
                if phase==:east_low
                    for sun in (:east_low,:high,:below_horizon)
                        sample=merge(state,(sky=VillageLight.daylight(sun),))
                        ms=exposure_cost(sample,pair,people[actor],yaw)
                        push!(exposure_ms,(;scene,sun,ms))
                    end
                end
                @assert all(i->all(k->i.depth[k]>0 || i.rgb[k]==0,eachindex(i.depth)),pair)
                if phase==:below_horizon && mode in (:all,:off)
                    side=shoulder_picture(actor,90.,people,Dict(actor=>yaw),stock,dry,wear,backend)
                    @assert side.dark
                    parts=GroveEye.visible_parts(GroveEye.PLANTS[],stock,people,actor)
                    photo=VillageGPU.foot_image!(backend,people[actor],yaw,parts;down=17.,offset=(4,1))
                    @assert photo.dark && all(i->photo.depth[i]>0 || photo.rgb[i]==0,eachindex(photo.depth))
                end
                if phase==:below_horizon && mode==:off
                    @assert !row.camp && row.torches==0
                    # Depth is axial. LW sight range is measured in the ground plane.
                    limit=row.shape_lw
                    for side in 1:2
                        rays=GroveEye.OPTICS[width][side]
                        @assert all(k->pair[side].depth[k]*hypot(rays[k][1],rays[k][3])<=limit+1e-5,
                            eachindex(rays))
                    end
                end
            end
        end
        write(joinpath(out,"light_views.json"),JSON3.write((;conditions,views,exposure_ms)))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    lighting_views(ARGS...)
end
