# Paired perceptual control: B's original new-moon trace, before any
# direct hearth sighting. The original and both counterfactuals receive
# the same self-motion and decoded eye fragments. No actions are replayed.
include("night_return.jl")

function location_replay(folder)
    record=JSON3.read(read(joinpath(folder,"new-1.json"),String))
    trace=JSON3.read(read(joinpath(folder,"position-trace.json"),String))
    @assert trace.mode=="position" && record.conditions.day==1
    index=only(findall(==(trace.actor),record.conditions.actors))
    @assert !any(f->f.actor==trace.actor && f.hearth,record.night)
    anchors=[HomeAnchor(a.rgb,complex(a.point...),a.binding) for a in first(trace.rows).anchors]
    observers=(HomeObserver(anchors,"position"),HomeObserver(anchors,"continuity"),
               HomeObserver(anchors,"position_h"))
    previous=nothing
    frames=NamedTuple[]
    for (i,row) in enumerate(trace.rows)
        @assert row.sec==i-1
        pic=row.picture
        parts=[HomeFragment(p.rgb,complex(p.point...),p.bearing) for p in pic.parts]
        position=Tuple(record.trial[i].positions[index])
        dx,dz=position.-something(previous,position)
        previous=position
        now=row.sec*1_000_000
        estimates=map(enumerate(observers)) do (j,observer)
            turn=home_advance!(observer,now,(dx,dz),pic.heading)
            home_estimate!(observer,parts,nothing,turn)
            if j==1
                @assert observer.motion["known"]==(pic.estimate!==nothing)
                @assert pic.estimate===nothing || abs(location_origin(observer.motion)-complex(pic.estimate...))<1e-8
            end
            # Only the post-hoc evaluation below reads the real center.
            observer.motion["known"] || return nothing
            inferred=location_origin(observer.motion)*cispi(-pic.heading/180)
            error=abs(complex(position...)+inferred-complex(record.conditions.home...))
            error
        end
        push!(frames,(;sec=row.sec,errors=estimates,review=observers[3].beliefs.review))
    end
    for (i,label) in enumerate(("position","continuity","position_h"))
        errors=sort(Float64[f.errors[i] for f in frames if f.errors[i]!==nothing])
        n=length(errors)
        median_error=(errors[cld(n,2)]+errors[fld(n,2)+1])/2
        println((;label,known=n,mean=sum(errors)/n,
            median=median_error,max=maximum(errors),over5=count(>(5),errors)))
    end
    frames
end

if abspath(PROGRAM_FILE)==@__FILE__
    recorded_views=location_replay(ARGS[1])
    length(ARGS)>1 && write(ARGS[2],JSON3.write(recorded_views))
end
