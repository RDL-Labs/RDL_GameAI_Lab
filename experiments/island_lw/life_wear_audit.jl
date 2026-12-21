# Geometry and remembered parent decisions, offline only. Use trusted checkpoints.
include("life_continue.jl")
include("life_wear_report.jl")

function audit_wear_day(root,arm)
    folder=joinpath(root,arm)
    day=JSON3.read(read(joinpath(folder,"completed.json"),String)).lastday
    input=JSON3.read(read(joinpath(folder,"input.json"),String))
    state=deserialize(joinpath(folder,"joined-$day.jls")).state
    base_s=(length(state[:daily])-1)*DAY
    available=[(Float64(f.x),Float64(f.z)) for (i,f) in enumerate(input.scene.food) if state[:stock][i]>0]
    data=read_trajectory(joinpath(root,arm*".tsv"))
    actors=Dict()
    for a in WEAR_IDS
        rows=data[a]
        # Stock does not increase between dawn and end of day. Using sites
        # still stocked at day end gives a lower bound on reachable opportunities.
        reachable=Int[]
        for r in rows
            p=(r.x,r.z)
            any(q->hypot((q.-p)...)<=1.25 &&
                !any(o->LW.segment_hit(p,q,o,0.),state[:w].obstacles),available) &&
                push!(reachable,r.sec)
        end
        ac=state[:mb_maps][a]["acquisition"]
        # Only the latest 64 decisions survive. Empty history here is not
        # evidence that there was no earlier decision.
        decisions=[(;sec=d["us"]÷1_000_000-base_s,choice=d["choice"],n=length(d["candidates"]),reason=d["review_reason"])
            for d in ac["records"] if 0<=d["us"]÷1_000_000-base_s<8640]
        events=filter(e->get(e,"actor",nothing)==a,state[:events])
        tally=zeros(Int,3)
        for i in eachindex(events)
            e=events[i]
            startswith(something(get(e,"method",nothing),""),"cue:surface:worn_ground:") || continue
            get(e,"purpose_family",nothing)=="food" && e["status"]=="performed" && e["action"]=="scan" || continue
            start=e["us"]÷1_000_000-base_s
            stop=i==length(events) ? DAY : events[i+1]["us"]÷1_000_000-base_s
            for (k,interval) in enumerate(((0,60),(60,8640),(8640,DAY)))
                tally[k]+=max(0,min(stop,interval[2])-max(start,interval[1]))
            end
        end
        @test tally[2]==count(is_worn,rows)
        actors[a]=(;reachable=length(reachable),first_reach=isempty(reachable) ? nothing : first(reachable),
            decisions,worn_by_phase=tally)
        println(a," reach ",length(reachable)," first ",actors[a].first_reach,
            " decisions ",length(decisions)," first ",first(decisions,min(length(decisions),2)))
    end
    homes=LW.personal_houses(input.scene,LW.IDS)
    torches=LW.camp_torches(input.scene,homes)
    (;day,available=length(available),actors,torches)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("life_wear_audit.jl ROOT ARM ...")
    @testset "final stock and observed choices" begin
        for arm in ARGS[2:end]
            println(arm)
            report=audit_wear_day(ARGS[1],arm)
            life_write(joinpath(ARGS[1],arm,"reach_exploration.json"),report)
            GC.gc()
        end
    end
end
