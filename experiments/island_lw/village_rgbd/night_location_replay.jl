# Paired perceptual control: same self-motion and decoded eye fragments.
# No actions are replayed. Preserve the first three error columns and the
# position_h review for existing recorded-views.json readers.
include("night_return.jl")

const LOCATION_REPLAY_MODES=("position","continuity","position_h","binding_h")

function check_replayed_location(observer,row)
    pic=row.picture
    @assert observer.motion["known"]==(pic.estimate!==nothing)
    @assert pic.estimate===nothing || abs(location_origin(observer.motion)-complex(pic.estimate...))<1e-8
    @assert abs(observer.motion["uncertainty"]-pic.width)<1e-8
    observer.beliefs===nothing && return
    review=observer.beliefs.review
    @assert (review.id,review.event)==(row.location.id,row.location.event)
    @assert abs(review.H-row.location.H)<1e-8
    if hasproperty(review,:effective)
        @assert abs(review.effective-row.location.effective)<1e-8
    end
end

# The 5 LW reporting bin is shared with night_position_report.cjs.
function location_error_summary(samples)
    errors=sort!(Float64[e for e in samples if e!==nothing])
    n=length(errors)
    n==0 && return (;valid=0,mean=nothing,median=nothing,max=nothing,over5=0)
    median_error=(errors[cld(n,2)]+errors[fld(n,2)+1])/2
    (;valid=n,mean=sum(errors)/n,median=median_error,max=last(errors),over5=count(>(5),errors))
end

function location_replay(folder)
    record=JSON3.read(read(joinpath(folder,"new-1.json"),String))
    trace=JSON3.read(read(joinpath(folder,"position-trace.json"),String))
    @assert trace.mode==record.conditions.recall && record.conditions.day==1
    original=only(findall(==(trace.mode),LOCATION_REPLAY_MODES))
    index=only(findall(==(trace.actor),record.conditions.actors))
    nights=[f for f in record.night if f.actor==trace.actor]
    @assert length(nights)==length(trace.rows)==length(record.trial)==record.conditions.seconds
    anchors=[HomeAnchor(a.rgb,complex(a.point...),a.binding) for a in first(trace.rows).anchors]
    observers=map(mode->HomeObserver(anchors,mode),LOCATION_REPLAY_MODES)
    previous=nothing
    frames=NamedTuple[]
    for (i,row) in enumerate(trace.rows)
        night=nights[i]
        @assert row.sec==night.sec==record.trial[i].sec==i-1 && night.moon==0
        # These traces log hearth visibility but not the direct measurement.
        # Never reconstruct it from the saved estimate or the true position.
        (night.hearth || !night.observed) && break
        pic=row.picture
        @assert pic.heading==record.trial[i].gaze[index].yaw
        parts=[HomeFragment(p.rgb,complex(p.point...),p.bearing) for p in pic.parts]
        position=Tuple(record.trial[i].positions[index])
        dx,dz=position.-something(previous,position)
        previous=position
        for observer in observers
            turn=home_advance!(observer,night.local_us,(dx,dz),pic.heading)
            home_estimate!(observer,parts,nothing,turn)
        end
        check_replayed_location(observers[original],row)
        # Only this post-hoc evaluation reads the real center.
        latent=map(observers) do observer
            observer.motion["known"] || return nothing
            inferred=location_origin(observer.motion)*cispi(-pic.heading/180)
            abs(complex(position...)+inferred-complex(record.conditions.home...))
        end
        binding_review=observers[4].beliefs.review
        binding_latent_error=latent[4]
        errors=(latent[1:3]...,binding_review.effective>0 ? binding_latent_error : nothing)
        push!(frames,(;sec=row.sec,errors,review=observers[3].beliefs.review,
            binding_review,binding_latent_error))
    end
    stop=length(frames)==length(nights) ? "end" : nights[length(frames)+1].hearth ? "hearth" : "unobserved"
    println((;trace.actor,trace.mode,verified=length(frames),stop))
    common=filter(f->all(!isnothing,f.errors),frames)
    for (i,label) in enumerate(LOCATION_REPLAY_MODES)
        stats=location_error_summary(f.errors[i] for f in frames)
        # A retained but inactive estimate is neither correct nor unknown.
        retained=label=="binding_h" ? location_error_summary(f.binding_latent_error for f in frames) : stats
        known=retained.valid
        println((;label,known,unknown=length(frames)-known,inactive=known-stats.valid,stats...,
            common_valid=length(common),common_over5=count(f->f.errors[i]>5,common)))
        known==stats.valid || println((;label,including_inactive=retained))
    end
    frames
end

if abspath(PROGRAM_FILE)==@__FILE__
    recorded_views=location_replay(ARGS[1])
    length(ARGS)>1 && write(ARGS[2],JSON3.write(recorded_views))
end
