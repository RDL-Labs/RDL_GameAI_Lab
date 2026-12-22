# Win64. Reconstruct a local runtime from the *same* joined day-500 save.
# The day-495 district supplies only static terrain and the ten verified skies.
include("life_district_world_cost.jl")

# The CPU numbers are host-specific. Read CPU set records from processor
# group zero, the only group used here, rather than inferring class by ID.
function field_cpu_classes()
    @assert Sys.iswindows() && Sys.CPU_THREADS<=64
    needed=Ref{UInt32}(0)
    query(buf,size)=ccall((:GetSystemCpuSetInformation,"kernel32"),stdcall,Cint,
        (Ptr{UInt8},UInt32,Ref{UInt32},Ptr{Cvoid},UInt32),buf,size,needed,C_NULL,0)
    query(C_NULL,0)
    raw=zeros(UInt8,needed[])
    @assert query(raw,length(raw))!=0
    classes=Dict{Int,Int}()
    offset=0
    while offset<needed[]
        size,kind=reinterpret(UInt32,raw[offset+1:offset+8])
        @assert size>=8 && offset+size<=needed[]
        if kind==0 && size>=19 && raw[offset+13]==raw[offset+14]==0
            classes[raw[offset+15]]=raw[offset+19]
        end
        offset+=Int(size)
    end
    classes
end

function crop_fifth_day!(joined,local_file)
    full=joined.saved
    district=deserialize(local_file)
    @assert full.version==district.version==VERSION && district.run.elapsed==495
    @assert full.run.elapsed==500 && !joined.island.deer_enabled
    district.run.elapsed=full.run.elapsed
    district.run.trial.island_run.herd.tick=joined.island.tick
    source=Deer.ground_forage(full.model.forage)
    target=district.model.forage
    target.vegetation.day=source.vegetation.day
    for k in keys(target.vegetation.cells)
        target.vegetation.cells[k]=source.vegetation.cells[k]
    end
    decay=district.acorn_decay
    keep=findall(k->haskey(target.acorns.patches,k),full.acorn_decay.cells)
    @assert full.acorn_decay.cells[keep]==decay.cells
    empty!(decay.falls)
    for fall in full.acorn_decay.falls
        push!(decay.falls,Deer.AcornFall(fall.day,fall.quantity[keep],fall.life[keep]))
    end
    for k in decay.cells
        target.acorns.patches[k]=deepcopy(source.acorns.patches[k])
    end
    target.acorns.day=source.acorns.day
    picked=LW.island_acorns_picked(joined.local_food)
    target.acorns.fallen=picked+sum(p->p.remaining,values(target.acorns.patches))
    ledger=(;Deer.acorn_balance(target.acorns;picked)...,picked)
    @assert ledger.remaining≈sum(f->sum(f.quantity),decay.falls;init=0.)
    merge(joined,(saved=district,island=merge(joined.island,(acorns=ledger,))))
end

function field_cpu_seconds()
    thread=ccall((:GetCurrentThread,"kernel32"),stdcall,Ptr{Cvoid},())
    start,finish,kernel,user=ntuple(_->Ref(UInt64(0)),4)
    ok=ccall((:GetThreadTimes,"kernel32"),stdcall,Cint,
        (Ptr{Cvoid},Ref{UInt64},Ref{UInt64},Ref{UInt64},Ref{UInt64}),thread,start,finish,kernel,user)
    @assert ok!=0
    (kernel[]+user[])/1e7
end

struct FieldStop <: Exception end

function field_sample(path,input,warm,measure)
    joined=deserialize(path)
    @test LW.island_life_check_resume(joined,input,Deer)==5
    label=joined.saved.run isa DistrictRun ? "district" : "island"
    metrics=Dict(a=>life_day_metrics() for a in LW.IDS)
    fruit=Dict{String,NamedTuple}()
    arrivals=Dict{String,NamedTuple}()
    actor_state=joined.state
    first_event=length(actor_state[:events])+1
    trace=Any[]
    sizehint!(trace,warm+measure)
    function snapshot()
        (;cpu=test_cpu(),cpu_s=field_cpu_seconds(),gc=Base.gc_num(),wall=time_ns())
    end
    marks=fill(snapshot(),4)
    function progress(stage,us)
        if stage=="orientation"
            marks[2]=snapshot()
        end
    end
    function observe_tick(stamp,w,previous,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000+1
        life_measure!(metrics,joined.trips,stamp,w,previous,receipts,activity,cargo)
        summer_receipts!(fruit,arrivals,stamp,receipts,activity,cargo)
        push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if sec==warm
            marks[3]=snapshot()
        elseif sec==warm+measure
            marks[4]=snapshot()
            throw(FieldStop())
        end
    end
    GC.gc() # Drop prior replay before dawn. No forced collection between ticks.
    live=Base.gc_live_bytes()
    marks[1]=snapshot()
    @test_throws FieldStop LW.island_life_continue!(joined,input;ecology=Deer,progress,observe_tick)
    @test length(trace)==warm+measure
    @test issorted(map(x->x.wall,marks))
    @test all(x->x.cpu==marks[1].cpu,marks)
    function interval(i)
        a,b=marks[i],marks[i+1]
        gc=Base.GC_Diff(b.gc,a.gc)
        (;wall_s=(b.wall-a.wall)/1e9,cpu_s=b.cpu_s-a.cpu_s,bytes=gc.allocd,
            gc_s=gc.total_time/1e9,collections=gc.pause,full_sweeps=gc.full_sweep)
    end
    report=(;label,cpu=marks[1].cpu,live,dawn=interval(1),first_ticks=interval(2),field=interval(3))
    world=actor_state[:w]
    evidence=(;trace,events=actor_state[:events][first_event:end],metrics,
        bodies=map(a->LW.bodydict(world.bodies[a]),LW.IDS),inventory=world.inventory,
        stock=actor_state[:stock],stores=actor_state[:stores],yaw=actor_state[:yaw],
        rng=Dict((a,k)=>loop.rng for a in LW.IDS for (k,loop) in actor_state[:loops][a]))
    (;report,evidence)
end

function district_field_cost(dir,local_file,cpus;warm=600,measure=600)
    @assert length(cpus)==2 && allunique(cpus)
    classes=field_cpu_classes()
    @assert all(cpu->haskey(classes,cpu),cpus)
    original=joinpath(dir,"joined-500.jls")
    input_path=joinpath(dir,"input.json")
    signature(path)=bytes2hex(open(sha256,path))
    hashes=map(signature,(original,local_file,input_path))
    input=JSON3.read(read(input_path,String))
    baseline=JSON3.read(read(joinpath(@__DIR__,"life_district_only_496_505.json"),String))
    completed=JSON3.read(read(joinpath(dir,"completed.json"),String))
    @assert completed.source_sha==baseline.full_sha && hashes[2]==baseline.local_sha
    @assert hashes[3]==completed.input_sha==baseline.input_sha
    rows=NamedTuple[]
    mktempdir() do temp
        district=joinpath(temp,"local-500.jls")
        serialize(district,crop_fifth_day!(deserialize(original),local_file))
        # Warm both dispatch paths separately, then mirror map and CPU order.
        on_test_cpu(first(cpus)) do
            for path in (original,district)
                field_sample(path,input,60,120)
            end
        end
        println("Warmup complete")
        flush(stdout)
        reference=nothing
        order=((cpus[1],original),(cpus[1],district),(cpus[2],district),(cpus[2],original))
        for (cpu,path) in (order...,reverse(order)...)
            sample=on_test_cpu(cpu) do
                field_sample(path,input,warm,measure)
            end
            @test sample.report.cpu==cpu
            if reference===nothing
                reference=sample.evidence
            else
                for key in keys(reference)
                    @test isequal(sample.evidence[key],reference[key])
                end
            end
            push!(rows,sample.report)
            println(sample.report)
            flush(stdout)
        end
        @test hashes==map(signature,(original,local_file,input_path))
        (;day=501,warm,measure,hashes,processor=Sys.CPU_NAME,
            efficiency_classes=[(;cpu,efficiency_class=classes[cpu]) for cpu in sort!(collect(keys(classes)))],
            matched=keys(reference),events=length(reference.events),rows)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_district_field_cost.jl FIRST5_DIR DISTRICT_495 CPU_PAIR_CSV NEW_REPORT")
    ispath(ARGS[4]) && error("choose a new report file")
    let report
        @testset "Day 501 matched field costs" begin
            report=district_field_cost(ARGS[1],ARGS[2],parse.(Int,split(ARGS[3],',')))
        end
        life_write(ARGS[4],report)
    end
end
