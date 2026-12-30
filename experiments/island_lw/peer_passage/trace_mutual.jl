# Reproduce the only contact that began with mutual sight. The decision
# callbacks only record values. World coordinates are used after selection.
include("gradient_compare.jl")
include("gradient_probe.jl")
const reference_follow=JSON3.read(read(joinpath(@__DIR__,"movement_follow.json")))
const mutual=only((;run.seed,event) for run in reference_follow for event in run.contacts
    if event.first.seen && event.second.seen)
const pair_ids=(mutual.event.first.actor,mutual.event.second.actor)
const window=(mutual.event.start-4):(mutual.event.stop+1)
const decisions=Dict{Tuple{Int,String},Any}()

load_gradient_probe(;steering="""
    Main.trace_mutual!(a,sec,plan,yaw[a],get(social_views,a,nothing),
        get(ground_receipts,a,nothing),ground_models[a]["structures"],peer_motion,
        w,base_resistance_at)
    """)

function trace_mutual!(a,sec,plan,yaw,sight,receipt,structures,motion,w,ground)
    t=sec+1
    if !(t in window && a in pair_ids)
        return gradient_walk!(a,sec,plan,yaw,sight,receipt,structures;motion)
    end
    options=NamedTuple[]
    lottery=NamedTuple[]
    pending=get(outing[].pending,a,nothing)
    visible=sight===nothing ? [] : [(;id=p["ref"],angle=p["angle"],distance=p["distance"],
        band=(p["range_lower"],p["range_upper"])) for p in sight["peers"]]
    row=D("actor"=>a,"yaw"=>yaw,"method"=>get(plan,"method",nothing),"action"=>plan["action"],
          "intent"=>motion,"sight"=>visible,"options"=>options,"lottery"=>lottery,
          "prior_side"=>pending===nothing ? nothing : pending.attempt.side)
    function observe_option(option,step,field)
        turn,pace=option
        push!(options,(;turn,pace,step,progress=motion.span*pace*cosd(turn),
            field.risk,field.extra,score=field.expected))
    end
    function observe_distribution(loop,candidates,probabilities)
        for (c,p) in zip(candidates,probabilities)
            push!(lottery,(;side=c["method"],priority=c["priority"],H=loop.methods[c["method"]].H,
                method_score_parts(loop,c)...,probability=p))
        end
    end
    function audit(tracks,pressures,peer,choices,span)
        terrain=haskey(plan,"rho_source") && structures!==nothing ?
            LW.rho_local_field(structures["observation"];span) : nothing
        row["range"]=terrain===nothing ? LW.RHO_DEFAULT_CLEARANCE : terrain.range
        row["clearance"]=terrain===nothing ? LW.RHO_DEFAULT_CLEARANCE : terrain.clearance
        row["rho"]=terrain===nothing ? nothing : structures["observation"]["rho"]
        row["tracks"]=tracks
        row["selected"]=last(peer_steps)
        row["best"]=choices===nothing ? nothing :
            map(x->(;turn=x.candidate[1],pace=x.candidate[2],score=x.field.expected),choices)
    end
    gradient_walk!(a,sec,plan,yaw,sight,receipt,structures;motion,audit,observe_option,observe_distribution)
    if t==mutual.event.start
        # Counterfactual one-step endpoints. These walk proposals keep the
        # actor's physical ability and the other resident's actual movement.
        @assert plan["action"]=="walk" && length(row["tracks"])==1
        origin=w.positions[a]
        body=w.bodies[a]
        full=BODY_ACTION.walk_distance*LW.body_mobility(body)*(1-body.damage)
        row["alternatives"]=map(options) do opt
            direction=sincosd(yaw+motion.heading+opt.turn)
            length_lw=motion.span*opt.pace
            clear=LW.movement_clear(w,origin,origin.+length_lw.*direction,ground)
            (;clear,delta=clear ? min(length_lw,full).*direction : (0.,0.))
        end
    end
    decisions[t,a]=row
end

function trace_mutual(source)
    @assert bytes2hex(open(sha256,source))==gradient_reference.source_sha
    base=JSON3.read(read(source))
    empty!(decisions)
    reset_gradient!()
    outing[]=outing_state(mutual.seed,false)
    println((;mutual.seed,pair_ids,window,gradient_rules))
    flush(stdout)
    trial=village_trial(base,"four_houses","doors",mutual.seed,last(window)+1)
    positions=[f.positions for f in trial]
    metrics=encounter_metrics(positions,LW.IDS,gradient_rules.diameter)
    event=only(metrics.episodes)
    @assert (event.a,event.b)==pair_ids && event.start==mutual.event.start &&
        event.stop==mutual.event.stop && event.closest==mutual.event.closest
    path=joinpath(gradient_dir,"movement-$(mutual.seed).json")
    checked=if isfile(path)
        rows=filter(r->r.t<=length(trial),JSON3.read(read(path)))
        @assert length(rows)==length(peer_steps) &&
            all(all(s[k]==r[k] for k in keys(s)) for (s,r) in zip(peer_steps,rows))
        length(rows)
    end
    i,j=map(a->findfirst(==(a),LW.IDS),pair_ids)
    relative(t)=positions[t][j].-positions[t][i]
    history=map(window) do t
        from,to=relative(t),relative(t+1)
        actors=map((i,j)) do k
            a=LW.IDS[k]
            (;position=positions[t][k],delta=positions[t+1][k].-positions[t][k],decision=get(decisions,(t,a),nothing))
        end
        (;t,before=hypot(from...),closest=passage_gap(from,to),after=hypot(to...),actors)
    end
    result=(;mutual.seed,gradient_reference.source_sha,checked,diameter=gradient_rules.diameter,event,history)
    mkpath(gradient_dir)
    write(joinpath(gradient_dir,"mutual_raw.json"),JSON3.write(result)*"\n")
    println((;event,checked))
end

if abspath(PROGRAM_FILE)==@__FILE__
    trace_mutual(ARGS[1])
end
