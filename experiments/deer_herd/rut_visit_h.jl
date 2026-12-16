# Paired replay of the four recall conditions of the previous visit study.
# The other arms have no recall, or turn off ordinary cooling deliberately.
include("rut_visit.jl")
using Statistics: median
const VISIT_H_ARMS=(:empty_memory,:both,:late_both,:memory)

function track_revisit(initial,arm,search_H;fade_expansion=true)
    patches=Set{Int}()
    peak_H=final_H=0.
    misses=0
    first_miss=cleared=first_beyond=nothing
    max_gap=release_gap=nothing
    function observe_visit(elapsed,point,gap,history)
        elapsed==VISIT.late && (release_gap=gap)
        if gap<=VISIT.site || max_gap!==nothing
            max_gap=max(something(max_gap,0.),gap)
            push!(patches,H.cell(initial.herd.world,point...))
            if first_beyond===nothing && gap>Deer.SENSE.companion_range
                first_beyond=elapsed
            end
        end
        trial=first(history.places).check
        if trial.H>0 && first_miss===nothing
            first_miss=elapsed
        elseif final_H>0 && trial.H==0 && cleared===nothing
            cleared=elapsed
        end
        misses=trial.misses
        peak_H=max(peak_H,trial.H)
        final_H=trial.H
    end
    record,rng=revisit(initial,arm;search_H,fade_expansion,on_visit=observe_visit)
    (;record,first_miss,misses,peak_H,final_H,cleared,first_beyond,max_gap,release_gap,patches=length(patches)),rng
end

function visit_h_stats(rows)
    found(row)=row.record.first_group!==nothing
    site_first(row)=found(row) && row.record.first_site!==nothing &&
        row.record.first_site<row.record.first_sight
    site_times=[row.record.site_seconds for row in rows]
    visitors=filter(row->row.max_gap!==nothing,rows)
    (;n=length(rows),visits=length(visitors),found=count(found,rows),site_first=count(site_first,rows),
        missed=count(row->row.first_miss!==nothing,rows),cleared=count(row->row.cleared!==nothing,rows),
        beyond=count(row->row.first_beyond!==nothing,rows),site_median=median(site_times),
        max_gap_median=isempty(visitors) ? nothing : median(row.max_gap for row in visitors),
        patches_median=isempty(visitors) ? nothing : median(row.patches for row in visitors),
        misses=sum(row.misses for row in rows),peak_H_median=median(row.peak_H for row in rows))
end

function run_visit_h(out)
    println("Same 64 seeds, 3 does + stag, detail-only recognition, 12 s contact then off scene, ",
        "dawn / 1800 s / no release, no day 1 scent. Paired from learn-only day 1, ",
        "active recall from day 1 separately. H off / persistent outward / fading outward. ",
        VISIT_H_ARMS," ",Deer.DEER_VISIT_CHECK)
    baseline=JSON3.read(read(joinpath(@__DIR__,"rut_visit_results.json")))
    previous=Dict(row.seed=>row for row in baseline.trials)
    @assert baseline.config.seeds==VISIT.seeds && baseline.habitat_seed==RUT_TRIAL.habitat_seed
    trials=NamedTuple[]
    early=NamedTuple[]
    continuous=NamedTuple[]
    for seed in first(SEEDS).+(0:VISIT.seeds-1)
        # Same starting subset for the three continuations. Report continuous
        # use of the fading gradient separately, since eligibility changes.
        morning=visit_morning(seed;early_recall=true,search_H=true,fade_expansion=false)
        # Separate from the 29 paired trials. A stag that missed the does
        # on day 1 may start the next day with unresolved H. Replay from
        # its own morning with/without this influence on day 2.
        continuation=Dict{Symbol,NamedTuple}()
        if morning.info.eligible
            for arm in (:both,:late_both)
                control,rng=revisit(morning,arm;search_H=false)
                persistent,held_rng=revisit(morning,arm)
                candidate,paired_rng=revisit(morning,arm;fade_expansion=true)
                @assert rng==paired_rng==held_rng
                continuation[arm]=(;control,persistent,candidate)
            end
        end
        check=first(morning.encounters.observers[RUT_TRIAL.stag].places).check
        push!(early,(;morning.info...,check,continuation))
        active=visit_morning(seed;early_recall=true,search_H=true)
        visits=active.info.eligible ?
            (both=first(revisit(active,:both)),late_both=first(revisit(active,:late_both))) : nothing
        push!(continuous,(;active.info...,visits))
        initial=visit_morning(seed)
        @assert initial.info.eligible==haskey(previous,seed)
        initial.info.eligible || continue
        prior=previous[seed]
        @assert initial.info.site_gap==prior.site_gap && initial.info.gap==prior.gap
        arms=Dict{Symbol,NamedTuple}()
        for arm in VISIT_H_ARMS
            control,rng=track_revisit(initial,arm,false)
            persistent,held_rng=track_revisit(initial,arm,true;fade_expansion=false)
            candidate,paired_rng=track_revisit(initial,arm,true)
            @assert rng==paired_rng==held_rng
            # Cover every original per-arm metric, including times, signals
            # and same-site reinforcement, before comparing any change.
            @assert JSON3.read(JSON3.write(control.record))==prior.arms[arm]
            if arm==:empty_memory
                @assert control.record.first_site==persistent.record.first_site==candidate.record.first_site
            end
            arms[arm]=(;control,persistent,candidate)
        end
        push!(trials,(;seed,arms))
    end
    @assert length(trials)==length(previous)
    for (mode,rows) in ((:persistent,early),(:fading,continuous))
        println(mode," within 8 LW / eligible ",count(r->r.site_gap<=VISIT.site,rows),
            " / ",count(r->r.eligible,rows)," of ",length(rows))
    end
    summary=Dict{Symbol,NamedTuple}()
    for arm in VISIT_H_ARMS
        control=visit_h_stats([row.arms[arm].control for row in trials])
        persistent=visit_h_stats([row.arms[arm].persistent for row in trials])
        candidate=visit_h_stats([row.arms[arm].candidate for row in trials])
        summary[arm]=(;control,persistent,candidate)
        println(arm," ",summary[arm])
    end
    mkpath(out)
    write(joinpath(out,"results.json"),JSON3.write((;config=VISIT,rule=Deer.DEER_VISIT_CHECK,
        side=RUT_TRIAL.side,habitat_seed=RUT_TRIAL.habitat_seed,summary,early,continuous,trials)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_visit_h(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-rut-visit-h") : only(ARGS))
end
