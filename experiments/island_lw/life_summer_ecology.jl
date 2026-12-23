# Control for run-to-run variation. Use the same island callbacks with
# empty human plans. Includes the shared clock, vegetation and surveying
# the district for deer. No human cognition, pickup or participant logs.
include("life_summer.jl")

function empty_plans_day!(saved,land,firstday,deer_enabled)
    (;run,model,whole_herd,acorn_decay,place_checks)=saved
    herd=run.trial.island_run.herd
    nearby=Ref(0)
    function clock_only(settings,clock,joined_us)
        life=(;run,settings,ecology=Deer,deer_enabled,progress=nothing,nearby,
            previous=Dict{Int,NamedTuple}(),receipts=NamedTuple[],patches=Deer.AcornPatch[],unavailable=Ref(0))
        plans=LW.D()
        samples=NamedTuple[]
        stock=Int[]
        for _ in 1:DAY
            empty!(samples)
            stamp=LW.lw_tick_time(clock,herd.tick*1_000_000,joined_us)
            LW.island_life_motion!(samples,life,land,stamp)
            LW.island_life_step!(life,stamp,nothing,nothing,stock,plans)
        end
        0.
    end
    row=LW.island_day!(run,model;day=run.elapsed+1,acorn_decay,place_checks,whole_herd,
        joined_day=firstday,ecology=Deer,human_day=clock_only,deer_enabled)
    (;row.day,row.alive,deer_seconds=nearby[])
end

function measure_ecology(source,header,deer_enabled,days)
    saved=deserialize(source)
    @assert saved.version==VERSION && saved.run.elapsed+1==header.firstday
    anchor=Tuple(get(header,:anchor,SUMMER_CAMPS.east))
    window=LW.island_observation_window(saved.run.trial.island_run,saved.model.forage;anchor,deer_enabled)
    GC.gc()
    rows=map(1:days) do _
        t=@timed empty_plans_day!(saved,window.landscape,header.firstday,deer_enabled)
        (;t.value...,elapsed_s=t.time,gc_s=t.gctime,bytes=t.bytes)
    end
    (;deer_enabled,elapsed_s=sum(r.elapsed_s for r in rows),rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_summer_ecology.jl EVE_JLS SUMMER_DIR NEW_REPORT_JSON")
    let source=ARGS[1],header=JSON3.read(read(joinpath(ARGS[2],"started.json"),String))
        @assert header.source_sha==bytes2hex(open(sha256,source))
        # Warm both modes, then start each measurement from the original file.
        for mode in (true,false)
            measure_ecology(source,header,mode,1)
        end
        trials=[measure_ecology(source,header,mode,header.days) for mode in (true,false,false,true)]
        println("Island only (deer on/off/off/on) ",[t.elapsed_s for t in trials])
        life_write(ARGS[3],(;header.source_sha,header.firstday,header.days,trials))
    end
end
