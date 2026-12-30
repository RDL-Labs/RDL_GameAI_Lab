include("peer_tracking_fixture.jl")
Base.include(LW,joinpath(@__DIR__,"../../src/lw/decision/peer_attention.jl"))

# Only this visual adapter holds refs. The planner can ask for the same slot
# at a different resolution only after examining its anonymous coarse sample.
function attend_frame!(tracker, focus, world, heads, now; roster=ROSTER, reversed=false,
                       history=nothing, place=nothing, activities=nothing)
    coarse, sight = sight_frame(world,heads,false,now;roster,activities)
    silhouettes = sight["peers"]
    if reversed
        reverse!(coarse)
        reverse!(silhouettes)
    end
    complete = sight["coverage"] == "complete"
    function refine(j,rho)
        LW.peer_glance(silhouettes[j], world.positions, OBSERVER, heads, roster, String(rho))
    end
    rows = if focus === nothing
        LW.track_peers!(tracker,TRACK_MEMORY,coarse,now;motion=MOTION,complete)
    else
        support = history === nothing ? nothing :
            [LW.peer_support(history,place,row["activity"]) for row in silhouettes]
        LW.attend_peers!(tracker,focus,coarse,now,refine;motion=MOTION,complete,support)
    end
    rows, silhouettes
end

function attention_trace(path; depths=DEPTH, observer_yaw=0., swap_ids=false, reverse_order=false,
                         roster=crossing_roster(swap_ids),
                         focus=LW.configured_peer_contact(LW.configured_peer_tracking_memory(OBSERVER,roster)))
    world = crossing_world()
    tracker = LW.PeerTracker()
    trace = NamedTuple[]
    for step in eachindex(path)
        heads = crossing_frame!(world,path[step],depths[step];swap_ids,observer_yaw)
        rows, silhouettes = attend_frame!(tracker,focus,world,heads,step*SAMPLE_US;
                                          roster,reversed=reverse_order && iseven(step))
        @assert length(rows) == 2
        for (j,row) in pairs(rows)
            # Resolve the true name only for scoring after the entire decision.
            truth = String(roster[silhouettes[j]["ref"]]["name"])
            plan = focus === nothing ? LW.peer_hold(:no_task) : focus.decisions[j]
            push!(trace,(;step,truth,heading=row.glance.heading,bins=row.glance.bins,
                         rho=plan.rho,reason=plan.reason,candidates=plan.candidates,
                         avoided=plan.avoided_loss,cost=plan.cost,guess=row.guess,
                         confirmed=LW.confirmed_peer(row),status=row.status,H=row.rejected_H))
        end
    end
    sort!(trace;by=r->(r.step,r.truth))
    (;trace,inspections=count(r->r.reason === :inspect,trace),
      scans=tracker.scans,conflicts=tracker.conflicts)
end

function attention_sweep()
    map(-7:7) do yaw
        result = attention_trace(SWAP;observer_yaw=Float64(yaw))
        after = result.trace[7:8]
        (;yaw,correct=count(r->r.guess == r.truth,after),
          wrong=count(r->r.guess !== nothing && r.guess != r.truth,after),
          held=count(r->r.guess === nothing,after),
          verified=count(r->r.confirmed == r.truth,result.trace[11:12]),result.inspections)
    end
end
