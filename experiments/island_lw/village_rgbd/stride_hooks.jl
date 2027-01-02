# Live four-house RGB-D driver. The runner installs physical stems before
# the outing. No replay time, watched actor or scripted movement is needed.
include("stride_field.jl")

mutable struct VillageStrideState
    enabled::Bool
    maps::Int
    fine::Int
    looks::Int
    changed::Int
    side_ns::UInt64
    views::Dict{String,NamedTuple}
end
const VILLAGE_STRIDE=Ref{VillageStrideState}()
function reset_village_stride!(enabled=true)
    VILLAGE_STRIDE[]=VillageStrideState(enabled,0,0,0,0,0,Dict{String,NamedTuple}())
    nothing
end
reset_village_stride!(false)

function village_stride_report()
    s=VILLAGE_STRIDE[]
    (;maps=s.maps,fine=s.fine,looks=s.looks,changed=s.changed,side_seconds=s.side_ns*1e-9)
end

# One map per effective front view. Keep the camera context local to the
# instrument; neither the actor's map nor its MB stores world references.
function village_stride_view!(actor,ground,source,profile,positions,yaw,stock,dry,wear;boxes)
    s=VILLAGE_STRIDE[]
    front=stride_front(VillageEyes.CURRENT[actor].obs,source,profile)
    model=stride_map(ground,front,profile;boxes)
    s.maps+=1
    s.fine+=Int(profile=="fine")
    s.views[actor]=(;model,ground,positions,yaw,stock,dry,wear)
    front,model
end

function village_recheck_stride!(actor,front,model,angle,span,clearance,initial)
    s=VILLAGE_STRIDE[]
    view=get(s.views,actor,nothing)
    (view===nothing || view.model!==model) && return initial
    function side(turn)
        start=time_ns()
        obs=shoulder_picture(actor,turn,view.positions,view.yaw,view.stock,
            view.dry,view.wear,VillageEyes.BACKEND[])
        s.side_ns+=time_ns()-start
        s.looks+=1
        obs
    end
    # Reuse the front ground and rays. Side images never call capture!,
    # food tracking, social perception, odometry or structure learning.
    observation=observed_stride(side,front,view.ground,model,angle,span,clearance,initial)
    s.changed+=Int(observation.choice.angle!=initial.angle)
    observation.choice
end

function install_stride_probe!(swap,source)
    anchor="                    structure=effective==\"off\" ? local_structures(view,lateral_views[a])"
    swap(anchor,"""                    if rgbd_on && Main.VILLAGE_STRIDE[].enabled && effective!="off"
                        lateral_views[a],structure=Main.village_stride_view!(a,view,lateral_views[a]["source"],
                            effective,w.positions,yaw,stock,dry,wear;boxes=get(spec,:rho_box_boundaries,false))
                    else
$anchor""")
    anchor="                    update_structures!(ground_models[a][\"structures\"],structure,receipt)"
    swap(anchor,"                    end\n"*anchor)
    install_stride_descent!(source,
        "Main.VillageEyes.ENABLED[] && Main.VILLAGE_STRIDE[].enabled && haskey(map,\"opening_body_radius\")",
        "village_recheck_stride!")
end
