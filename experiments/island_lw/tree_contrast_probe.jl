# Optional local replay using the trusted 401st-day four-person island save.
# Keep the entire eastern district in view, and vary the calendar only.
include("life_continue.jl")

function tree_contrast_probe(dir)
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    joined=deserialize(joinpath(dir,"joined-401.jls"))
    LW.island_life_check_resume(joined,input,Deer)
    scene=input.scene
    climate=joined.saved.run.trial.island_run.pasture.map.climate
    resources=LW.scene_tree_resources(scene,scene.tree_visual_seed)
    houses=LW.personal_houses(scene,LW.IDS)
    visuals=vcat(collect(scene.obstacles),collect(scene.visual_landmarks),
        LW.food_facility_visuals(LW.food_facilities(scene)),LW.personal_house_visuals(houses),
        LW.camp_torches(scene,houses))
    # Arrange the observer, not the trees. These trunks already exist in the
    # district. Put both bearings on rays of the ordinary 15-degree fan.
    left=(-25.,21.)
    right=(-19.,25.)
    dx,dz=right.-left
    midpoint=(left.+right)./2
    actor=first(LW.IDS)
    for separation in (60,30,15)
        pos=midpoint.+(dz,-dx)./(2tand(separation/2))
        bearings=(-15cld(separation,30),15fld(separation,30))
        yaw=atand(-dz,dx)-sum(bearings)/2
        @test LW.district_dry(scene.landscape,pos...,LW.HUMAN_COLLISION_RADIUS)
        @test all(o->hypot(o.x-pos[1],o.z-pos[2])>o.radius+LW.HUMAN_COLLISION_RADIUS,scene.obstacles)
        previous=nothing
        memories=Dict(rho=>LW.mb_map_state(actor) for rho in ("fine","coarse"))
        for day in 1:Deer.ISLAND_YEAR.days
            objects=LW.prepare_landmark_objects(visuals,resources;tree_season=(;day,climate))
            function observe(rho)
                obs=LW.landmark_fan(objects,pos,yaw,"ob:$day:$actor";rho,all_colors=true)
                memory=memories[rho]
                LW.mb_observe!(memory,obs,day)
                frame=memory["current"]
                node=frame===nothing ? nothing : only(values(memory["nodes"]))
                map(bearings) do bearing
                    f=only(f for f in obs["features"] if sum(f["azimuth"])/2==bearing)
                    # A scene needs an unambiguous landmark. Seeing a tree
                    # does not imply that an MB scene was admitted.
                    if node!==nothing
                        angle=round(Int,LW.wrap_angle(bearing-frame.anchor)/15)
                        slot=string(f["color"],"/",f["range_band"],"/",angle)
                        @test node["tree_views"][slot].crown==f["tree_view"].crown
                        @test node["tree_foliage"][slot]==f["foliage"]
                    end
                    (;range=round(f["distance"];digits=2),crown=f["tree_view"].crown,
                        foliage=f["foliage"],anchor=frame===nothing ? nothing : frame.signature)
                end
            end
            views=(fine=observe("fine"),coarse=observe("coarse"))
            @test all(pair->pair[1].crown=="tapered" && pair[2].crown=="spreading",views)
            @test all(pair->pair[1].foliage.density=="full",views)
            if views!=previous
                println(JSON3.write((;separation,day,views)))
                previous=views
            end
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    @testset "Eastern island tree pair" begin
        tree_contrast_probe(only(ARGS))
    end
end
