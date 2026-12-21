# Offline only. The old run may have ten complete daily logs but no final
# archive. Only the new (deer-free) archive is loaded and checked for resume.
include("life_summer_report.jl")

# Calendar intervals only. People can return or sleep at different times.
function summer_phase_times(dir,days)
    starts=Dict{Tuple{Int,String},Float64}()
    for line in eachline(joinpath(dir,"progress.jsonl"))
        p=JSON3.read(line)
        starts[p.day,p.stage]=p.elapsed_s
    end
    result=zeros(4)
    for day in days
        total=JSON3.read(read(joinpath(dir,"day-$day.json"),String)).elapsed_s
        bounds=[0.,starts[day,"exploration"],starts[day,"return"],starts[day,"night"],total]
        @test issorted(bounds)
        result .+= diff(bounds)
    end
    (;dawn=result[1],exploration=result[2],return_phase=result[3],night_and_close=result[4])
end

function compare_summer(source,with_deer,without_deer)
    logrow(dir,file)=JSON3.read(read(joinpath(dir,file),String),Dict{String,Any})
    baseline=logrow(with_deer,"started.json")
    trial=logrow(without_deer,"started.json")
    @test pop!(baseline,"deer_enabled",true) === true
    @test pop!(trial,"deer_enabled") === false
    @test baseline==trial
    before=summer_report(with_deer)
    after=summer_report(without_deer)
    @test before.source_sha==after.source_sha==bytes2hex(open(sha256,source))
    @test before.input_sha==after.input_sha
    @test after.completed_file && after.checkpoint_file
    done=logrow(without_deer,"completed.json")
    @test !done["deer_enabled"] && done["days"]==trial["days"] && done["lastday"]==after.lastday
    @test done["input_sha"]==after.input_sha && done["elapsed_s"]≈after.elapsed_s
    # Read only trusted local archives with the same Julia version as the run.
    joined=deserialize(joinpath(without_deer,"joined-$(after.lastday).jls"))
    input=JSON3.read(read(joinpath(without_deer,"input.json"),String))
    @test LW.island_life_check_resume(joined,input,Deer)==trial["days"]
    @test !joined.island.deer_enabled && joined.island.nutrition===nothing
    original=deserialize(source).run.trial.island_run.herd
    final=joined.saved.run.trial.island_run.herd
    @test original.rng==final.rng && original.alive==final.alive
    @test all(k->isequal(getproperty(original.animals,k),getproperty(final.animals,k)),
              (:counts,:x,:z,:energy))
    daily=map(after.firstday:after.lastday) do day
        old=logrow(with_deer,"day-$day.json")
        new=logrow(without_deer,"day-$day.json")
        old_s=pop!(old,"elapsed_s")
        new_s=pop!(new,"elapsed_s")
        active=pop!(old,"deer")
        nearby=pop!(old,"deer_seconds")
        @test pop!(new,"deer")==0
        @test pop!(new,"deer_seconds")==0
        # Compare each person's daily report including individual pickup
        # times, positions, end-of-day body and all action counters.
        changed=[a for a in LW.IDS if !isequal(old["people"][a],new["people"][a])]
        fields=sort!([k for k in union(keys(old),keys(new))
                      if !haskey(old,k) || !haskey(new,k) || !isequal(old[k],new[k])])
        actors=values(new["people"])
        actions(key)=sum(get(p["actions"],key,0) for p in actors)
        (;day,old_s,new_s,active,nearby,changed,fields,walk=actions("walk"),scan=actions("scan"),
            food_returns=sum(p["food_returns"] for p in actors),
            fruit_picked=sum(values(new["fruit_by_actor"])),fruit_returned=length(new["fruit_arrivals"]))
    end
    function elapsed(rows)
        with_s=sum(r.old_s for r in rows)
        without_s=sum(r.new_s for r in rows)
        (;with_s,without_s,saved_s=with_s-without_s,reduction_pct=100*(with_s-without_s)/with_s,
            faster_days=count(r->r.new_s<r.old_s,rows))
    end
    days=after.firstday+1:after.lastday
    phases=(with_deer=summer_phase_times(with_deer,days),without_deer=summer_phase_times(without_deer,days))
    (;seed=after.seed,source_sha=after.source_sha,input_sha=after.input_sha,initial_deer=count(original.alive),
        all_days=elapsed(daily),after_entry=elapsed(daily[2:end]),phases,daily,after.harvest,after.arrivals,after.people)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_summer_compare.jl EVE_JLS WITH_DEER_DIR WITHOUT_DEER_DIR NEW_REPORT_JSON")
    let report
        @testset "Summer comparison, fruit ledgers and human-only resume" begin
            report=compare_summer(ARGS[1:3]...)
        end
        life_write(ARGS[4],report)
        println(report.all_days," after entry ",report.after_entry)
    end
end
