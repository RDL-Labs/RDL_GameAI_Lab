include("../../perception/load.jl")

# Provisional world illumination, not an action rule or measured photometry.
# Distances are world units. Radius = min(max_radius, radius_scale*sqrt(intensity)):
# a camp torch (0.04) reaches 4 units, a large fire (16) is capped at 12.
# Each light falls as (1-distance^2/radius^2)^2; use the strongest visible light,
# not an unbounded sum. scene.local_lighting=false disables the prepared field.
# Current geometry is static: rebuild after moving lights/occluders. This field
# belongs to sensory adapters and must never be stored as the actor's knowledge.
const LOCAL_LIGHTING_RULE=(radius_scale=20.,max_radius=12.,occluder_height=1.)

struct LocalLightEmitter
    position::NTuple{2,Float64}
    radius_squared::Float64
    object_index::Int
end
struct LocalLightOccluder{C}
    circle::C
    object_index::Int
end
struct LocalLightingField{C}
    emitters::Vector{LocalLightEmitter}
    occluders::Vector{LocalLightOccluder{C}}
    by_light::Vector{Vector{LocalLightOccluder{C}}}
end

# Every tested segment ends inside the light's disc. Keep circles touching
# that disc (including circles centred outside it), in the original order.
# Pad tangencies as in district_cover!. Distant beacon sight is independent.
function LocalLightingField(emitters::Vector{LocalLightEmitter},occluders::Vector{LocalLightOccluder{C}}) where C
    by_light=map(emitters) do emitter
        radius=sqrt(emitter.radius_squared)
        x,z=emitter.position
        nearby=similar(occluders,0)
        for o in occluders
            o.object_index==emitter.object_index && continue
            c=o.circle
            reach=(radius+c.radius)*(1+sqrt(eps(Float64)))
            hypot(c.x-x,c.z-z)<=reach && push!(nearby,o)
        end
        nearby
    end
    LocalLightingField(emitters,occluders,by_light)
end

function prepare_local_lighting(objects;enabled=true,settings=(;))
    enabled isa Bool || throw(ArgumentError("local lighting enabled must be Bool"))
    enabled || return nothing
    defaults=LOCAL_LIGHTING_RULE
    parameters=NamedTuple{keys(defaults)}(Tuple(Float64(get(settings,k,getproperty(defaults,k))) for k in keys(defaults)))
    all(v->isfinite(v) && v>0,values(parameters)) || throw(ArgumentError("invalid local lighting parameters"))
    emitters=LocalLightEmitter[];occluders=LocalLightOccluder{RDLMigrationProbe.Circle}[]
    for (object_index,object) in enumerate(objects)
        intensity=Float64(get(object,:light_source,0.))
        isfinite(intensity) && intensity>=0 || throw(ArgumentError("invalid local light intensity"))
        x,z,radius,height=Float64(object.x),Float64(object.z),Float64(object.radius),Float64(object.height)
        all(isfinite,(x,z,radius,height)) && radius>=0 || throw(ArgumentError("invalid local light geometry"))
        if intensity>0
            light_radius=min(parameters.max_radius,parameters.radius_scale*sqrt(intensity))
            push!(emitters,LocalLightEmitter((x,z),light_radius^2,object_index))
        end
        # Non-solid flames do not cast opaque shadows. Non-emitting visual
        # shapes retain the existing tall-shape occlusion convention; these are
        # 2-D shadows, not volumetric light, roofs, reflections or translucency.
        if height>=parameters.occluder_height && (get(object,:solid,true) || intensity==0)
            push!(occluders,LocalLightOccluder(RDLMigrationProbe.Circle(x,z,radius),object_index))
        end
    end
    isempty(emitters) ? nothing : LocalLightingField(emitters,occluders)
end

@inline function local_illumination(::Nothing,point,ambient)
    isfinite(ambient) && 0<=ambient<=1 || throw(ArgumentError("illumination must be in [0,1]"))
    Float64(ambient)
end

function local_illumination(field::LocalLightingField,point,ambient)
    isfinite(ambient) && 0<=ambient<=1 || throw(ArgumentError("illumination must be in [0,1]"))
    ambient==1 && return 1.
    x,z=Float64(point[1]),Float64(point[2])
    isfinite(x) && isfinite(z) || throw(ArgumentError("invalid illumination point"))
    brightest=Float64(ambient)
    for (i,emitter) in enumerate(field.emitters)
        dx,dz=x-emitter.position[1],z-emitter.position[2]
        distance_squared=dx*dx+dz*dz
        distance_squared<emitter.radius_squared || continue
        contribution=(1-distance_squared/emitter.radius_squared)^2
        contribution>brightest || continue
        distance=sqrt(distance_squared)
        blocked=false
        if distance>0
            direction=(dx/distance,dz/distance)
            # A ray ending on the target surface illuminates it. A closer
            # intersection (including the target's near side) casts a shadow.
            tolerance=64eps(max(1.,distance,abs(x),abs(z),abs(emitter.position[1]),abs(emitter.position[2])))
            for occluder in field.by_light[i]
                hit=RDLMigrationProbe.ray_hit(emitter.position,direction,occluder.circle)
                if hit!==nothing && hit<distance-tolerance
                    blocked=true;break
                end
            end
        end
        blocked && continue
        brightest=contribution
        brightest==1 && break
    end
    brightest
end

@inline local_visual_range(field,point,ambient,daylight_range;species=:human)=
    daylight_range*AmbientVision.range_factor(species,local_illumination(field,point,ambient))
