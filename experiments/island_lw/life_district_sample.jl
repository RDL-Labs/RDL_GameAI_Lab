# Within-session check of the effective cost of human ticks. No changes to
# candidate generation or to the number of clock, plan or observation calls.
include("life_district_only.jl")

struct EndDistrictSample <: Exception end

function district_sample(path,warm,measure)
    saved=deserialize(path)
    (;run,model,acorn_decay,whole_herd,place_checks)=saved
    label=run isa DistrictRun ? "district" : "island"
    @assert run.elapsed==495 && saved.version==VERSION && 0<warm<warm+measure<DAY
    elapsed=Ref(0.)
    started=Ref(UInt64(0))
    gc_start=Ref(Base.gc_num())
    gc_end=Ref(Base.gc_num())
    trace=Any[]
    sizehint!(trace,warm+measure)
    bodies=LW.D()
    function observe_tick(stamp,w,previous,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000+1
        @assert isempty(receipts)
        push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if sec==warm
            GC.gc()
            gc_start[]=Base.gc_num()
            started[]=time_ns()
        elseif sec==warm+measure
            elapsed[]=(time_ns()-started[])/1e9
            gc_end[]=Base.gc_num()
            for a in LW.IDS
                bodies[a]=LW.bodydict(w.bodies[a])
            end
            throw(EndDistrictSample())
        end
    end
    @test_throws EndDistrictSample LW.island_life_day!(run,model;
        config=LIFE_CONFIG,positions=LIFE_STARTS,lessons=LIFE_COURSE,ecology=Deer,
        acorn_decay,whole_herd,place_checks,observe_tick,deer_enabled=false)
    @test length(trace)==warm+measure
    gc=Base.GC_Diff(gc_end[],gc_start[])
    (;trace,bodies,row=(;label,seconds=elapsed[],gc_s=gc.total_time/1e9,bytes=gc.allocd))
end

function district_samples(full,local_file;warm=180,measure=900)
    # Warm up both specializations. Release one world's arrays before the next load.
    reference=district_sample(full,warm,measure)
    work=NamedTuple[]
    for (i,path) in enumerate((local_file,full,local_file,local_file,full))
        GC.gc()
        sample=district_sample(path,warm,measure)
        @test isequal(sample.trace,reference.trace)
        @test isequal(sample.bodies,reference.bodies)
        i==1 && continue
        push!(work,sample.row)
        println(sample.row)
    end
    @test [row.label for row in work]==["island","district","district","island"]
    (;warm,measure,work)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_district_sample.jl FULL_495 LOCAL_495 NEW_OUTPUT")
    ispath(ARGS[3]) && error("choose a new result file")
    let report
        @testset "Matched first-day district ticks" begin
            report=district_samples(ARGS[1],ARGS[2])
        end
        life_write(ARGS[3],report)
    end
end
