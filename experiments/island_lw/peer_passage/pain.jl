# Replay the mutual encounter from the same input and seed. Only the physics
# and the body's response are switched. The original actions are not scripted.
include("contact_probe.jl")
load_contact_probe()

function closest_gap(paths,i,j)
    rel(k)=paths[j][k].-paths[i][k]
    minimum(passage_gap(rel(k),rel(k+1)) for k in 1:length(paths[i])-1)
end

function contact_history(state,t)
    f=state.resolved[t]
    paths=f.paths[1:2]
    gap(k)=hypot((paths[2][k].-paths[1][k])...)
    hits=filter(e->(e.i,e.j)==(1,2),f.impacts)
    actors=map(LW.IDS[1:2]) do id
        get(state.steering,(t,id),(;id,turn=nothing,pace=nothing,pain=0.,paid=0.,options=[]))
    end
    (;t,before=gap(1),after=gap(length(f.times)),closest=closest_gap(paths,1,2),
        impact=maximum((e.speed for e in hits);init=0.),hits,paths,f.times,
        proposed=f.velocities[1:2],travel=f.travel[1:2],actors)
end

function compare_contact(source)
    ref=JSON3.read(read(joinpath(@__DIR__,"mutual.json")))
    @assert bytes2hex(open(sha256,source))==ref.source_sha
    @assert LW.IDS[1:2]==(ref.event.a,ref.event.b)
    seed,hit,diameter=ref.seed,ref.event.start,ref.diameter
    horizon=hit+5
    @assert diameter==gradient_rules.diameter
    @assert all(iszero,JSON3.read(read(source)).scene.initial_inventory)
    println((;seed,hit,horizon,diameter,actors=LW.IDS,doors=true,deer=false,trade=false,
        training=false,reference_speed=BODY_ACTION.walk_distance,sample_seconds=1))
    runs=NamedTuple[]
    base=JSON3.read(read(source))
    local control,steps
    for mode in ("old","solid","pain")
        rules=configured_body_contact(BODY_ACTION;enabled=mode!="old",pain=mode=="pain")
        reset_gradient!()
        state=outing[]=contact_state(seed,rules)
        println((;mode,rules))
        flush(stdout)
        trial=village_trial(base,"four_houses","doors",seed,horizon+1)
        @assert trial[hit].sight[1]==3
        early=filter(r->r.t<=hit,peer_steps)
        if mode=="old"
            control=trial[1:hit]
            steps=early
        else
            @assert trial[1:hit]==control && early==steps
        end
        for t in 1:horizon
            f=state.resolved[t]
            for i in eachindex(LW.IDS)
                @assert first(f.paths[i])==trial[t].positions[i]
                @assert hypot((last(f.paths[i]).-trial[t+1].positions[i])...)<1e-10
                mode=="old" && continue
                for j in 1:i-1
                    @assert closest_gap(f.paths,i,j)>=diameter-1e-10
                end
            end
        end
        for row in ref.history
            mode!="old" && row.t>hit && continue
            f=state.resolved[row.t]
            for (i,a) in enumerate(row.actors)
                @assert first(f.paths[i])==Tuple(a.position)
                @assert hypot((f.velocities[i].-Tuple(a.delta))...)<1e-10
            end
        end
        history=[contact_history(state,t) for t in hit:horizon]
        minimum_gap=minimum(r.closest for r in history)
        println((;mode,minimum_gap))
        for r in history
            println((r.t,r.after,r.impact,[(a.turn,a.pace,a.pain,a.paid) for a in r.actors]))
        end
        push!(runs,(;mode,rules,minimum_gap,history))
    end
    old,solid,pain=runs
    @assert old.minimum_gap≈ref.event.closest
    @assert solid.history[1]==pain.history[1] && solid.history[1].impact>0
    @assert old.history[1].actors==solid.history[1].actors
    @assert solid.history[2].before==pain.history[2].before
    for (a,b) in zip(solid.history[2].actors,pain.history[2].actors)
        @assert iszero(a.pain) && b.pain≈(pain.history[1].impact/BODY_ACTION.walk_distance)^2
        @assert length(a.options)==length(b.options)>0
        for (x,y) in zip(a.options,b.options)
            @assert (x.turn,x.pace,x.progress,x.extra)==(y.turn,y.pace,y.progress,y.extra)
            @assert isapprox(x.score-y.pain,y.score;atol=1e-12)
        end
    end
    @assert 0<pain.history[2].impact<solid.history[2].impact
    @assert all(r->iszero(r.impact),pain.history[3:end])
    @assert all(a->iszero(a.pain),pain.history[4].actors)
    mkpath(gradient_dir)
    result=(;seed,ref.source_sha,hit,horizon,diameter,runs)
    write(joinpath(gradient_dir,"pain.json"),JSON3.write(result)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_contact(ARGS[1])
end
