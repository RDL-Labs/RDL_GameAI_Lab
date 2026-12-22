# Same trusted checkpoint, one process. Use a frozen pre-change file to keep
# the reference independent of the implementation under test.
include("life_scan_sweeps.jl")
const use_full_sort=Ref(true)
const detailed_queue_probe=length(ARGS)==3
const popped=Any[]
const built_paths=Any[]
function compare_return_queues(root,oldfile)
    detailed_queue_probe && instrument_sweeps(root)
    file=joinpath(root,"src/lw/learning/mb_return_outlook.jl")
    header="function mb_return_outlook!(s,now)"
    before=detailed_queue_probe ? instrument_outlook(readlines(oldfile)) : read(oldfile,String)
    old=first(split(before,"function mb_return_estimate(";limit=2))
    @assert occursin("sort!(queue,by=x->(x.cost,x.node,x.path_key))",old)
    code=replace(old,header=>"function previous_outlook!(s,now)")*
        replace(read(file,String),header=>header*"\n    Main.use_full_sort[] && return previous_outlook!(s,now)")
    detailed_queue_probe || return write(file,code)
    pop="item=popfirst!(queue);"
    finish="Main.finish_sweep!(8,sweep_size,sweep_size,sweep_start)"
    @assert count(pop,code)==count(finish,code)==2
    write(file,replace(code,pop=>pop*"push!(Main.popped,item);",
        finish=>finish*"\n    push!(Main.built_paths,(paths,outgoing))"))
end

function replay_return_queue(path,input,baseline,warm,measure)
    use_full_sort[]=baseline
    empty!(popped);empty!(built_paths)
    joined=deserialize(path)
    @test !joined.island.deer_enabled && LW.island_life_check_resume(joined,input,Deer)==10
    s=joined.state
    first_event=length(s[:events])+1
    trace=Any[]
    started=Ref(UInt64(0))
    elapsed=Ref(0.)
    gc_start=Ref(Base.gc_num())
    gc_stop=Ref(Base.gc_num())
    final=Ref{Any}()
    function observe(stamp,w,previous,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000+1
        detailed_queue_probe && push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if sec==warm
            fill!(sweep_totals,0)
            GC.gc()
            gc_start[]=Base.gc_num()
            started[]=time_ns()
        elseif sec==warm+measure
            elapsed[]=(time_ns()-started[])/1e9
            gc_stop[]=Base.gc_num()
            final[]=(;activity,cargo,inventory=w.inventory,bodies=map(a->LW.bodydict(w.bodies[a]),LW.IDS))
            throw(SweepEnd())
        end
    end
    @test_throws SweepEnd LW.island_life_continue!(joined,input;ecology=Deer,observe_tick=observe)
    @test elapsed[]>0
    detailed_queue_probe && @test length(trace)==warm+measure && sweep_totals[1,5]==measure
    gc=Base.GC_Diff(gc_stop[],gc_start[])
    report=(;method=baseline ? "full" : "merge",elapsed_s=elapsed[],allocated=gc.allocd,gc_s=gc.total_time/1e9)
    if detailed_queue_probe
        report=(;report...,
            outlook_s=sweep_totals[4,8]/1e9,search_s=sweep_totals[4,11]/1e9,queue_s=sum(sweep_totals[4,12:13])/1e9,
            builds=sweep_totals[1,8],expanded=sweep_totals[2,11],grew=sweep_totals[1,12],
            unchanged=sweep_totals[1,13],trimmed=sum(sweep_totals[3,12:13]))
    end
    events=s[:events][first_event:end]
    rng=Dict((a,k)=>v.rng for a in LW.IDS for (k,v) in s[:loops][a])
    outlook=map(a->get(s[:mb_maps][a],"return_outlook",nothing),LW.IDS)
    evidence=(;events,rng,outlook,final=final[],stock=s[:stock],stores=s[:stores],yaw=s[:yaw],counts=s[:counts])
    if detailed_queue_probe
        evidence=(;evidence...,trace,work=copy(sweep_totals[1:3,:]),pops=copy(popped),builds=copy(built_paths))
    end
    (;report,evidence)
end

function compare_506(oldfile,dir,out;warm=180,measure=600)
    ispath(out) && error("use a new output file")
    path=joinpath(dir,"joined-505.jls")
    source_sha=bytes2hex(open(sha256,path))
    input_path=joinpath(dir,"input.json")
    input_sha=bytes2hex(open(sha256,input_path))
    original=JSON3.read(read(joinpath(@__DIR__,"life_scan_496_497_506.json"),String))
    @test original.followup.source_sha==source_sha && original.input_sha==input_sha
    input=JSON3.read(read(input_path,String))
    rows=NamedTuple[]
    reference=nothing
    for baseline in (true,false,false,true)
        trial=replay_return_queue(path,input,baseline,warm,measure)
        if reference===nothing
            reference=trial.evidence
            detailed_queue_probe && @test trial.report.builds>0 && trial.report.trimmed>0
        else
            for k in keys(reference)
                @test isequal(reference[k],trial.evidence[k])
            end
        end
        push!(rows,trial.report)
        println(last(rows))
        flush(stdout)
    end
    @test source_sha==bytes2hex(open(sha256,path))
    life_write(out,(;day=506,warm,measure,source_sha,input_sha,reference_sha=bytes2hex(open(sha256,oldfile)),
        seed=input.config.seed,actors=LW.IDS,matched=keys(reference),
        pops_including_warm=detailed_queue_probe ? length(reference.pops) : nothing,
        builds_including_warm=detailed_queue_probe ? length(reference.builds) : nothing,
        events_including_warm=length(reference.events),rows))
end

if abspath(PROGRAM_FILE)==@__FILE__
    detailed_queue_probe || (length(ARGS)==4 && ARGS[4]=="--plain") ||
        error("life_return_queue_compare.jl OLD_MB_RETURN_OUTLOOK_JL NO_DEER_DIR NEW_REPORT [--plain]")
    load_life_probe(Pair{String,String}[];before_load="compare_return_queues(trial_root,ARGS[1])\n")
    include("life_summer.jl")
    @testset "Return queue replay" compare_506(ARGS[1:3]...)
end
