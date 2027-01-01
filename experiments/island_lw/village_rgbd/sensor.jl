# Sensor lifecycle. A fresh instrument for every warmup and measured run.
const ENABLED=Ref(false)
const MESH=Ref{Cam.Mesh}()
const PLANTS=Ref{Any}()
const CURRENT=Dict{String,NamedTuple}()
const TRACKS=Dict{String,Tracks}()
const PREVIOUS=Dict{String,NTuple{2,Float64}}()
const RESOLUTION=Dict{String,Int}()
const SAMPLES=NamedTuple[]
const SNAPSHOTS=Dict{String,Any}()
const CAMERA_NS=Ref(UInt64(0))
const READ_NS=Ref(UInt64(0))
const FOCUS=Ref(0)
const PIXELS=Ref(0)
const BACKEND=Ref{Any}(nothing)
const ENTRY_SURFACE_ENABLED=Ref{Union{Nothing,Function}}(nothing)
const FOOD_ROUTES=Ref(false)
prepare!(::Nothing,ids,people,yaw,widths)=nothing

function reset!(enabled,backend=nothing)
    ENABLED[]=enabled
    BACKEND[]=backend
    PIXELS[]=0
    for collection in (CURRENT,TRACKS,PREVIOUS,RESOLUTION,SAMPLES,SNAPSHOTS)
        empty!(collection)
    end
    FOCUS[]=0
    CAMERA_NS[]=READ_NS[]=0
    PLANTS[]=nothing
end

function capture!(ids,w,yaw,food,stock,dry,wear,now)
    empty!(CURRENT)
    ENABLED[] || return
    capture_batch!(BACKEND[],ids,w,yaw,food,stock,dry,wear,now)
end

function capture_batch!(backend,ids,w,yaw,food,stock,dry,wear,now)
    start=time_ns()
    if isnothing(PLANTS[])
        PLANTS[]=plant_parts.(food)
    end
    prepare!(backend,ids,w.positions,yaw,RESOLUTION)
    for (index,a) in enumerate(ids)
        p=w.positions[a];heading=yaw[a]
        width=get(RESOLUTION,a,first(WIDTHS))
        PIXELS[]+=width^2
        images=render(MESH[],PLANTS[],stock,w.positions,a,p,heading,width,dry,wear,backend,index)
        tick=time_ns()
        CAMERA_NS[]+=tick-start
        enabled=ENTRY_SURFACE_ENABLED[]
        surface=enabled!==nothing && enabled(a,now) ? approach_surface() : nothing
        obs=decode(images;surface_probe=surface)
        delta=p.-get(PREVIOUS,a,p)
        PREVIOUS[a]=p
        isdefined(Main,:walk_camera!) && Main.walk_camera!(a,now,images,obs,delta,heading)
        isdefined(Main,:acorn_capture!) && Main.acorn_capture!(a,images,obs,delta,heading)
        cues=edibles!(get!(Tracks,TRACKS,a),obs,delta,heading)
        CURRENT[a]=(;obs,cues...,surface)
        t=now÷1_000_000
        if t==0 || (!isempty(cues.visible) && !haskey(SNAPSHOTS,"food_"*a))
            SNAPSHOTS[(t==0 ? "start_" : "food_")*a]=(;a,t,images)
        end
        start=time_ns()
        READ_NS[]+=start-tick
    end
end

function log_view!(a,sec,views,moves,homes,landmarks,rho)
    # Carry the observer's own level into the next exposure, never peek at
    # what a higher-resolution image would have contained.
    RESOLUTION[a]=rho=="fine" ? last(WIDTHS) : first(WIDTHS)
    move=moves[a]
    s=views[a]
    push!(SAMPLES,(;a,sec,food=length(move["visible"]),peers=length(s["peers"]),
        flame=homes[a]!==nothing,marks=length(landmarks[a]["features"]),
        blocked=count(row->!row["clear"],move["energy"]["rows"]),rho))
end

function focus(a,source)
    FOCUS[]+=1
    frame=CURRENT[a]
    view=lateral(frame.obs,source;fine=true)
    surface=get(frame,:surface,nothing)
    surface===nothing || (view["approach_surface"]=surface)
    view
end

# World action resolver. Aim at the visible estimate the actor selected.
# Missing target or wrong aim is a failed action. No stock, true category or
# site number gets fed back to the observation that originated the attempt.
reach(a,p,ref,food)=reach(TRACKS[a],p,ref,food)
function reach(tracks::Tracks,p,ref,food)
    sight=get(tracks.seen,ref,nothing)
    sight===nothing && return 0
    x,z=p.+sight
    best=.95
    found=0
    for (j,f) in enumerate(food)
        miss=hypot(f.x-x,f.z-z)
        if miss<best
            best=miss
            found=j
        end
    end
    found
end
