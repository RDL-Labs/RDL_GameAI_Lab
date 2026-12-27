# The local fixture locates a single batch at a work point. Its material ID,
# water ledger, received heat and firing rules stay on the simulation side.
function clay_drying_scene(materials, station, heater, world, actor, yaw; rho=:coarse, illumination=1.)
    unseen = (;actor, surface=nothing, moisture=nothing, place=nothing)
    id = station.id
    checkbounds(Bool,materials.pieces,id) || return unseen
    id in materials.transport.cargo && return unseen
    materials.transport.piece_sites[id] == station.site || return unseen
    visible_work_point(world,actor,yaw,illumination,station.position) || return unseen
    piece = materials.pieces[id]
    piece.substance == :clay && piece.shape == :lump || return unseen
    # Provisional appearance. No name, recipe, duration or known use.
    cue = Moisture.appearance(Materials.clay_water(piece).fraction,rho)
    lamp = fire_bundle_appearance(heater,world,actor,yaw,illumination)
    (;actor, surface="smooth_gray_lump", moisture=cue, place=lamp == FIRE_GLOW ? DRY_PLACE : nothing)
end

# Give the actor an opportunity to seek a dry appearance. The teacher and
# world concept graph are not involved in either planning or attribution.
function clay_drying_step!(materials,station,heater,world,memory,yaw,loop,limit_s;
                           rho=:coarse,illumination=1.)
    actor = memory["actor"]
    observe() = clay_drying_scene(materials,station,heater,world,actor,yaw;rho,illumination)
    offers = drying_candidates(memory,observe())
    selected = method_choice(loop,offers)
    if selected["action"] == "defer" || !item_can_use_body(world.bodies[actor])
        return (;offers,selected,trial=nothing)
    end
    function expose!(until_s)
        function receive!(source,seconds)
            heat = fire_heat_at(source,station.position)
            Materials.expose!(materials,station.id,seconds;heat)
        end
        advance_fire!(heater,until_s;expose=receive!)
    end
    trial = drying_trial!(memory,selected["plan"],heater.now_s,limit_s,observe,expose!,identity)
    (;offers,selected,trial)
end
