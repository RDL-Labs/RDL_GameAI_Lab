# Offline comparison of two completed, trusted summer runs, both deer-free.
# Use the original day timings. Loading and auditing the saves is untimed.
include("life_summer_compare.jl")
include("life_ground_compare.jl")

function window_durations(rows)
    before_s=sum(r.before_s for r in rows)
    after_s=sum(r.after_s for r in rows)
    (;before_s,after_s,saved_s=before_s-after_s,reduction_pct=100*(1-after_s/before_s),
        faster_days=count(r->r.after_s<r.before_s,rows))
end

function compare_window_life(before,after)
    realpath(before)!=realpath(after) || error("two different summer runs required")
    loadrow(dir,name)=JSON3.read(read(joinpath(dir,"$name.json"),String),Dict{String,Any})
    start=loadrow(before,"started")
    @test start==loadrow(after,"started")
    @test !start["deer_enabled"] && start["days"]==10
    old=summer_report(before)
    new=summer_report(after)
    @test old.input_sha==new.input_sha
    @test old.source_sha==new.source_sha
    for (dir,r) in ((before,old),(after,new))
        @test r.completed_file && r.checkpoint_file
        done=loadrow(dir,"completed")
        @test !done["deer_enabled"] && done["days"]==start["days"]
        @test (done["firstday"],done["lastday"])==(r.firstday,r.lastday)
        @test done["input_sha"]==r.input_sha && done["source_sha"]==r.source_sha
        @test done["elapsed_s"]≈r.elapsed_s
        @test done["fruit_picked"]==sum(values(r.harvest))
        @test done["fruit_returned"]==sum(values(r.arrivals))
    end
    days=new.firstday:new.lastday
    totals=Dict{String,Int}()
    daily=map(days) do day
        a,b=loadrow(before,"day-$day"),loadrow(after,"day-$day")
        before_s,after_s=pop!(a,"elapsed_s"),pop!(b,"elapsed_s")
        @test b["day"]==day && b["deer"]==b["deer_seconds"]==0
        @test isequal(a,b)
        people=values(b["people"])
        actions=Dict{String,Int}()
        for p in people
            mergewith!(+,actions,p["actions"])
        end
        mergewith!(+,totals,actions)
        (;day,before_s,after_s,walk=get(actions,"walk",0),scan=get(actions,"scan",0),
            attempts=sum(p["attempts"] for p in people),picked=sum(p["picked"] for p in people),
            food_returns=sum(p["food_returns"] for p in people),
            after_pickup=sum(p["after_pickup"] for p in people),
            fruit_picked=sum(values(b["fruit_by_actor"])),fruit_returned=length(b["fruit_arrivals"]))
    end
    @test sum(values(totals))==length(LW.IDS)*DAY*length(days)
    # Compare events, home activity, stock, positions, body, meals, loop
    # RNGs and frozen herd. Report file identity separately: serialization
    # order may differ across Julia builds even with matching behavior.
    check_ground_save(before,after,new.lastday)
    digest(dir)=bytes2hex(open(sha256,joinpath(dir,"joined-$(new.lastday).jls")))
    final_sha=(before=digest(before),after=digest(after))
    followup=days[2:end]
    phases=(before=summer_phase_times(before,followup),after=summer_phase_times(after,followup))
    (;new.seed,new.source_sha,new.input_sha,final_sha,new.actors,all_days=window_durations(daily),
        after_entry=window_durations(daily[2:end]),phases,daily,actions=totals,
        new.harvest,new.arrivals,new.people)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_window_ten_days.jl BASELINE_DIR WINDOW_DIR NEW_JSON")
    let report
        @testset "Summer / dynamic windows, matched days and final saves" begin
            report=compare_window_life(ARGS[1],ARGS[2])
        end
        life_write(ARGS[3],report)
        println(report.all_days," after entry ",report.after_entry)
    end
end
