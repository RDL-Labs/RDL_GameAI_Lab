# Offline audit: compare human records, local soil and acorns. The population
# outside the district and the island-wide acorn balance have no local peer.
include("life_window_ten_days.jl")
include("life_district_only.jl")

function check_district_states(full,local_dir,day,input)
    readsave(dir)=deserialize(joinpath(dir,"joined-$day.jls"))
    old,new=readsave(full),readsave(local_dir)
    @test new.saved.run isa DistrictRun
    @test !old.island.deer_enabled && !new.island.deer_enabled
    @test LW.island_life_check_resume(new,input,Deer)==10
    check_human_ground_save(old,new,day)
    ground=Deer.ground_forage(old.saved.model.forage)
    district=new.saved.model.forage
    ids=[LW.island_cell_from_district(input.scene.landscape,
        LW.district_center(input.scene.landscape,k)) for k in eachindex(input.scene.landscape.surface)]
    @test issetequal(keys(district.vegetation.cells),ids)
    @test all(k->isequal(ground.vegetation.cells[k],district.vegetation.cells[k]),ids)
    @test issetequal(new.saved.acorn_decay.cells,filter(k->haskey(ground.acorns.patches,k),ids))
    @test all(k->ground.acorns.patches[k].remaining==district.acorns.patches[k].remaining,
        new.saved.acorn_decay.cells)
    (;events=length(new.state[:events]),cells=length(ids),patches=length(new.saved.acorn_decay.cells))
end

function compare_district(full,local_dir)
    loadrow(dir,name)=JSON3.read(read(joinpath(dir,"$name.json"),String),Dict{String,Any})
    before=loadrow(full,"started")
    after=loadrow(local_dir,"started")
    full_sha=pop!(before,"source_sha")
    local_sha=pop!(after,"source_sha")
    @test before==after && !after["deer_enabled"] && after["days"]==10 && after["firstday"]==496
    @test full_sha!=local_sha
    old=summer_report(full)
    new=summer_report(local_dir)
    @test old.input_sha==new.input_sha
    for (dir,run) in ((full,old),(local_dir,new))
        done=loadrow(dir,"completed")
        @test run.completed_file && run.checkpoint_file && !done["deer_enabled"]
        @test done["days"]==10 && done["lastday"]==505 && done["firstday"]==496
        @test done["input_sha"]==run.input_sha && done["source_sha"]==run.source_sha
        @test done["elapsed_s"]≈run.elapsed_s
    end
    days=new.firstday:new.lastday
    daily=map(days) do day
        a,b=loadrow(full,"day-$day"),loadrow(local_dir,"day-$day")
        before_s,after_s=pop!(a,"elapsed_s"),pop!(b,"elapsed_s")
        @test isequal(a,b)
        (;day,before_s,after_s,picked=sum(p["picked"] for p in values(b["people"])),
          walk=sum(get(p["actions"],"walk",0) for p in values(b["people"])),
          scan=sum(get(p["actions"],"scan",0) for p in values(b["people"])))
    end
    input=JSON3.read(read(joinpath(local_dir,"input.json"),String))
    audited=check_district_states(full,local_dir,last(days),input)
    phases=(before=summer_phase_times(full,days[2:end]),after=summer_phase_times(local_dir,days[2:end]))
    (;full_sha,local_sha,new.input_sha,new.seed,new.actors,all_days=window_durations(daily),
        after_entry=window_durations(daily[2:end]),phases,daily,new.harvest,new.arrivals,audited)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_district_compare.jl FULL_DIR LOCAL_DIR NEW_REPORT")
    ispath(ARGS[3]) && error("choose a new report path")
    let report
        @testset "Whole island and local district: 10 days" begin
            report=compare_district(ARGS[1],ARGS[2])
        end
        life_write(ARGS[3],report)
        println(report.all_days," after entry ",report.after_entry)
    end
end
