using JSON3, SHA
include("camera.jl")
include("vision.jl")
include("install.jl")
include("../village_obstacles/run.jl")

# First active observation per actor and approach episode. The target ref
# belongs to the observer's tracks, not to the village's stock table.
function approach_probe()
    approaches=NamedTuple[]
    last_episode=Dict{String,Int}()
    function approach(sec,actor,episode,observed)
        isdefined(Main,:acorn_track_food!) && acorn_track_food!(actor,sec,episode,observed)
        get(last_episode,actor,nothing)==episode && return
        last_episode[actor]=episode
        push!(approaches,(;sec,actor,episode,ref=observed["ref"],appearance=observed["appearance"]))
    end
    (;approach,approaches)
end

function vision_probe(training,storage;progress=false,all_houses=false)
    noop(args...)=nothing
    function report(sec,args...)
        sec>0 && sec%1440==0 || return
        people=values(outing[].people)
        println((;completed_seconds=sec,observations=length(VillageEyes.SAMPLES),
            picks=sum(length(p.pickups) for p in people),
            returns=sum(count(t->t.arrival!==nothing,p.trips) for p in people),
            unloaded=sum(sum(d->length(d.refs),p.deposits;init=0) for p in people),
            render_seconds=round(VillageEyes.CAMERA_NS[]*1e-9;digits=2)))
        flush(stdout)
    end
    function lesson(maps)
        if all_houses
            training[]=Dict(a=>deepcopy((lesson=maps[a]["house_lesson"],
                memory=get(maps[a],"house_entry_memory",nothing))) for a in LW.IDS)
            return
        end
        actor=maps["npc_a"]
        training[]=deepcopy((lesson=actor["house_lesson"],memory=actor["house_entry_memory"]))
        @assert training[].lesson["status"]=="complete"
    end
    function account(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity=nothing)
        stage==:after || return
        isdefined(Main,:acorn_receipt!) && acorn_receipt!(actor,maps[actor],plan,status,foods,sec)
        @assert w.inventory[actor]==length(cargo[actor])==length(foods.inventory[actor])
        @assert stores[actor]==sum(foods.personal[actor])
        plan["action"] in ("pickup","deposit","eat","retrieve") || return
        push!(storage,(;actor,sec,action=plan["action"],status,held=w.inventory[actor],
            stored=stores[actor],position=w.positions[actor]))
    end
    # Log only changes. Absence of a camera image alone does not imply sleep.
    states=Dict(a=>NamedTuple[] for a in LW.IDS)
    function record(sec,thinking,sleeping,collapsed,indoors,paused,focused)
        for (a,history) in states
            state=a in thinking ? :seeing : a in collapsed ? :collapsed : a in sleeping ? :sleeping :
                a in indoors ? :house_pause : a in paused ? :pause : a in focused ? :focused : :unknown
            if isempty(history) || last(history).state!=state
                push!(history,(;sec,state))
            end
        end
    end
    (;view=progress ? report : noop,step=noop,direct=noop,legacy=false,focus_actor=all_houses ? nothing : "npc_a",lesson,
        storage=account,record=progress || village_window_us[]>0 ? record : nothing,states,approach_probe()...)
end

function save_eyes(out)
    for (name,frame) in VillageEyes.SNAPSHOTS
        # A sampled pair of raw camera exposures. Reading them for display
        # is outside the benchmark and never feeds back into the run.
        images=[(;rgb=collect(eachrow(i.rgb)),depth=collect(eachrow(i.depth))) for i in frame.images]
        write(joinpath(out,name*".json"),JSON3.write((;frame.a,frame.t,images)))
    end
end

# One-way viewer telemetry. Read the just-completed tick only, never pass
# viewer state to the residents and never rescan a day's growing history.
function live_probe(probe,io)
    next_approach=1
    function live(sec)
        state=outing[]
        frame=last(frames)
        @assert frame.sec==sec && length(state.resolved)==sec+1
        motion=last(state.resolved)
        approaches=@view probe.approaches[next_approach:end]
        next_approach=length(probe.approaches)+1
        pickups=NamedTuple[]
        deposits=NamedTuple[]
        for actor in LW.IDS
            person=state.people[actor]
            for (history,dest) in ((person.pickups,pickups),(person.deposits,deposits))
                isempty(history) && continue
                receipt=last(history)
                receipt.t==sec+1 && push!(dest,(;actor,receipt...))
            end
        end
        states=[last(probe.states[a]).state for a in LW.IDS]
        row=(;frame...,motion.times,motion.paths,approaches,pickups,deposits,states)
        write(io,JSON3.write(row),'\n')
        flush(io)
    end
    (;probe...,live)
end

function run_camera(base,geometry,enabled,seconds;backend=nothing,probe_setup=identity,start="doors",all_houses=false,search_patch_goal=nothing)
    VillageEyes.reset!(enabled,backend)
    isdefined(Main,:acorn_reset!) && acorn_reset!()
    dispatch_start=isnothing(backend) ? 0 : backend.dispatches
    @assert Tuple(LW.IDS)==("npc_a","npc_b","npc_c","npc_d")
    @assert all(f->f.appearance in VillageEyes.APP,base.scene.food)
    residents=all_houses ? collect(LW.IDS) : ["npc_a"]
    scene=merge(NamedTuple(base.scene),(village_geometry=geometry,house_entry_focus=true,
        house_lesson_actors=residents,house_storage_actors=residents))
    search_patch_goal===nothing || (scene=merge(scene,(;search_patch_goal)))
    storage=NamedTuple[]
    training=Ref{Any}(nothing)
    probe=probe_setup(vision_probe(training,storage;progress=seconds*1_000_000==base.clock.day_us,all_houses))
    GC.gc()
    timed=@timed trust_outing((;scene,base.clock,base.config),VILLAGE_SEED,VILLAGE_MODE,seconds;
        observe_geometry=probe,start)
    data=timed.value
    stats=(;seconds,enabled,time=timed.time,gc=timed.gctime,alloc=timed.bytes,
        compile=timed.compile_time,frames=length(VillageEyes.SAMPLES),
        panels=enabled ? 2length(VillageEyes.SAMPLES) : 0,pixels=VillageEyes.PIXELS[],
        dispatches=isnothing(backend) ? 0 : backend.dispatches-dispatch_start,
        render=VillageEyes.CAMERA_NS[]*1e-9,read=VillageEyes.READ_NS[]*1e-9,
        focus=VillageEyes.FOCUS[],picks=sum(length(p.pickups) for p in data.people),
        unloaded=sum(p.unloaded for p in data.people)+sum(values(get(probe,:unreferenced_units,(;)));init=0))
    println(stats)
    flush(stdout)
    sample=(;data...,training=training[],storage,probe.approaches)
    isdefined(Main,:acorn_report) && (sample=merge(sample,(;acorn=acorn_report())))
    probe.record===nothing || (sample=merge(sample,(;cognition=probe.states)))
    (;stats,sample)
end

function compare_eyes(file,dir,out;seconds=600,warm=16,repeat=1,gpu_factory=nothing,gpu_only=false)
    gpu_only && isnothing(gpu_factory) && error("GPU-only execution needs a renderer")
    ispath(out) && error("Please use a fresh output directory")
    mkdir(out)
    source_sha=bytes2hex(open(sha256,file))
    @assert source_sha==gradient_reference.source_sha==SPACE_REFERENCE.source_sha
    path=joinpath(dir,"geometry.json")
    geometry_sha=bytes2hex(open(sha256,path))
    geometry=JSON3.read(read(path))
    @assert geometry.schema==2
    archived=JSON3.read(read(joinpath(dir,"store-a.json")))
    @assert archived.geometry_sha==geometry_sha
    meshpath=joinpath(dirname(out),"mesh.bin")
    mesh_sha=bytes2hex(open(sha256,meshpath))
    @assert split(read(meshpath*".geometry",String))==[geometry_sha,mesh_sha]
    setup=@elapsed VillageEyes.MESH[]=RGBDCamera.load_mesh(meshpath)
    conditions=(;seed=VILLAGE_SEED,mode=VILLAGE_MODE,actors=LW.IDS,source_sha,geometry_sha,mesh_sha,
        layout=geometry.layout,setup,seconds,warm,repeat,threads=Threads.nthreads(),deer=false,trade=false,
        house_pretrial="A only, same guided and solo lesson",house_store="A only",known_centres=true,
        gates="original configured home, rest, step and contact rules",camera=VillageEyes.PANEL,
        widths=VillageEyes.WIDTHS,classification="local daylight colour and height prototypes")
    clock=JSON3.read(read(file)).clock
    if isdefined(Main,:acorn_report)
        conditions=merge(conditions,(;acorn_lesson=true,food_pursuit=FOOD_PURSUIT,neck_steering=FOOD_NECK_STEERING,
            acorn_training="independent pretrial RGB-D demonstration and practice, relations only",
            grove_optics=GROVE_OPTICS,grove_match=GROVE_MATCH))
    end
    if gpu_only && seconds*1_000_000==clock.day_us
        conditions=merge(conditions,(;day_us=clock.day_us,phase_boundaries_us=clock.phase_boundaries_us,
            quiet_night_us=clock.quiet_night_us,night_appearance="same unlit material colours as day"))
    end
    gpu=nothing
    try
        if !isnothing(gpu_factory)
            gpu_setup=@elapsed gpu=gpu_factory(VillageEyes.MESH[])
            conditions=merge(conditions,(;device=gpu.device,driver=gpu.driver,gpu_setup,julia=string(VERSION),
                backend=gpu_only ? "OpenCL static mesh" : "CPU vs OpenCL static mesh",
                verification=gpu_only ? "none" : "separate full replay"))
        end
        if live_acorn_day() && gpu_only && seconds*1_000_000==clock.day_us && repeat==1
            conditions=merge(conditions,(;live=true))
            open(joinpath(out,"live.ndjson"),"w") do io
                header=(;geometry.layout,nightStart=clock.phase_boundaries_us[3]÷1_000_000,seconds,geometry_sha)
                write(io,JSON3.write(header),'\n')
                flush(io)
                measure_eyes(file,path,out,geometry,archived,conditions,gpu,gpu_only;live_io=io)
                write(io,JSON3.write((;done=true,seconds)),'\n')
            end
        else
            measure_eyes(file,path,out,geometry,archived,conditions,gpu,gpu_only)
        end
    finally
        VillageEyes.BACKEND[]=nothing
        isnothing(gpu) || close(gpu)
    end
end

function measure_eyes(file,path,out,geometry,archived,conditions,gpu,gpu_only;live_io=nothing)
    (;source_sha,geometry_sha,seconds,warm,repeat)=conditions
    println(conditions)
    flush(stdout)
    cases=if isnothing(gpu)
        (("control",false,nothing),("image",true,nothing))
    elseif gpu_only
        (("gpu",true,gpu),)
    else
        (("cpu",true,nothing),("gpu",true,gpu))
    end
    for (label,enabled,backend) in cases
        warm==0 && break
        println("Warmup ",label)
        run_camera(JSON3.read(read(file)),geometry,enabled,warm;backend)
    end
    rows=NamedTuple[]
    for n in 1:repeat, (label,enabled,backend) in (isodd(n) ? cases : reverse(cases))
        name=label*(n==1 ? "" : "-$n")
        println("Measured ",name)
        flush(stdout)
        probe_setup=isnothing(live_io) ? identity : probe->live_probe(probe,live_io)
        trial=run_camera(JSON3.read(read(file)),geometry,enabled,seconds;backend,probe_setup)
        sample=trial.sample
        if !enabled && seconds==600
            for k in (:trial,:people,:resolved,:training)
                @assert JSON3.read(JSON3.write(getproperty(sample,k)))==getproperty(archived,k) k
            end
        end
        record=joinpath(out,name*".json")
        if n>1
            prev=JSON3.read(read(joinpath(out,label*".json")))
            @assert JSON3.read(JSON3.write(sample.trial))==prev.trial
        end
        if !gpu_only && label==last(cases)[1]
            prev=JSON3.read(read(joinpath(out,first(cases)[1]*".json")))
            @assert JSON3.read(JSON3.write(sample.training))==prev.training
            @assert JSON3.read(JSON3.write(sample.trial[1].positions))==prev.trial[1].positions
        end
        data=(;source_sha,seed=VILLAGE_SEED,mode=VILLAGE_MODE,seconds,sample...,geometry_sha,layout=geometry.layout)
        write_time=@elapsed begin
            write(record,JSON3.write(data)*"\n")
            write(joinpath(out,name*"-views.json"),JSON3.write(VillageEyes.SAMPLES))
        end
        push!(rows,(;name,trial.stats...,write_time))
        write(joinpath(out,"timing.json"),JSON3.write((;conditions,rows)))
        label==last(cases)[1] && n==1 && save_eyes(out)
    end
    cp(path,joinpath(out,"geometry.json"))
    if !isnothing(gpu) && !gpu_only
        println("Checking every rendered panel against CPU outside the benchmark")
        gpu.verify=true
        gpu.checked=0
        verified=run_camera(JSON3.read(read(file)),geometry,true,seconds;backend=gpu)
        prev=JSON3.read(read(joinpath(out,"gpu.json")))
        @assert JSON3.read(JSON3.write(verified.sample.trial))==prev.trial
        @assert gpu.checked==verified.stats.pixels==rows[2].pixels>0
        verification=(;checked_pixels=gpu.checked,panels=verified.stats.panels,dispatches=verified.stats.dispatches,
            matched_trial=true,matched_color=true,matched_depth=true)
        write(joinpath(out,"timing.json"),JSON3.write((;conditions,rows,verification)))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_eyes(ARGS[1:3]...;seconds=length(ARGS)>3 ? parse(Int,ARGS[4]) : 600,
        warm=length(ARGS)>4 ? parse(Int,ARGS[5]) : 16,repeat=length(ARGS)>5 ? parse(Int,ARGS[6]) : 1)
end
