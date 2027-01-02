# Four-house RGB-D only. All policy inputs below are actor-relative samples.
# A low-resolution sky/ground pixel is never a measurement of the width
# of a passage on its own. The ordinary LW rho field prices both flanks.
function stride_front(obs,source,profile)
    VillageEyes.lateral(obs,source;fine=profile=="fine")
end

function stride_map(ground,fan,profile;boxes=false)
    model=LW.rho_map(ground,fan,profile;boxes)
    model["opening_body_radius"]=LW.HUMAN_COLLISION_RADIUS
    model
end

# Install only into a disposable LW copy. Both the prefix replay and the
# integrated village refine the selected direction before physical checks
# and peer steering. The action and its parent remain the driver's choice.
function install_stride_descent!(source,gate,handler)
    path=joinpath(source,"decision/local_descent.jl")
    original=read(path,String)
    needle="    p=w.positions[a];sn,cs=sincosd(yaw[a]+v.angle)"
    @assert length(findall(needle,original))==1
    write(path,replace(original,needle=>"""
    if use_rho && $gate
        v=Main.$handler(a,obstacles,map,angle,span,clearance,v)
    end
$needle"""))
end

# The footprint of the proposed step may reach beyond either edge of
# the current half-space. Look before applying a correction into that area.
function shoulder_turn(heading,span)
    span>0 || return 0.
    bearing=rem(heading,360,RoundNearest)
    extent=asind(min(1.,LW.HUMAN_COLLISION_RADIUS/span))
    abs(bearing)+extent>90 ? copysign(90.,bearing) : 0.
end

# Preserve every frontal ray, including unknowns, and splice in just the
# newly exposed interval in the same coordinates. No old pose is reused.
function extended_stride_map(ground,front,side_obs,turn,profile;boxes=false)
    turn in (-90.,90.) || throw(ArgumentError("expected a side exposure"))
    extra=stride_front(side_obs,front["source"],profile)
    beyond=[merge(ray,LW.D("angle"=>ray["angle"]+turn)) for ray in extra["samples"] if ray["angle"]*turn>0]
    forward=front["samples"]
    fan=copy(front)
    fan["samples"]=turn<0 ? vcat(beyond,forward) : vcat(forward,beyond)
    stride_map(ground,fan,profile;boxes)
end

# An additional observation can revise the terrain estimate once, before
# resolving the physical stride. Keep the original goal axis and step.
# Re-evaluate the same field; never sum the old and new repulsion.
function observed_stride(sense,front,ground,model,angle,span,clearance,initial)
    turn=shoulder_turn(initial.angle,span)
    iszero(turn) && (turn=shoulder_turn(angle,span))
    iszero(turn) && return (;turn,model,choice=initial)
    side=sense(turn)
    revised=extended_stride_map(ground,front,side,turn,model["rho"];
        boxes=model["boundary_representation"]=="observed_group_boxes")
    choice=LW.rho_descent(angle,revised;span,clearance)
    (;turn,model=revised,choice)
end

# Sensor boundary. Only an RGB-D observation goes back to the evaluator.
# No second odometry update, social observation, food tracking or learning.
function shoulder_picture(a,turn,positions,yaw,stock,dry,wear,backend)
    bearing=yaw[a]+turn
    width=last(VillageEyes.WIDTHS)
    VillageEyes.prepare!(backend,(a,),positions,Dict(a=>bearing),Dict(a=>width))
    images=VillageEyes.render(VillageEyes.MESH[],VillageEyes.PLANTS[],stock,positions,a,
        positions[a],bearing,width,dry,wear,backend)
    VillageEyes.decode(images)
end

# World boundary. The mesh export covers just part of the district.
# Keep its existing trunks (including any extra mesh thickness). Add the
# bare stems of *all* other trees, independent of the current crop.
function geometry_with_stems(geometry,sites)
    parts=Any[geometry.obstacles...]
    present=Set((part.x,part.z) for part in parts if get(part,:forage,false))
    for (index,site) in enumerate(sites)
        key=(site.x,site.z)
        key in present && continue
        plant=VillageEyes.plant_parts(site)
        stems=filter(b->b.color==VillageEyes.STEM_COLOR,plant.bare)
        isempty(stems) && continue
        # The first ball is the base. A thicker fork above the head must
        # not silently close a gap at walking height.
        radius=Float64(first(stems).radius)
        height=maximum(b->Float64(b.y+b.radius),stems)
        push!(parts,(;id="tree:camera:$index",kind="tree",site.x,site.z,radius,height,solid=true,forage=true))
        push!(present,key)
    end
    merge(NamedTuple(geometry),(;obstacles=parts))
end
