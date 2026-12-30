# World-side observer only. No position or metric is fed to the walkers.
function passage_gap(before,after)
    relative=after.-before
    speed2=sum(abs2,relative)
    t=speed2==0 ? 0. : clamp(-sum(before.*relative)/speed2,0.,1.)
    hypot((before.+t.*relative)...)
end

# positions[1] is the opening frame. A pair-second is one closed swept
# interval intersecting the body diameter, independent of either person's view.
function encounter_metrics(positions,ids,diameter)
    @assert diameter>0 && all(frame->length(frame)==length(ids),positions)
    episodes=NamedTuple[]
    pair_seconds=0
    for i in 1:length(ids), j in i+1:length(ids)
        for t in 1:length(positions)-1
            p,q=positions[t],positions[t+1]
            before,after=p[j].-p[i],q[j].-q[i]
            start_gap=hypot(before...)
            # Include exact endpoints even at a tangent after interpolation.
            closest=min(start_gap,hypot(after...),passage_gap(before,after))
            closest<=diameter || continue
            pair_seconds+=1
            # Consecutive hit seconds are separate if the pair had already
            # parted at their shared boundary.
            if t>1 && start_gap<=diameter
                e=last(episodes)
                episodes[end]=merge(e,(stop=t,closest=min(e.closest,closest)))
            else
                movers=(p[i]!=q[i])+(p[j]!=q[j])
                push!(episodes,(;a=ids[i],b=ids[j],start=t,stop=t,closest,movers,
                    initial_overlap=t==1 && start_gap<=diameter))
            end
        end
    end
    sort!(episodes;by=e->e.start)
    (;pair_seconds,episodes)
end
