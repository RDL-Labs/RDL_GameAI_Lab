# Short ordinary LW days, no fishing sites, no scripted movement or pickup.
# Check the receipts after actual execution, not just acquisition_result! in isolation.
using Test
include("../../src/lw/LW.jl")

function gathering_day(food)
    seed=97
    scene=merge(LW.native_scene(seed),(
        positions=[[.2*(i-2),4.] for i in eachindex(LW.IDS)],
        reserve=fill(100.,length(LW.IDS)),initial_inventory=zeros(Int,length(LW.IDS)),
        home=[0.,4.],personal_houses=false,obstacles=Any[],low_obstacles=Any[],
        ground_patches=Any[],hazards=Any[],food=food))
    clock=merge(LW.native_clock(),(day_us=60_000_000,
        phase_boundaries_us=[0,40_000_000,50_000_000,60_000_000],
        quiet_night_us=55_000_000,sleep_rest_us=5_000_000))
    LW.lw_day(scene,clock;basic_loop=true,landmark_routes=true,mb_simulation=true,choice_seed=seed)
end

@testset "No fishing sites: ordinary exploration and pickup reach the MB" begin
    empty_day=gathering_day(Any[])
    for actor in LW.IDS
        events=filter(e->e["actor"]==actor,empty_day["events"])
        seconds=0
        for (i,event) in pairs(events)
            event["purpose_family"]=="food" && event["action"] in ("walk","run","scan") || continue
            stop=i==length(events) ? empty_day["ended_us"] : events[i+1]["us"]
            seconds+=(stop-event["us"])÷1_000_000
        end
        @test seconds>0
        methods=empty_day["mb_map"][actor]["acquisition"]["methods"]
        @test methods["explore"]["elapsed"]==seconds
        @test methods["explore"]["completed"]==0
    end

    nearby=gathering_day(Any[(x=0.,z=4.6,stock=12)])
    picked=nearby["initial_food"]-nearby["ground"]
    @test picked>0
    @test sum(get(get(m["acquisition"]["methods"],"pickup",LW.D()),"completed",0)
              for m in values(nearby["mb_map"]))==picked
    # Selection records are bounded. This short run fits in the log. An
    # unchanged action need not emit an event at the instant of the draw.
    for actor in LW.IDS
        events=filter(e->e["actor"]==actor,nearby["events"])
        times=[e["us"] for e in events]
        records=nearby["mb_map"][actor]["acquisition"]["records"]
        @test !isempty(records)
        @test any(e->e["purpose_family"]=="home",events)
        @test all(r->events[searchsortedlast(times,r["us"])]["purpose_family"]=="food",records)
    end
end
