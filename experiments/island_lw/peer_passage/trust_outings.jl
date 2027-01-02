# Same four-house clock and steering for every treatment. No runner, food
# transfers or contacts supplied by the fixture. No world pair in the MB hook.
include("relative_motion.jl")
const TRUST_OUT=joinpath(gradient_dir,"trust-outings")
const TRUST_MODES=(:neutral,:clear_only,:learned)

function passage_observer(setting)
    rules=configured_personal_space(BODY_ACTION;enabled=true)
    previous=Dict{String,NamedTuple}()
    events=NamedTuple[]
    reads=NamedTuple[]
    function prediction(owner,other)
        forecast=LW.social_mb_predict(owner,other,"passage")
        space=passage_space_margin(forecast,rules)
        (;samples=forecast["evidence"],estimated=space.margin,
            margin=setting.use_memory ? space.margin : rules.unfamiliar_margin)
    end
    function finish(actor,event,following=nothing)
        event.evidence in (:touch,:sight) || return
        start=previous[actor]
        @assert event.source==start.t
        sight=start.sight
        other=sight!==nothing && length(sight["peers"])==1 ? only(sight["peers"])["ref"] : nothing
        before=other===nothing ? nothing : prediction(start.owner,other)
        masked=event.evidence==:touch && !setting.include_touch
        learned=!masked && LW.social_passage_outcome!(start.owner,sight,event;following)
        # Retain all bodily touch attempts, but only confirmed separations.
        learned || event.evidence==:touch || return
        after=other===nothing ? nothing : prediction(start.owner,other)
        push!(events,(;t=event.source,actor,other,evidence=event.evidence,masked,learned,before,after))
    end
    function observe(t,owner,sight,memory)
        actor=owner["actor"]
        # The previous trial has closed on this view, or was closed earlier
        # by the body's anonymous receipt. Update before the first lookup.
        if !isempty(memory.events)
            event=last(memory.events)
            event.source==t-1 && event.evidence==:sight && finish(actor,event,sight)
        end
        @assert sight===nothing || sight["capture_us"]==village_sample_us(t-1)
        previous[actor]=(;t,owner,sight)
        function read_space(other)
            field=prediction(owner,other)
            push!(reads,(;t,actor,other,field...))
            field.margin
        end
    end
    (;observe,receipt=finish,events,reads)
end

function trust_outing(base,seed,mode,seconds;observe_geometry=nothing,start="doors")
    passage=passage_observer(configured_passage_outing(mode;enabled=true))
    contact=configured_body_contact(BODY_ACTION;enabled=true,pain=true)
    running=configured_running_pass(BODY_ACTION,nothing,1;enabled=true,relative=true)
    reset_gradient!()
    state=outing[]=merge(contact_state(seed,contact),(;running,passage,
        avoidance=Dict(a=>avoidance_memory() for a in LW.IDS),tracks=Dict{Tuple{Int,String},Any}()))
    observe_geometry===nothing || (outing[]=merge(state,(;observe_geometry)))
    trial=village_trial(base,"four_houses",start,seed,seconds)
    for memory in values(state.avoidance)
        pending=memory.pending[]
        pending===nothing || close_avoidance!(memory,pending.trial["id"],:cutoff)
        @assert allunique(e.source for e in memory.events)
    end
    people=[person_row(state.people[a],Tuple(gradient_reference.home)) for a in LW.IDS]
    @assert length(trial)==length(state.resolved)==seconds
    for (t,f) in enumerate(state.resolved), (i,a) in enumerate(LW.IDS)
        actual=t==seconds ? last(state.people[a].path)[2:3] : trial[t+1].positions[i]
        @assert first(f.paths[i])==trial[t].positions[i] && hypot((last(f.paths[i]).-actual)...)<1e-10
        @assert all(j->closest_gap(f.paths,i,j)>=gradient_rules.diameter-1e-10,1:i-1)
    end
    @assert allunique((e.t,e.actor) for e in passage.events)
    @assert allunique((r.t,r.actor,r.other) for r in passage.reads)
    readings=map(passage.reads) do r
        decision=state.steering[(r.t,r.actor)]
        (;r...,decision.turn,decision.pace)
    end
    (;trial,people,readings,passage.events,resolved=state.resolved)
end

function run_trust_outings(source,seeds,modes)
    ref=gradient_reference
    @assert bytes2hex(open(sha256,source))==ref.source_sha==SPACE_REFERENCE.source_sha
    @assert all(in(OUTING_SEEDS),seeds) && all(in(TRUST_MODES),modes)
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory)
    @assert ref.clearing==LW.ISLAND_DISTRICT.clearing && ref.deposit==LW.HOME_ACTIVITY_RADIUS
    @assert Tuple(ref.home)==LW.ISLAND_DISTRICT.local_home
    println((;seeds,modes,ref.seconds,ref.clearing,ref.deposit,actors=LW.IDS,doors=true,
        deer=false,trade=false,training=false,body_contact=true,pain=true,relative=true,
        method_H=true,runner=nothing,prior_passages=0,prior_receipts=0,
        settings=configured_personal_space(BODY_ACTION;enabled=true),extension=1800))
    flush(stdout)
    mkpath(TRUST_OUT)
    for seed in seeds, mode in modes
        path=joinpath(TRUST_OUT,"$seed-$mode")
        println("START ",seed," ",mode)
        flush(stdout)
        elapsed=@elapsed sample=trust_outing(base,seed,mode,ref.seconds)
        trips=[t for p in sample.people for t in p.trips]
        pending=[(p.actor,t.depart) for p in sample.people for t in p.trips if t.arrival===nothing]
        raw=(;ref.source_sha,seed,mode,ref.seconds,sample...)
        write(path*".json",JSON3.write(raw)*"\n")
        println((;seed,mode,elapsed,impacts=sum(f->length(f.impacts),sample.resolved),
            touch=count(e->e.evidence==:touch && e.learned,sample.events),
            clear=count(e->e.evidence==:sight,sample.events),returns=length(trips)-length(pending),
            departures=length(trips),unloaded=sum(p->p.unloaded,sample.people),pending))
        flush(stdout)
        if !isempty(pending)
            extended=trust_outing(base,seed,mode,1800)
            @assert sample.trial==extended.trial[1:ref.seconds]
            @assert sample.resolved==extended.resolved[1:ref.seconds]
            follow=[(;actor,trip=only(t for t in only(p for p in extended.people if p.actor==actor).trips
                if t.depart==depart)) for (actor,depart) in pending]
            write(path*"-follow.json",JSON3.write((;seed,mode,seconds=1800,matched=ref.seconds,follow))*"\n")
            println((;seed,mode,follow))
            flush(stdout)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    seeds=length(ARGS)<2 ? OUTING_SEEDS : parse.(Int,split(ARGS[2],','))
    modes=length(ARGS)<3 ? TRUST_MODES : Symbol.(split(ARGS[3],','))
    run_trust_outings(ARGS[1],seeds,modes)
end
