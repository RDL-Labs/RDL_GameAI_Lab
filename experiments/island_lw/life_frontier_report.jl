# Offline only. Same day and selection interval as life_wear_393.json.
include("life_wear_audit.jl")

function frontier_terms(path)
    by_actor=Dict(a=>NamedTuple[] for a in WEAR_IDS)
    open(path) do io
        header=Tuple(Symbol.(split(readline(io),'\t')))
        for line in eachline(io)
            row=NamedTuple{header}(Tuple(split(line,'\t')))
            num(k)=parse(Float64,row[k])
            push!(by_actor[row.actor],(;priced=parse(Int,row.priced),penalized=parse(Int,row.penalized),
                unknown=num(:unknown),place_H=num(:place_H),before=num(:walk_prior),after=num(:move_mass),
                explore=row.technique=="explore",visible=num(:visible)>0,near=num(:near)>0,
                target=row.target=="1",shape=startswith(row.method,"cue:shape:") && row.action=="walk",
                bonus=num(:bonus),loss=num(:loss)))
        end
    end
    by_actor
end

# Count actual spatial coverage on one common grid for both runs.
# This is never read by the walkers' private odometry or scene estimates.
function footprint(rows)
    width=LW.SEARCH_FRONTIER_RULES.cell_lw
    Set((round(Int,r.x2/width),round(Int,(r.z2-WEAR_HOME[2])/width)) for r in rows)
end

function frontier_report(root,baseline)
    readjson(path)=JSON3.read(read(path,String))
    ref=readjson(joinpath(@__DIR__,"life_wear_393.json")).arms.normal
    summary=readjson(joinpath(root,"report.json")).frontier
    @test summary.source_sha==ref.source_sha && summary.input_sha==ref.input_sha
    @test summary.day==ref.day && summary.removed==0
    prior=readjson(joinpath(baseline,"normal","completed.json"))
    @test prior.source_sha==ref.source_sha && prior.input_sha==ref.input_sha
    previous=read_trajectory(joinpath(baseline,"normal.tsv"))
    current=read_trajectory(joinpath(root,"frontier.tsv"))
    terms=frontier_terms(joinpath(root,"frontier.tsv"))
    reach=readjson(joinpath(root,"frontier","reach_exploration.json"))
    today=readjson(joinpath(root,"frontier","day-393.json"))
    people=Dict()
    for a in WEAR_IDS
        metrics=summary.people[a]; trials=terms[a]
        @test metrics.decisions==length(trials)
        @test length(previous[a])==ref.people[a].decisions
        @test count(is_walk,previous[a])==ref.people[a].walk
        @test all(t->0<=t.unknown<=1 && t.bonus≈log1p(LW.SEARCH_FRONTIER_RULES.unknown_gain*t.unknown) &&
            t.loss≈log1p(t.place_H) && (t.priced==0 || t.explore && !t.target),trials)
        @test all(t->t.place_H==0 && t.bonus==0,filter(t->t.target,trials))
        people[a]=(;decisions=length(trials),walk=metrics.walk.n,outside_walk=metrics.outside_walk,
            crossings=metrics.crossings,radius_max=metrics.radius_max,worn=metrics.worn.n,
            previous_cells=length(footprint(previous[a])),cells=length(footprint(current[a])),
            priced=sum(t->t.priced,trials),penalized=sum(t->t.penalized,trials),
            selected_with_H=count(t->t.place_H>0,trials),selected_with_bonus=count(t->t.bonus>0,trials),
            shape_steps=count(t->t.shape,trials),shape_lower_bonus=count(t->t.shape && 0<t.unknown<1,trials),
            walk_p_before=mean(t->t.before,trials),walk_p_after=mean(t->t.after,trials),
            reachable=reach.actors[a].reachable,visible=count(t->t.visible,trials),
            near_visible=count(t->t.near,trials),near_while_exploring=count(t->t.near && t.explore && !t.target,trials),
            with_target=metrics.with_target,trips=metrics.trips,returns=metrics.returns,
            attempts=today.people[a].attempts,picked=metrics.picked)
    end
    combined(data)=length(union((footprint(data[a]) for a in WEAR_IDS)...))
    life_write(joinpath(root,"comparison.json"),(;day=summary.day,input_sha=summary.input_sha,
        source_sha=summary.source_sha,baseline="life_wear_393.json#normal",grid_lw=LW.SEARCH_FRONTIER_RULES.cell_lw,
        previous_union=combined(previous),current_union=combined(current),people))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_frontier_report.jl NEW_ROOT PREVIOUS_WEAR_ROOT")
    @testset "same start, unmasked exploration" begin
        wear_report(ARGS[1],["frontier"])
        reach=audit_wear_day(ARGS[1],"frontier")
        life_write(joinpath(ARGS[1],"frontier","reach_exploration.json"),reach)
        frontier_report(ARGS...)
    end
end
