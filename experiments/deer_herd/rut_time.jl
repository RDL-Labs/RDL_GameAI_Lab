# Compare local smell alone to the same nose with short-term observations.
include("rut.jl")

# Diagnostic only. Keep every footprint at the same position and permute
# only its deposit time, preserving the distribution of ages at entry.
function reverse_ages!(marks)
    entries=sort!(collect(marks);by=entry->entry.second.tick)
    for ((cell,mark),other) in zip(entries,Iterators.reverse(entries))
        marks[cell]=Deer.RutMark(mark.point,mark.strength,other.second.tick)
    end
end

function trail_pair(initial,seed)
    base,rng=follow_trail(initial,:trail)
    timed,timed_rng=follow_trail(initial,:trail;temporal=true)
    @assert rng==timed_rng
    (;seed,initial.sign_x,initial.gap,base,timed)
end

function paired_discoveries(pairs)
    previous=count(p->p.base.first_group!==nothing,pairs)
    current=count(p->p.timed.first_group!==nothing,pairs)
    both=count(p->p.base.first_group!==nothing && p.timed.first_group!==nothing,pairs)
    (;trials=length(pairs),previous,current,both,gained=current-both,lost=previous-both)
end

function run_rut_time(out)
    cfg=RUT_TRIAL
    println("Local LW deer | ",cfg," | ",Deer.DEER_RUT_PHASE," | ",Deer.DEER_SCENT,
        " | 3 does, only #2 in estrus from tick 0 | staged crossing east/west",
        " | stag enters after stimulus, drive 1 | no migration or guide | ",RUT_ARMS,
        " | temporal off/on | ",Deer.DEER_SCENT_TIME,
        " | diagnostic only: reverse deposit times | holdout: next ",cfg.seeds," seeds, trail only")
    baseline=JSON3.read(read(joinpath(@__DIR__,"rut_results.json")))
    trials=NamedTuple[]
    reversed=NamedTuple[]
    holdout=NamedTuple[]
    skipped=NamedTuple[]
    for sign_x in (1,-1),seed in cfg.habitat_seed:cfg.habitat_seed+cfg.seeds-1
        initial=crossing(seed,sign_x)
        previous=baseline.trials[length(trials)+1]
        @assert (seed,sign_x,initial.gap)==(previous.seed,previous.sign_x,previous.gap)
        runs=NamedTuple[]
        for (j,arm) in enumerate(RUT_ARMS)
            base,rng=follow_trail(initial,arm)
            saved=previous.runs[j]
            @assert JSON3.read(JSON3.write(base))==saved
            timed,timed_rng=follow_trail(initial,arm;temporal=true)
            @assert rng==timed_rng
            if arm in (:off,:level)
                @assert all(k->base[k]==timed[k],keys(base))
            end
            push!(runs,timed)
        end
        push!(trials,(;seed,sign_x,initial.gap,marks=length(initial.rut.marks),reach=previous.reach,runs))
        reverse_ages!(initial.rut.marks)
        push!(reversed,trail_pair(initial,seed))
        new_seed=seed+cfg.seeds
        candidate=crossing(new_seed,sign_x;screen=true)
        if candidate.eligible
            push!(holdout,trail_pair(candidate,new_seed))
        else
            push!(skipped,merge((seed=new_seed,),candidate))
        end
    end
    summary=[rut_summary(trials,arm) for arm in RUT_ARMS]
    foreach(println,summary)
    println("Reversed ",paired_discoveries(reversed))
    println("Holdout ",paired_discoveries(holdout))
    println("Ineligible before branching ",skipped)
    mkpath(out)
    write(joinpath(out,"results.json"),JSON3.write((;config=cfg,phase=Deer.DEER_RUT_PHASE,
        scent=Deer.DEER_SCENT,time=Deer.DEER_SCENT_TIME,summary,trials,reversed,holdout,skipped)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_rut_time(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-rut-time") : only(ARGS))
end
