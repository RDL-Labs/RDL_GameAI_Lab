# Two separate invocations, identical native clock and source. The old probe
# must exactly reproduce the six saved positive trials before comparison.
include("outing.jl")
const gradient_reference=JSON3.read(read(joinpath(@__DIR__,"outing.json")))
const gradient_dir=joinpath(@__DIR__,"../../../outputs/peer-passage")

function sample_gradient(source,mode)
    ref=gradient_reference
    @assert bytes2hex(open(sha256,source))==ref.source_sha
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory)
    println((;mode,seconds=ref.seconds,seeds=[r.seed for r in ref.runs if r.enabled],
        actors=LW.IDS,doors=true,deer=false,trade=false,training=false,
        contact_diameter=2HUMAN_COLLISION_RADIUS,forced_stop=false))
    mode=="gradient" && println(gradient_rules)
    flush(stdout)
    results=NamedTuple[]
    for old in ref.runs
        old.enabled || continue
        seed=old.seed
        state=outing[]=outing_state(seed,mode=="turn")
        mode=="gradient" && reset_gradient!()
        trial=village_trial(base,"four_houses","doors",seed,ref.seconds)
        people=[person_row(state.people[a],Tuple(ref.home)) for a in LW.IDS]
        positions=[f.positions for f in trial]
        push!(positions,[last(state.people[a].path)[2:3] for a in LW.IDS])
        metrics=encounter_metrics(positions,LW.IDS,2HUMAN_COLLISION_RADIUS)
        if mode=="turn"
            @assert bytes2hex(sha256(JSON3.write(trial[1:240])))==old.prefix_sha
            @assert JSON3.read(JSON3.write(people))==old.people
        end
        changes=mode=="gradient" ? gradient_summary(positions) : nothing
        trips=[t for p in people for t in p.trips]
        println((;seed,contacts=length(metrics.episodes),metrics.pair_seconds,
            returns=count(t->t.arrival!==nothing,trips),trips=length(trips),
            deposits=sum(p->p.unloaded,people),changes))
        flush(stdout)
        push!(results,(;seed,mode,people,metrics...,changes))
    end
    mkpath(gradient_dir)
    path=joinpath(gradient_dir,"turn.json")
    common=(;source_sha=ref.source_sha,seconds=ref.seconds,diameter=2HUMAN_COLLISION_RADIUS)
    if mode=="turn"
        write(path,JSON3.write((;common...,runs=results))*"\n")
    else
        old=JSON3.read(read(path))
        @assert all(old[k]==v for (k,v) in pairs(common))
        @assert [r.seed for r in old.runs]==[r.seed for r in results]
        write(joinpath(gradient_dir,"gradient.json"),
            JSON3.write((;common...,settings=gradient_rules,runs=[old.runs...;results...]))*"\n")
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    if ARGS[2]=="turn"
        load_outing_probe()
    else
        @assert ARGS[2]=="gradient"
        include("gradient_probe.jl")
        Base.invokelatest(load_gradient_probe)
    end
    Base.invokelatest(sample_gradient,ARGS[1],ARGS[2])
end
