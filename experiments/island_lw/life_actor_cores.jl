# Windows-only day 501 experiment. Keep the installed source and the saved
# world untouched. Both schedules use the same time boundary and observer.
using SHA, Test
include("life_probe_copy.jl")

const actor_parallel=Ref(false)
const actor_cpus=[2,0,1,3] # A on the serial controller, B/C/D on the other P cores
const actor_stages=(:terrain,:movement,:landmarks,:decision)
const actor_visits=zeros(Int,4,4)
const actor_ns=zeros(UInt64,4,4)
const actor_phase_ns=zeros(UInt64,4)
const actor_occupancy=zeros(Int,5)

function actor_affinity(mask)
    thread=ccall((:GetCurrentThread,"kernel32"),stdcall,Ptr{Cvoid},())
    prior=ccall((:SetThreadAffinityMask,"kernel32"),stdcall,UInt,(Ptr{Cvoid},UInt),thread,mask)
    iszero(prior) && error("cannot set benchmark affinity")
    prior
end
function with_actor_cores(f)
    @assert Sys.iswindows() && Threads.nthreads(:default)==4 && Threads.nthreads(:interactive)==0
    @assert Threads.threadid()==1 && length(unique(actor_cpus))==4
    classes=field_cpu_classes()
    @assert all(cpu->classes[cpu]==maximum(values(classes)),actor_cpus)
    previous_masks=zeros(UInt,4)
    try
        Threads.@threads :static for i in 1:4
            @assert Threads.threadid()==i
            previous_masks[i]=actor_affinity(UInt(1)<<actor_cpus[i])
            @assert test_cpu()==actor_cpus[i]
        end
        f()
    finally
        Threads.@threads :static for i in 1:4
            !iszero(previous_masks[i]) && actor_affinity(previous_masks[i])
        end
    end
end

# Exactly one permanent Julia thread per actor, including when only a subset
# thinks. No thread writes a shared Dict. Throw away this replay on any error.
function actor_batch(f,thinking,stage)
    stage==4 && (actor_occupancy[1+length(thinking)]+=1)
    rows=Vector{Any}(undef,4)
    if !isempty(thinking)
        before=time_ns()
        Threads.@threads :static for i in 1:4
            actor=LW.IDS[i]
            if actor in thinking
                @assert Threads.threadid()==i && test_cpu()==actor_cpus[i]
                t=time_ns()
                rows[i]=f(actor)
                actor_ns[i,stage]+=time_ns()-t
                actor_visits[i,stage]+=1
            end
        end
        actor_phase_ns[stage]+=time_ns()-before
    end
    Dict{String,Any}(actor=>rows[i] for (i,actor) in pairs(LW.IDS) if actor in thinking)
end

# A do block in the large day function would otherwise close over every
# scratch name also assigned outside the block (plan, target, view, ...).
function actor_locals(text)
    names=Set{Symbol}()
    function collect_lhs(lhs)
        lhs isa Symbol && push!(names,lhs)
        lhs isa Expr && lhs.head==:tuple && foreach(collect_lhs,lhs.args)
    end
    function walk(ex)
        ex isa Expr || return
        ex.head in (:tuple,:parameters,:generator,:comprehension,:(->),:quote) && return
        ex.head==:(=) && collect_lhs(ex.args[1])
        foreach(walk,ex.args)
    end
    walk(Meta.parse("begin\n"*text*"\nend"))
    "local "*join(sort!(collect(names)),",")
end

# Only this exact source and saved scenario are supported. Copy the existing
# bodies instead of maintaining an independent implementation of cognition.
function install_actor_test(root)
    path=joinpath(root,"src/lw/simulation/day.jl")
    source=replace(read(path,String),"\r\n"=>"\n")
    @assert bytes2hex(sha256(source))=="df4e03eca8c459443d1c695dfeafa8067a8ca0fd2b6e8db989a14d2c123c97e5"
    lines=split(source,'\n')
    part(a,b)=join(lines[a:b],"\n")
    code=replace(part(192,2594),"function lw_day("=>"function actor_day(")
    # Lateral shape and ground exposure are independent per viewer.
    terrain=replace(part(975,976),"a=>"=>"")
    code=replace(code,part(974,983)=>"""
        @assert !tick_time.first_day && tick_time.world_day==501
        @assert ground_perception && ground_continuity && landmark_routes
        local_terrain=Main.actor_batch(thinking_ids,1) do a
            local side, view
            side=$terrain
            $(part(981,982))
            (side,view,ground_patterns(view))
        end
        lateral_views=Dict(a=>local_terrain[a][1] for a in thinking_ids)
        rho_baselines=D()
        if ground_perception
            for a in thinking_ids
                view=local_terrain[a][2]
                patterns=local_terrain[a][3]
        """)
    for (firstline,lastline,label,stage) in ((1097,1100,"moves",2),(1174,1178,"landmarks",3))
        original=part(firstline,lastline)
        call=first(split(last(split(original,"Dict(a=>"))," for a in thinking_ids)"))
        code=replace(code,original=>"""
        $label=Main.actor_batch(thinking_ids,$stage) do a
            $call
        end
        """)
    end
    # Poll pending social messages in actor order. Unshared personal memory
    # and per-purpose RNGs may now advance together. The decisions themselves
    # must not publish plans or mutate the outer pending table mid-batch.
    body=replace(part(1206,1947),"integrate(a,now,obs[a]);"=>"","plans[a]=plan"=>"")
    code=replace(code,part(1205,1948)=>"""
        @assert !item_exchange_enabled && !exchange_enabled && !fishing_enabled
        @assert !social_teaching_course && !trade_success_training && !symbol_meeting_enabled
        @assert !social_vocabulary_training && !facial_communication_repair && !shared_stores
        for a in thinking_ids
            integrate(a,now,obs[a])
        end
        prior_pending=pending
        local_decisions=Main.actor_batch(thinking_ids,4) do a
            $(actor_locals(body))
            local pending=Dict{String,Any}()
            haskey(prior_pending,a) && (pending[a]=prior_pending[a])
            $body
            (plan,get(pending,a,nothing))
        end
        for a in thinking_ids
            plans[a],actor_pending=local_decisions[a]
            pop!(pending,a,nothing)
            actor_pending===nothing || (pending[a]=actor_pending)
        end
        """)
    @assert count("Main.actor_batch(",code)==4
    write(path,source*"\n"*code*"\n")
    driver=joinpath(root,"src/lw/simulation/integrated.jl")
    dispatch=read(driver,String)
    @assert count("r=lw_day(",dispatch)==1
    write(driver,replace(dispatch,"r=lw_day("=>"r=(Main.actor_parallel[] ? actor_day : lw_day)("))

    # Even an observation refreshes the cached wear. Only already-trodden
    # cells have a mutable record, and walking itself is still ordered.
    wear=joinpath(root,"src/lw/world/ground_wear.jl")
    wear_source=replace(read(wear,String),"\r\n"=>"\n")
    before="    c=wear_cell!(g,key)\n    natural=c===nothing ? 0. : c[\"wear\"]"
    @assert count(before,wear_source)==1
    write(wear,"const actor_wear_lock=ReentrantLock()\n"*replace(wear_source,before=>"""
        natural=if !Main.actor_parallel[]
            $before
        elseif !haskey(g.cells,key)
            0.
        else
            @lock actor_wear_lock wear_cell!(g,key)["wear"]
        end
        """))
    # Prevent lazy insertion by a parallel read of food preparation time.
    quality=joinpath(root,"src/lw/world/food_quality.jl")
    quality_source=read(quality,String)
    lookup="food_prepared_us(r,a,i)=get(food_fresh_inventory(r,a),i,nothing)"
    @assert count(lookup,quality_source)==1
    write(quality,replace(quality_source,lookup=>"""
        function food_prepared_us(r,a,i)
            if Main.actor_parallel[]
                entries=get(r.game.freshness,"inventory:\$a",nothing)
                return entries===nothing ? nothing : get(entries,i,nothing)
            end
            get(food_fresh_inventory(r,a),i,nothing)
        end
        """))
end

load_life_probe(();before_load="install_actor_test(trial_root)\n")
include("life_meadow_pipeline.jl")

function actor_trial(archive,input,parallel;warmup=false)
    actor_parallel[]=parallel
    fill!(actor_ns,0)
    fill!(actor_visits,0)
    fill!(actor_phase_ns,0)
    fill!(actor_occupancy,0)
    Base.cumulative_compile_timing(true)
    trial=try
        pipeline_replay(archive,input,first(actor_cpus),nothing;warmup)
    finally
        actor_parallel[]=false
        Base.cumulative_compile_timing(false)
    end
    warmup && return nothing
    if parallel
        @test sum(actor_occupancy)==DAY
        @test all(>(0),actor_visits)
        @test all(i->all(==(actor_visits[i,1]),actor_visits[i,:]),1:4)
    end
    stage_times=Dict(name=>actor_phase_ns[j]/1e9 for (j,name) in pairs(actor_stages))
    per_actor=Dict(a=>(;cpu=actor_cpus[i],decisions=actor_visits[i,4],
        work_s=Dict(name=>actor_ns[i,j]/1e9 for (j,name) in pairs(actor_stages))) for (i,a) in pairs(LW.IDS))
    row=merge(trial.row,(;mode=parallel ? "actors" : "serial",stages=parallel ? stage_times : nothing,
        occupancy=parallel ? copy(actor_occupancy) : nothing,lanes=parallel ? per_actor : nothing))
    merge(trial,(;row))
end

function actor_test(dir,normal_dir,output)
    archive=joinpath(dir,"joined-500.jls")
    input_file=joinpath(dir,"input.json")
    signature(path)=bytes2hex(open(sha256,path))
    hashes=map(signature,(archive,input_file))
    recorded=JSON3.read(read(joinpath(@__DIR__,"life_camp_501.json"),String)).completion
    @assert hashes==(recorded.source_sha,recorded.input_sha)
    @assert signature(joinpath(normal_dir,"input.json"))==hashes[2]
    original=JSON3.read(read(joinpath(normal_dir,"day-501.json"),String),Dict{String,Any})
    input=JSON3.read(read(input_file,String))
    BLAS.set_num_threads(1)
    header=(;hashes,day=501,seed=input.config.seed,actors=LW.IDS,deer=false,cpus=actor_cpus,
        julia=string(VERSION),gc_threads=Threads.ngcthreads(),blas_threads=BLAS.get_num_threads())
    println(header)
    flush(stdout)
    with_actor_cores() do
        for parallel in (true,false)
            println("Warmup parallel=",parallel)
            flush(stdout)
            actor_trial(archive,input,parallel;warmup=true)
        end
        reference=nothing
        rows=NamedTuple[]
        for parallel in (false,true,true,false)
            println("Testing parallel=",parallel)
            flush(stdout)
            trial=actor_trial(archive,input,parallel)
            println(trial.row)
            flush(stdout)
            if reference===nothing
                reference=trial
                actual=JSON3.read(JSON3.write(trial.daily),Dict{String,Any})
                for (key,value) in actual
                    key=="elapsed_s" && continue
                    @test isequal(value,original[key])
                end
                @test length(trial.completed.state[:events])==recorded.events
            else
                check_pipeline_pair(reference,trial)
                for key in (:pending,:ground_models,:ground_views,:mb_maps)
                    @test isequal(reference.completed.state[key],trial.completed.state[key])
                end
            end
            push!(rows,trial.row)
            println("Compared ",length(rows)," trials")
            flush(stdout)
            trial=nothing
        end
        @test map(signature,(archive,input_file))==hashes
        (;header...,ticks=length(reference.trace),events=reference.events,
            cells=reference.cells,world_fields=keys(reference.world),
            people=Dict(a=>reference.daily.people[a]["actions"] for a in LW.IDS),rows)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_actor_cores.jl FIRST5 REFERENCE NEW_REPORT")
    ispath(ARGS[3]) && error("choose an unused output path")
    let report
        @testset "501 four actor cores" begin
            report=actor_test(ARGS...)
        end
        life_write(ARGS[3],report)
    end
end
