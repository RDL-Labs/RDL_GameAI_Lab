include("run.jl")

# Always start from the original input. The control must reproduce the two
# previous files; write the focused run separately so they remain usable.
function run_entry(source;control=false,focus_actor=nothing,lesson=false,verify=false,house_store=false,
        layout_dir=nothing)
    custom=layout_dir!==nothing
    output_dir=custom ? realpath(layout_dir) : VILLAGE_OUTPUT
    if custom
        house_store && lesson && focus_actor=="npc_a" && !control && !verify ||
            throw(ArgumentError("custom layouts require a separate --house-store run"))
        isdir(VILLAGE_OUTPUT) && samefile(output_dir,VILLAGE_OUTPUT) &&
            throw(ArgumentError("use a separate layout directory"))
        any(file->ispath(joinpath(output_dir,file)),("store-a.json","store-a-views.json")) &&
            throw(ArgumentError("layout directory already contains a run"))
    end
    base=JSON3.read(read(source))
    geometry_bytes=read(joinpath(output_dir,"geometry.json"))
    geometry=JSON3.read(geometry_bytes)
    geometry_sha=bytes2hex(sha256(geometry_bytes))
    geometry.schema==(custom ? 2 : 1) && haskey(geometry,:layout)==custom ||
        throw(ArgumentError("geometry schema and --layout-dir do not match"))
    source_sha=bytes2hex(open(sha256,source))
    @assert source_sha==gradient_reference.source_sha==SPACE_REFERENCE.source_sha
    seed,mode,seconds=VILLAGE_SEED,VILLAGE_MODE,VILLAGE_SECONDS
    scene=merge(NamedTuple(base.scene),(village_geometry=geometry,house_entry_focus=!control))
    @assert !lesson || (!control && focus_actor=="npc_a")
    lesson && (scene=merge(scene,(house_lesson_actors=[focus_actor],)))
    @assert !house_store || lesson
    house_store && (scene=merge(scene,(house_storage_actors=[focus_actor],)))
    records=NamedTuple[]
    observer=geometry_observer(base.scene,records,false)
    # Step is called after all residents have selected and after peer steering.
    function record_step(sec,actor,p,q,clear,plan)
        observer.step(sec,actor,p,q,clear,plan)
        haskey(plan,"entry_focus") || return
        i=findlast(r->r.sec==sec && r.actor==actor,records)
        peer=outing[].steering[(sec+1,actor)]
        entry=merge(plan["entry_focus"],(;peer.heading,peer.turn,peer.pace,
            rho=get(plan,"rho_profile",nothing),final=get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1])))
        records[i]=merge(records[i],(;entry))
    end
    training=Ref{Any}(nothing)
    function record_lesson(maps)
        taught=maps[focus_actor]
        training[]=deepcopy((lesson=taught["house_lesson"],memory=get(taught,"house_entry_memory",nothing)))
        # A different layout can interrupt the visit. Preserve that result
        # without manufacturing a memory or requiring a later delivery.
        complete=training[].lesson["status"]=="complete"
        @assert custom || complete
        @assert [a for a in LW.IDS if haskey(maps[a],"house_entry_memory")]==(complete ? [focus_actor] : String[])
        println(training[])
        flush(stdout)
    end
    storage=NamedTuple[]
    delivery_gates=NamedTuple[]
    function record_storage(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity=nothing)
        actor==focus_actor || return
        held=w.inventory[actor]
        stored=stores[actor]
        @assert held==length(cargo[actor])==length(foods.inventory[actor])
        @assert stored==sum(foods.personal[actor])
        daily=get(maps[actor]["daily_plan"],"active",nothing)
        checking=plan["action"] in ("deposit","retrieve")
        deposited=stage==:after && status=="performed" && plan["action"]=="deposit"
        unload=deposited ? only(e for e in activity["events"] if e["actor"]==actor &&
            e["kind"]=="unload" && e["us"]==(sec+1)*1_000_000) : nothing
        push!(storage,(;sec,stage,actor,position=w.positions[actor],held,stored,
            sources=copy(cargo[actor]),action=plan["action"],method=get(plan,"method",nothing),
            status,mode=maps[actor]["configured_house"]["mode"],
            by_kind=checking ? copy(foods.personal[actor]) : nothing,
            unload,receipt=deposited ? deepcopy(maps[actor]["food_conditions"]["last_deposit"]) : nothing,
            delivered=daily===nothing ? nothing : daily["delivered"],
            closed=daily!==nothing && daily["closed"]))
    end
    name=control ? "connected" : house_store ? "store-a" : lesson ? "lesson-a" : focus_actor===nothing ? "entry" : "entry-a"
    custom && println((;output_dir,layout=geometry.layout))
    println((;seed,mode,seconds,source_sha,geometry_sha,actors=LW.IDS,condition=name,focus_actor,
        house_entry_focus=!control,known_house_center=true,known_entrance=false,doors=true,
        focus_margin=LW.RHO_DEFAULT_CLEARANCE,rays=length(LW.HOUSE_ENTRY_ANGLES),
        deer=false,trade=false,training=false,house_lesson_actors=get(scene,:house_lesson_actors,()),
        house_storage_actors=get(scene,:house_storage_actors,()),personal=base.config.stores,
        pretrial_daylight=lesson,body_contact=true,pain=true,relative=true,method_H=true))
    flush(stdout)
    probe=merge(observer,(;step=record_step,focus_actor))
    lesson && (probe=merge(probe,(lesson=record_lesson,)))
    house_store && (probe=merge(probe,(storage=record_storage,delivery_gates=delivery_gates)))
    elapsed=@elapsed sample=trust_outing((;scene,base.clock,base.config),seed,mode,seconds;
        observe_geometry=probe)
    raw=(;source_sha,seed,mode,seconds,sample...,geometry_sha)
    custom && (raw=merge(raw,(;layout=geometry.layout)))
    if lesson
        @assert training[]!==nothing
        raw=merge(raw,(;training=training[]))
    end
    if house_store
        @assert !isempty(storage)
        println(filter(r->r.action in ("deposit","retrieve") && r.stage==:after,storage))
        raw=merge(raw,(;storage,delivery_gates))
    end
    for (suffix,data) in ((".json",raw),("-views.json",records))
        encoded=JSON3.write(data)*"\n"
        destination=joinpath(output_dir,name*suffix)
        if control || verify
            @assert encoded==read(destination,String)
        else
            custom && ispath(destination) && error("refusing to overwrite $destination")
            write(destination,encoded)
        end
    end
    println((;control,elapsed,frames=length(sample.trial),focus=count(r->hasproperty(r,:entry),records),
        approaches=count(r->hasproperty(r,:entry) && r.entry.opening!==nothing,records)))
    flush(stdout)
end
function run_entry_cli(args)
    if any(arg->startswith(arg,"--layout-dir"),args)
        length(args)==4 && args[2:3]==["--house-store","--layout-dir"] ||
            throw(ArgumentError("expected INPUT --house-store --layout-dir DIR"))
        return run_entry(args[1];focus_actor="npc_a",lesson=true,house_store=true,layout_dir=args[4])
    end
    if "--house-store" in args
        run_entry(args[1];focus_actor="npc_a",lesson=true,house_store=true)
        "--verify-lesson" in args && run_entry(args[1];focus_actor="npc_a",lesson=true,verify=true)
    elseif "--lesson" in args
        run_entry(args[1];focus_actor="npc_a",lesson=true)
        "--verify-entry" in args && run_entry(args[1];focus_actor="npc_a",verify=true)
    else
        run_entry(args[1];focus_actor="npc_a",verify="--verify-entry" in args)
    end
    "--all" in args && run_entry(args[1])
    "--check-control" in args && run_entry(args[1];control=true)
end
if abspath(PROGRAM_FILE)==@__FILE__
    run_entry_cli(ARGS)
end
