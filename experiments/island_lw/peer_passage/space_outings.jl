# Native-clock four-house outings. Reuse all six A/B fixtures, then vary
# the same prior in all 12 directions. Timing and choice rules are unchanged.
include("space.jl")

const OUTING_SEEDS=[r.seed for r in gradient_reference.runs if r.enabled]
const SPACE_OUTINGS=(:control,:stranger,:all_middle,:all_close,:middle,:close,:a_close,:b_close)
const SPACE_OUTPUT=joinpath(gradient_dir,"space-outings")
const SPACE_REFERENCE=JSON3.read(read(joinpath(@__DIR__,"space.json")))

function prior_count(mode,i,j)
    mode==:all_middle && return SPACE_CASES.middle[1]
    mode==:all_close && return SPACE_CASES.close[1]
    mode==:control || max(i,j)>2 ? 0 : SPACE_CASES[mode][i]
end

function outing_priors(mode)
    priors=D()
    for (i,a) in enumerate(LW.IDS)
        history=LW.social_relations_state(a;relational=true)
        for (j,b) in enumerate(LW.IDS)
            i==j && continue
            for k in 1:prior_count(mode,i,j)
                @assert LW.social_relation_event!(history,b,"aid_received","prior-$b-$k",k;outcome="given")
            end
        end
        priors[a]=history
    end
    priors
end

function simulate_outing(base,seed,mode,seconds)
    rules=configured_personal_space(BODY_ACTION;enabled=mode!=:control)
    records=NamedTuple[]
    observe=space_observer(outing_priors(mode),1,rules,records)
    contact=configured_body_contact(BODY_ACTION;enabled=true,pain=true)
    reset_gradient!()
    state=outing[]=merge(contact_state(seed,contact),(personal_space=observe,))
    trial=village_trial(base,"four_houses","doors",seed,seconds)
    people=[person_row(state.people[a],Tuple(gradient_reference.home)) for a in LW.IDS]
    @assert length(trial)==length(state.resolved)==seconds
    for (t,f) in enumerate(state.resolved), (i,a) in enumerate(LW.IDS)
        actual=t==seconds ? last(state.people[a].path)[2:3] : trial[t+1].positions[i]
        @assert first(f.paths[i])==trial[t].positions[i] && hypot((last(f.paths[i]).-actual)...)<1e-10
        @assert all(j->closest_gap(f.paths,i,j)>=gradient_rules.diameter-1e-10,1:i-1)
    end
    if seed==SPACE_REFERENCE.seed && mode in keys(SPACE_CASES)
        reference=only(r for r in SPACE_REFERENCE.runs if r.mode==String(mode) && r.from==1)
        for r in reference.history
            f=state.resolved[r.t]
            @assert all(f.paths[k]==Tuple.(collect(r.paths[k])) for k in 1:2)
        end
    end
    @assert allunique((r.t,r.actor,r.other) for r in records)
    for r in records
        i=findfirst(==(r.actor),LW.IDS)
        j=findfirst(==(r.other),LW.IDS)
        n=prior_count(mode,i,j)
        # The initial prior is a floor. Genuine aid during the outing can
        # raise the observer's credit even in a zero-prior condition.
        @assert n/(2+n)<=r.support<1
        mask=trial[r.t].sight[findfirst(==(minmax(i,j)),pairs4)]
        @assert !iszero(mask & (i<j ? 1 : 2))
    end
    (;trial,people,records,resolved=state.resolved)
end

function run_outings(source,seeds,modes=SPACE_OUTINGS)
    ref=gradient_reference
    @assert bytes2hex(open(sha256,source))==ref.source_sha==SPACE_REFERENCE.source_sha
    @assert all(in(OUTING_SEEDS),seeds) && all(in(SPACE_OUTINGS),modes)
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory)
    @assert ref.clearing==LW.ISLAND_DISTRICT.clearing && ref.deposit==LW.HOME_ACTIVITY_RADIUS
    @assert Tuple(ref.home)==LW.ISLAND_DISTRICT.local_home
    println((;seeds,modes,ref.seconds,ref.clearing,ref.deposit,actors=LW.IDS,doors=true,
        deer=false,trade=false,training=false,body_contact=true,pain=true,
        settings=configured_personal_space(BODY_ACTION;enabled=true),
        ab=SPACE_CASES,all_middle=2,all_close=8,extension=1800))
    flush(stdout)
    mkpath(SPACE_OUTPUT)
    for seed in seeds, mode in modes
        path=joinpath(SPACE_OUTPUT,"$seed-$mode.json")
        println("START ",seed," ",mode)
        flush(stdout)
        sample=simulate_outing(base,seed,mode,ref.seconds)
        trips=[t for p in sample.people for t in p.trips]
        pending=[(p.actor,t.depart) for p in sample.people for t in p.trips if t.arrival===nothing]
        raw=(;ref.source_sha,seed,mode,ref.seconds,sample...)
        write(path,JSON3.write(raw)*"\n")
        println((;seed,mode,impacts=sum(f->length(f.impacts),sample.resolved),
            returns=length(trips)-length(pending),departures=length(trips),
            unloaded=sum(p->p.unloaded,sample.people),pending))
        flush(stdout)
        if !isempty(pending)
            extended=simulate_outing(base,seed,mode,1800)
            @assert sample.trial==extended.trial[1:ref.seconds]
            @assert sample.resolved==extended.resolved[1:ref.seconds]
            follow=[(;actor,trip=only(t for t in only(p for p in extended.people if p.actor==actor).trips
                if t.depart==depart)) for (actor,depart) in pending]
            write(joinpath(SPACE_OUTPUT,"$seed-$mode-follow.json"),
                JSON3.write((;seed,mode,seconds=1800,matched=ref.seconds,follow))*"\n")
            println((;seed,mode,follow))
            flush(stdout)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    seeds=length(ARGS)<2 ? OUTING_SEEDS : parse.(Int,split(ARGS[2],','))
    modes=length(ARGS)<3 ? SPACE_OUTINGS : Symbol.(split(ARGS[3],','))
    run_outings(ARGS[1],seeds,modes)
end
