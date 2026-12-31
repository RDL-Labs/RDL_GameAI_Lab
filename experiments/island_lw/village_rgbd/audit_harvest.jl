# Inspect the raised-canopy replay without providing any extra cues to LW.
# The pickup gate and the later world-side checks are separate.
const harvest_frames = NamedTuple[]
const harvest_targets = Dict{Int,Any}()
audit_target!(sec,target) = (harvest_targets[sec] = target===nothing ? nothing :
    (;ref=target["ref"],distance=target["distance"]))

function audit_harvest!(sec,w,a,food,stock,returning,approaching,targets,plan,
                        heading,width,dry,wear,map_state,capacity_mode)
    p=w.positions[a]
    nearby=NamedTuple[]
    for (j,f) in enumerate(food)
        q=LW.food_point(f)
        distance=hypot(q[1]-p[1],q[2]-p[2])
        distance<=1.25 && !LW.fishing_site(f) || continue
        clear=LW.food_segment_clear(p,q,f,w.obstacles)
        push!(nearby,(;site=j-1,q,distance,stock=stock[j],clear))
    end
    visible=map(C_EYES.CURRENT[a].visible) do cue
        ref=cue["ref"]
        xy=p.+C_EYES.TRACKS[a].seen[ref]
        # Counterfactual binding only. World indices in the report are zero-based.
        j=C_EYES.reach(a,p,ref,food)
        (;ref,appearance=cue["appearance"],distance=cue["distance"],xy,
            site=j==0 ? nothing : j-1)
    end
    # Render the same pose on the CPU. Remove only a reachable crop in a copy,
    # leaving the trunk and other food in place. Never call the track updater.
    target=get(harvest_targets,sec,nothing)
    removed=NamedTuple[]
    if target!==nothing && any(n->n.stock>0 && n.clear,nearby)
        decode(counts)=C_EYES.decode(C_EYES.render(C_EYES.MESH[],C_EYES.PLANTS[],
            counts,w.positions,a,p,heading,width,dry,wear))
        ref=target.ref
        sn,cs=sincosd(heading)
        x,z=C_EYES.TRACKS[a].seen[ref]
        function nearest_gap(obs)
            minimum((hypot(c.r*cs+c.f*sn-x,c.f*cs-c.r*sn-z)
                for c in obs.clusters if c.kind<=4);init=Inf)
        end
        @assert nearest_gap(decode(stock))<1e-6
        for n in nearby
            n.stock>0 && n.clear || continue
            counts=copy(stock)
            counts[n.site+1]=0
            gap=nearest_gap(decode(counts))
            push!(removed,(site=n.site,gap=isfinite(gap) ? gap : nothing))
        end
    end
    daily=get(map_state,"daily_plan",nothing)
    active=daily===nothing ? nothing : get(daily,"active",nothing)
    decision=daily===nothing || isempty(daily["decisions"]) ? nothing : last(daily["decisions"])
    review=decision===nothing ? nothing : Dict(k=>get(decision,k,nothing) for k in
        ("us","review_reason","stage","return_probability","H","forecast_seconds"))
    push!(harvest_frames,(;sec,p,width,nearby,visible,returning,approaching,removed,capacity_mode,
        review,choice=active===nothing ? nothing : active["choice"],
        selected=[t["ref"] for t in targets],gate=haskey(harvest_targets,sec),
        target,action=get(plan,"action",nothing),
        method=get(plan,"method",nothing)))
    nothing
end

include("raised_passage.jl")

if abspath(PROGRAM_FILE)==@__FILE__
    raised_passage(ARGS...)
    @assert [f.sec for f in harvest_frames]==collect(C_STOP:last(C_WINDOW))
    write(joinpath(ARGS[4],"harvest.json"),JSON3.write(harvest_frames))
end
