# Supplement to the six-seed experiment. Match both earlier natural impacts
# through the first touch. Change no actions, contact geometry or random draws.
include("trust_outings.jl")
module ReplayMetrics
    include("space_outing_report.jl")
end

function replay_passage(base,scene,mode,reference)
    (;seed,pair,t,through)=scene
    config=configured_passage_replay(scene,mode;enabled=true)
    rules=configured_personal_space(BODY_ACTION;enabled=true)
    prefix=space_observer(outing_priors(config.prior),1,rules,NamedTuple[])
    live=passage_observer(config.setting)
    function observe(k,owner,sight,memory)
        # Start recording at the original step, before any outcome.
        read_space=memory===nothing ? nothing : live.observe(k,owner,sight,memory)
        k<=config.through ? prefix(k,owner) : read_space
    end
    passage=merge(live,(;observe))
    running=configured_running_pass(BODY_ACTION,nothing,t;enabled=true,relative=true)
    contact=configured_body_contact(BODY_ACTION;enabled=true,pain=true)
    reset_gradient!()
    state=outing[]=merge(contact_state(seed,contact),(;running,passage,
        avoidance=Dict(a=>avoidance_memory() for a in LW.IDS),tracks=Dict{Tuple{Int,String},Any}()))
    trial=village_trial(base,"four_houses","doors",seed,through+1)
    first_frame=runner_frame(state,trial,t,pair)
    @assert JSON3.read(JSON3.write(first_frame))==first(reference.history)
    a,b=map(i->LW.IDS[i],pair)
    measured=ReplayMetrics.measured_contacts(state.resolved[t:through],trial[t:through],
        LW.IDS,gradient_rules.diameter)
    episodes=[(;start=t+e.start-1,stop=t+e.stop-1) for e in measured.episodes if (e.a,e.b)==(a,b)]
    @assert first(episodes).start==t
    observations=filter(e->t<=e.t<=through && e.actor in (a,b),passage.events)
    steps=NamedTuple[]
    for k in t+1:through, (actor,other) in ((a,b),(b,a))
        matched=filter(r->r.t==k && r.actor==actor && r.other==other,passage.reads)
        isempty(matched) && continue
        decision=state.steering[(k,actor)]
        chosen=filter(o->(o.turn,o.pace)==(decision.turn,decision.pace),decision.options)
        push!(steps,(;only(matched)...,decision.turn,decision.pace,
            selected=isempty(chosen) ? nothing : only(chosen)))
    end
    hits=[t+h.t-1 for h in measured.collisions if (h.a,h.b)==(a,b)]
    # Diagnose non-attribution after the simulation. Keep both the visual
    # mask and the actor's own near/far labels, including bystanders.
    function inspect_view(k,i)
        actor=LW.IDS[i]
        visible=String[]
        for ((u,v),mask) in zip(pairs4,trial[k].sight)
            i==u && !iszero(mask & 1) && push!(visible,LW.IDS[v])
            i==v && !iszero(mask & 2) && push!(visible,LW.IDS[u])
        end
        tracks=get(state.tracks,(k,actor),NamedTuple[])
        near=[p.id for p in tracks if p.near]
        feedback=filter(e->e.source==k,state.avoidance[actor].events)
        (;k,actor,visible,near,evidence=isempty(feedback) ? nothing : only(feedback).evidence)
    end
    views=[inspect_view(k,i) for k in hits for i in pair]
    println((;seed,mode,hits,episodes,updates=count(e->e.learned,observations)))
    flush(stdout)
    row=(;seed,mode,a,b,t,through,episodes,hits,observations,steps,views)
    (;prefix=(trial[1:t],state.resolved[1:t]),row)
end

function trust_replay(source)
    @assert bytes2hex(open(sha256,source))==SPACE_REFERENCE.source_sha
    base=JSON3.read(read(source))
    recorded=JSON3.read(read(joinpath(@__DIR__,"relative_motion.json")))
    println((;scenes=RUN_ENCOUNTERS,modes=(:clear_only,:learned),prior=:all_close,
        switch=:after_original_step,pain=true,relative=true,method_H=true,runner=nothing,
        deer=false,trade=false,training=false))
    flush(stdout)
    runs=NamedTuple[]
    for scene in RUN_ENCOUNTERS
        reference=only(r for r in recorded.runs if r.seed==scene.seed &&
            r.mode=="combined" && r.runner===nothing)
        control=replay_passage(base,scene,:clear_only,reference)
        learned=replay_passage(base,scene,:learned,reference)
        @assert control.prefix==learned.prefix
        push!(runs,control.row,learned.row)
    end
    mkpath(gradient_dir)
    write(joinpath(gradient_dir,"trust_replay.json"),
        JSON3.write((;recorded.source_sha,recorded.diameter,runs))*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    trust_replay(ARGS[1])
end
