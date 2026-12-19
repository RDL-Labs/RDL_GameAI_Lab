# World-side silhouettes, in LW units. Provisional heights, independent of
# age and species knowledge. Never use the rabbit visual adapter for deer.
const ISLAND_SILHOUETTES=(
    deer=(height=.12,appearance="long_legged_four_footed_body"),
    person=(height=.17,appearance="upright_two_legged_body"))

"""Place a detached human contact world on a completed island window.

The tower and saved solids cast the same sight shadows in both directions.
Houses are open shelters. No new terrain, food, threat stimulus or herd state.
"""
function island_encounter_camp(window,positions)
    length(positions)==length(IDS) || throw(ArgumentError("one position per participant"))
    land=window.landscape
    obstacles=district_obstacles(land,window;origin=(0.,0.))
    (;facilities,fire)=district_camp_features()
    spec=(;landscape=land,home=collect(ISLAND_DISTRICT.local_home),obstacles,positions,
        hearing=true,personal_houses=true,food_facilities=facilities,
        food=NamedTuple[],visual_landmarks=[fire])
    houses=personal_houses(spec,IDS)
    torches=camp_torches(spec,houses)
    fixtures=vcat([fire],food_facility_visuals(food_facilities(spec)),personal_house_visuals(houses),torches)
    # Local overlay only. Reject a bad join instead of displacing a resident.
    deer_margin=LWGrazing.H.WILDLIFE_BOUNDARY.body_margin
    for object in (first(obstacles),fixtures...)
        district_free(land,window.obstacles,window.deer,object.x,object.z,
            object.radius+deer_margin,object.radius) || throw(ArgumentError("occupied camp site"))
    end
    people=moving_world(spec)
    placed=NamedTuple[]
    for actor in IDS
        people.inventory[actor]=0 # Drop ContactWorld's standalone trial supplies.
        x,z=people.positions[actor]
        radius=HUMAN_COLLISION_RADIUS
        district_free(land,obstacles,window.deer,x,z,radius+deer_margin,radius) &&
            district_free(land,fixtures,placed,x,z,2radius,radius) ||
            throw(ArgumentError("occupied participant position: $actor"))
        push!(placed,(;x,z))
    end
    lighting=prepare_local_lighting(vcat(obstacles,fixtures))
    # The grazing module has its own Circle type. Convert once per camp.
    deer_scene=(obstacles=[LWGrazing.H.RDLMigrationProbe.Circle(o.x,o.z,o.radius)
        for o in people.obstacles],)
    (;land,people,deer_scene,lighting,houses,torches,facilities,fire,tower=first(obstacles))
end

# The deer disturbance path labels a visible stimulus as danger. Use only its
# visual geometry here. Gaze is radians from +x, human yaw is degrees from +z.
function island_person_view(camp,origin,gaze,target,displacement,illumination)
    deer=LWGrazing.DeerHerd
    sight=local_visual_range(camp.lighting,target,illumination,deer.SENSE.disturbance_range;species=:rabbit)
    deer.visible(camp.deer_scene,origin,gaze,target,sight) || return nothing
    dx,dz=target.-origin
    s,c=sincos(gaze)
    moving=isnothing(displacement) ? nothing : !iszero(hypot(displacement...))
    (;ISLAND_SILHOUETTES.person...,forward=dx*c+dz*s,right=dx*s-dz*c,distance=hypot(dx,dz),moving)
end

function island_deer_view(camp,origin,yaw,target,displacement,illumination)
    vx,vz=something(displacement,(0.,0.))
    object=(;ISLAND_SILHOUETTES.deer...,x=target[1],z=target[2],vx,vz)
    features=wildlife_view(origin,yaw,(object,);occluders=camp.people.obstacles,
        illumination,lighting=camp.lighting)
    isempty(features) && return nothing
    feature=only(features)
    isnothing(displacement) && (feature["moving"]=nothing)
    feature
end

"""Read both directions before the same island tick. Supply only the preceding
frame's positions for motion. IDs key the receiver, never the body it sees.
The positions and pair records are for the world/diagnostics only.
"""
function island_encounters(camp,herd,yaws,illumination;previous=nothing)
    district=district_deer(camp.land,herd.animals,herd.alive)
    positions=(tick=herd.tick,people=copy(camp.people.positions),
        deer=Dict(d.id=>(d.x,d.z) for d in district))
    consecutive=previous!==nothing && previous.tick+1==herd.tick
    human_views=Dict(actor=>D[] for actor in IDS)
    deer_views=Dict(d.id=>NamedTuple[] for d in district)
    pairs=NamedTuple[]
    radius=max(TASK_ATTENTION.motion_range,LWGrazing.DeerHerd.SENSE.disturbance_range)
    for actor in IDS
        person=positions.people[actor]
        human_delta=consecutive ? person.-previous.people[actor] : nothing
        for d in district
            point=positions.deer[d.id]
            gap=hypot((point.-person)...)
            gap<=radius || continue
            deer_delta=consecutive && haskey(previous.deer,d.id) ? point.-previous.deer[d.id] : nothing
            animal_view=island_deer_view(camp,person,yaws[actor],point,deer_delta,illumination)
            person_view=island_person_view(camp,point,herd.gaze[d.id],person,human_delta,illumination)
            animal_view===nothing || push!(human_views[actor],animal_view)
            person_view===nothing || push!(deer_views[d.id],person_view)
            push!(pairs,(;actor,deer=d.id,gap,human_sees=animal_view!==nothing,
                deer_sees=person_view!==nothing,
                visible_motion=animal_view!==nothing && animal_view["moving"]===true))
        end
    end
    (;human_views,deer_views,positions,pairs)
end
