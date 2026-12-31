# Same four-house prefix as the all-close outings. At the chosen tick, give
# one actor a run proposal. The observer never receives the runner label.
include("space_outings.jl")

const RUN_ENCOUNTERS=((seed=20261007,pair=(1,2),t=25,through=30),
                      (seed=20261011,pair=(2,4),t=37,through=45))

function runner_frame(state,trial,t,pair)
    frame=state.resolved[t]
    mask=trial[t].sight[findfirst(==(pair),pairs4)]
    people=map(pair) do i
        actor=LW.IDS[i]
        other=LW.IDS[only(k for k in pair if k!=i)]
        tracked=filter(x->x.id==other,get(state.tracks,(t,actor),NamedTuple[]))
        speed=isempty(tracked) ? nothing : hypot(only(tracked).velocity...)
        visible=!iszero(mask & (i==first(pair) ? 1 : 2))
        @assert visible || speed===nothing
        step=get(state.steering,(t,actor),nothing)
        decision=if step===nothing
            nothing
        else
            chosen=filter(o->o.turn==step.turn && o.pace==step.pace,step.options)
            (;step.heading,step.turn,step.pace,step.pain,
                chosen=isempty(chosen) ? nothing : only(chosen),
                options=t==state.running.t ? step.options : nothing)
        end
        feedback=filter(e->e.source==t,state.avoidance[actor].events)
        (;actor,visible,speed,decision,action=trial[t].actions[i],delta=frame.velocities[i],
            travel=frame.travel[i],feedback=isempty(feedback) ? nothing : only(feedback))
    end
    hits=filter(e->(e.i,e.j)==pair,frame.impacts)
    gap=closest_gap(frame.paths,pair...)
    (;t,people,gap,hits,paths=[frame.paths[i] for i in pair],frame.times)
end

function runner_trial(base,scene,runner,mode)
    (;seed,pair,t,through)=scene
    running=configured_running_pass(BODY_ACTION,runner,t;enabled=true,relative=mode!=:baseline,
        speed_only=mode==:speed_only)
    contact=configured_body_contact(BODY_ACTION;enabled=true,pain=true)
    spacing=configured_personal_space(BODY_ACTION;enabled=true)
    personal_space=space_observer(outing_priors(:all_close),1,spacing,NamedTuple[])
    reset_gradient!()
    state=outing[]=merge(contact_state(seed,contact),(;running,personal_space,
        avoidance=Dict(a=>avoidance_memory() for a in LW.IDS),tracks=Dict{Tuple{Int,String},Any}()))
    trial=village_trial(base,"four_houses","doors",seed,through+1)
    for memory in values(state.avoidance)
        pending=memory.pending[]
        pending===nothing || close_avoidance!(memory,pending.trial["id"],:cutoff)
        @assert allunique(e.source for e in memory.events)
    end
    for k in 1:through, i in eachindex(LW.IDS)
        paths=state.resolved[k].paths
        @assert first(paths[i])==trial[k].positions[i]
        @assert hypot((last(paths[i]).-trial[k+1].positions[i])...)<1e-10
        @assert all(j->closest_gap(paths,i,j)>=gradient_rules.diameter-1e-10,1:i-1)
    end
    history=[runner_frame(state,trial,k,pair) for k in t:through]
    @assert all(p->p.action==(runner==p.actor ? "run" : "walk"),first(history).people)
    hits=[f.t for f in history if !isempty(f.hits)]
    closest=minimum(f->f.gap,history)
    println((;seed,t,runner,mode,closest,hits,travel=map(p->p.travel,first(history).people),
        H=[(f.t,p.actor,p.feedback.after) for f in history for p in f.people
            if p.feedback!==nothing && p.feedback.after>p.feedback.before]))
    flush(stdout)
    prefix=(trial[1:t-1],trial[t].positions,trial[t].sight,state.resolved[1:t-1])
    (;prefix,row=(;seed,t,runner,mode,hits,closest,history))
end

function compare_runners(source)
    @assert bytes2hex(open(sha256,source))==SPACE_REFERENCE.source_sha
    base=JSON3.read(read(source))
    ref=JSON3.read(read(joinpath(@__DIR__,"space_outings.json")))
    modes=(:baseline,:speed_only,:combined)
    println((;actors=LW.IDS,scenes=RUN_ENCOUNTERS,priors=:all_close,doors=true,deer=false,
        trade=false,training=false,pain=true,nonpenetration=true,one_run_proposal=true,
        step=gradient_rules.step,max_step=BODY_ACTION.run_distance,modes))
    flush(stdout)
    runs=NamedTuple[]
    for scene in RUN_ENCOUNTERS
        control=runner_trial(base,scene,nothing,:baseline)
        previous=only(r for r in ref.runs if r.seed==scene.seed && r.mode=="all_close")
        a,b=map(i->LW.IDS[i],scene.pair)
        @assert control.row.hits==[c.t for c in previous.collisions if c.a==a && c.b==b &&
            scene.t<=c.t<=scene.through]
        push!(runs,control.row)
        for runner in (nothing,a,b), mode in modes
            runner===nothing && mode==:baseline && continue
            sample=runner_trial(base,scene,runner,mode)
            @assert sample.prefix==control.prefix
            push!(runs,sample.row)
        end
    end
    mkpath(gradient_dir)
    report=(;ref.source_sha,ref.diameter,walk=gradient_rules.step,run=BODY_ACTION.run_distance,
        scenes=RUN_ENCOUNTERS,runs)
    write(joinpath(gradient_dir,"relative_motion.json"),JSON3.write(report)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_runners(ARGS[1])
end
