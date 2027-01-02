# Opt-in four-resident experiment. The camera is used for the live outing.
# Guided and independent practice still use the existing daylight LW lesson.
include("run_godot.jl")

# Observation window only. Recheck the last-minute catch whose doorway
# crossing fell on the final tick of the ordinary sample.
const STORE_FOLLOW_SECONDS=60

# One final action snapshot per active tick. Keep counts separate from a
# probability trace so both timed arms use precisely the same observer.
function frontier_goal_step!(log,sec,actor,memory,plan)
    state=LW.mb_patch_lookup(memory)
    active=state===nothing ? nothing : get(state,"active",nothing)
    last_trial=state===nothing ? nothing : get(state,"last",nothing)
    push!(log.steps,(;sec,actor,method=get(plan,"method",nothing),action=plan["action"],
        purpose_family=get(plan,"purpose_family",nothing),
        candidates=get(plan,"candidate_count",nothing),
        multi=get(plan,"selection_mode",nothing)=="probabilistic_H" && get(plan,"candidate_count",0)>1,
        gradient_roll=get(plan,"gradient_roll",false),held=get(plan,"frontier_continued",false),
        child_key=get(plan,"frontier_goal",nothing),target=active===nothing ? nothing : get(active,"key",nothing),
        last_closed=last_trial===nothing ? nothing : last_trial["id"],
        last_reason=last_trial===nothing ? nothing : last_trial["evidence"],
        upper_seconds=active===nothing ? nothing : active["time_forecast"]["upper_seconds"],
        elapsed=active===nothing ? nothing : get(active,"elapsed",nothing),
        H=active===nothing ? nothing : get(active,"H",nothing)))
    # Keep the actor's own counters until the last action receipt is applied.
    state===nothing || (log.latest[actor]=state)
end

function house_store_probe(probe,houses,visits,receipts;routes=nothing,blocked=nothing,goals=nothing)
    unreferenced_units=Dict(a=>0 for a in LW.IDS)
    pending=Dict{String,NamedTuple}()
    function account(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity=nothing)
        probe.storage(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity)
        action=plan["action"]
        if stage==:before
            goals===nothing || frontier_goal_step!(goals,sec,actor,maps[actor],plan)
            focus=get(plan,"entry_focus",nothing)
            if haskey(plan,"house_target") || action=="deposit"
                push!(visits,(;actor,t=sec+1,action,held=w.inventory[actor],method=get(plan,"method",nothing),
                    focus=focus!==nothing,opening=focus!==nothing && focus.opening!==nothing,
                    recall=focus===nothing ? nothing : get(focus,:recall,nothing)))
            end
            if action=="deposit"
                pending[actor]=(;sec,held=w.inventory[actor],refs=copy(cargo[actor]),
                    stacks=copy(stores),kinds=copy(foods.inventory[actor]),bins=deepcopy(foods.personal))
            end
            return
        end
        if blocked!==nothing && status=="blocked"
            push!(blocked,(;actor,t=sec+1))
        end
        if routes!==nothing && haskey(plan,"entry_stride")
            push!(routes,(;actor,t=sec+1,status,built=plan["entry_stride"].built))
        end
        action=="deposit" || return
        before=pop!(pending,actor)
        @assert before.sec==sec && before.held==length(before.refs)==length(before.kinds)
        events=filter(e->e["actor"]==actor && e["kind"]=="unload" &&
            e["us"]==village_sample_us(sec+1),activity["events"])
        if status!="performed" || before.held==0
            @assert isempty(events) && before.stacks==stores && before.bins==foods.personal
            return
        end
        position=w.positions[actor]
        event=only(events)
        @assert event["amount"]==before.held && Tuple(event["position"])==position
        @assert LW.house_arrived(houses[actor],position) && houses[actor].storage_owner==actor
        @assert w.inventory[actor]==0 && isempty(foods.inventory[actor]) && isempty(cargo[actor])
        for other in LW.IDS
            @assert stores[other]-before.stacks[other]==(actor==other ? before.held : 0)
            expected=before.bins[other]
            if actor==other
                for kind in before.kinds
                    expected[kind]+=1
                end
            end
            @assert expected==foods.personal[other]
        end
        unreferenced_units[actor]+=count(isnothing,before.refs)
        push!(receipts,(;actor,t=sec+1,position,house=houses[actor].id,amount=before.held,
            before.refs,before.kinds,stored_before=before.stacks[actor],stored_after=stores[actor]))
    end
    merge(probe,(;storage=account,unreferenced_units,delivery_gates=NamedTuple[]))
end

function forage_probe(probe,log)
    observed=Dict{String,NamedTuple}()
    function approach(sec,actor,episode,food)
        observed[actor]=(;sec,episode,ref=food["ref"])
        probe.approach(sec,actor,episode,food)
    end
    function account(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity=nothing)
        probe.storage(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity)
        stage==:after || return
        log.finalHeld[actor]=w.inventory[actor]
        obs=get(observed,actor,nothing)
        if haskey(plan,"food_stride")
            stride=plan["food_stride"]
            @assert obs!==nothing && (obs.sec,obs.episode,obs.ref)==(sec,stride.episode,stride.ref)
            push!(log.foodSteps,(;actor,t=sec+1,status,stride...))
        elseif plan["action"]=="pickup"
            ref=plan["food_ref"]
            episode=obs!==nothing && obs.sec==sec && obs.ref==ref ? obs.episode : nothing
            push!(log.pickAttempts,(;actor,t=sec+1,episode,ref,status))
        end
    end
    merge(probe,(;approach,storage=account))
end

function store_trial(base,geometry,backend,conditions,start,seconds;routes=nothing,blocked=nothing,forage=nothing)
    houses=conditions.houses
    visits,receipts=NamedTuple[],NamedTuple[]
    search_patch_goal=get(conditions,:search_patch_goal,nothing)
    goals=search_patch_goal===nothing ? nothing : (steps=NamedTuple[],latest=Dict{String,Any}())
    function setup(probe)
        audit=house_store_probe(probe,houses,visits,receipts;routes,blocked,goals)
        forage===nothing ? audit : forage_probe(audit,forage)
    end
    result=run_camera(base,geometry,true,seconds;backend,start,all_houses=true,probe_setup=setup,search_patch_goal)
    @assert result.stats.dispatches>0
    # outing.jl attributes only harvested units to pickup operations.
    # Initial fruit has no such reference. Keep both counts explicit.
    people=map(result.sample.people) do person
        deposits=[(;r.t,r.refs,r.amount) for r in receipts if r.actor==person.actor]
        @assert [ref for d in deposits for ref in d.refs if !isnothing(ref)]==
            [ref for d in person.deposits for ref in d.refs]
        (;person...,harvested_unloaded=person.unloaded,deposits,
            unloaded=sum(d->d.amount,deposits;init=0))
    end
    record=(;conditions=merge(conditions,(;seconds)),start,result.stats,result.sample...,people,visits,receipts,
        gates=outing[].observe_geometry.delivery_gates)
    goals===nothing && return record
    goal_counts=Dict{String,NamedTuple}()
    for actor in LW.IDS
        steps=filter(s->s.actor==actor,goals.steps)
        state=get(goals.latest,actor,LW.mb_patch_state())
        counters=(;started=state["started"],continued=state["continued"],achieved=state["achieved"],
            interrupted=state["interrupted"],handed_off=state["handed_off"],active=state["active"]!==nothing,
            reviews=state["reviews"],reselected=state["reselected"])
        @assert counters.started==counters.achieved+counters.interrupted+counters.handed_off+Int(counters.active)
        @assert counters.continued==count(s->s.held,steps)
        goal_counts[actor]=(;active_steps=length(steps),multi=count(s->s.multi,steps),
            food_multi=count(s->s.multi && s.purpose_family=="food",steps),
            gradient_roll=count(s->s.gradient_roll,steps),held=count(s->s.held,steps),counters...)
    end
    (;record...,goal_steps=goals.steps,goal_counts)
end

# Same camera, driver and observers in both arms. Only request the local
# surface in the route arm. No actor or clock gate for the four residents.
function compare_store_routes(base,geometry,backend,conditions,out)
    order=("off-1","on-1","on-2","off-2")
    println((;start="loaded",warmup=("off","on"),order,entry_rules=LW.HOUSE_ROUTE_RULES))
    for label in ("off-warm","on-warm",order...)
        enabled=startswith(label,"on-")
        println("Trial ",label)
        flush(stdout)
        VillageEyes.ENTRY_SURFACE_ENABLED[]=enabled ? ((actor,now)->true) : nothing
        cfg=merge(conditions,(entry_routes=enabled,entry_rules=LW.HOUSE_ROUTE_RULES))
        routes,blocked=NamedTuple[],NamedTuple[]
        record=store_trial(base,geometry,backend,cfg,"loaded",VILLAGE_SECONDS;routes,blocked)
        endswith(label,"-warm") && continue
        write(joinpath(out,label*".json"),JSON3.write((;record...,routes,blocked)))
        println((;label,plans=count(r->r.built,routes),deposits=[(r.actor,r.t,r.amount) for r in record.receipts]))
    end
end

# Keep the entry planner and its RGB-D samples the same in both arms.
function compare_forage_routes(base,geometry,backend,conditions,out)
    order=("off-1","on-1","on-2","off-2")
    starts=("doors","return")
    shared=merge(conditions,(;entry_routes=true,entry_rules=LW.HOUSE_ROUTE_RULES,
        food_comparison="observed reach, hand clearance, passage risk and effort",
        food_scores=("continue_route","straight","local_step","corridor"),
        food_reach=LW.FOOD_PICKUP_REACH,surface_range=VillageEyes.SURFACE_RANGE))
    println((;starts,warmup=("off","on"),order,shared))
    VillageEyes.ENTRY_SURFACE_ENABLED[]=(actor,now)->true
    for start in starts, label in ("off-warm","on-warm",order...)
        enabled=startswith(label,"on-")
        name=start*"-"*label
        println("Trial ",name)
        flush(stdout)
        VillageEyes.FOOD_ROUTES[]=enabled
        cfg=merge(shared,(food_routes=enabled,))
        routes,blocked=NamedTuple[],NamedTuple[]
        forage=(;foodSteps=NamedTuple[],pickAttempts=NamedTuple[],finalHeld=Dict{String,Int}())
        record=store_trial(base,geometry,backend,cfg,start,VILLAGE_SECONDS;routes,blocked,forage)
        endswith(label,"-warm") && continue
        write(joinpath(out,name*".json"),JSON3.write((;record...,routes,blocked,forage...)))
        println((;name,plans=count(row->row.built,forage.foodSteps),steps=length(forage.foodSteps),
            pickups=record.stats.picks,unloaded=record.stats.unloaded))
    end
end

function run_house_stores(source,out;compare_routes=false,compare_forage=false)
    (;geometry,mesh_path,source_sha,geometry_sha,mesh_sha)=godot_inputs(source,out,out)
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory) && base.config.stores=="personal"
    scene=LW.island_village(merge(NamedTuple(base.scene),(village_geometry=geometry,)),"four_houses")
    houses=Dict(h.owner=>h for h in LW.personal_houses(scene,LW.IDS))
    mesh=VillageEyes.MESH[]=RGBDCamera.load_mesh(mesh_path)
    backend=VillageGodot.Renderer(mesh,out)
    try
        conditions=(;seed=VILLAGE_SEED,mode=VILLAGE_MODE,actors=LW.IDS,seconds=VILLAGE_SECONDS,
            source_sha,geometry_sha,mesh_sha,layout=geometry.layout,julia=string(VERSION),
            threads=Threads.nthreads(),godot=backend.info,home=scene.home,houses,
            deer=false,trade=false,acorn_lesson=false,known_centres=true,
            house_lesson_actors=LW.IDS,house_storage_actors=LW.IDS,house_entry_focus=true,
            lesson="LW daylight guide and solo rehearsal, outside outing",
            gates="configured delivery via camp or own store, existing rest, contact and final approach",
            body_radius=LW.HUMAN_COLLISION_RADIUS,camp_radius=LW.HOME_ACTIVITY_RADIUS,
            starts=["doors (empty)","return (one fruit per person)","loaded (three fruit per person)"])
        println(conditions)
        flush(stdout)
        if compare_forage
            return compare_forage_routes(base,geometry,backend,conditions,out)
        elseif compare_routes
            return compare_store_routes(base,geometry,backend,conditions,out)
        end
        for label in ("doors","return","loaded","return-follow")
            follow=label=="return-follow"
            start=follow ? "return" : label
            seconds=follow ? VILLAGE_SECONDS+STORE_FOLLOW_SECONDS : VILLAGE_SECONDS
            record=store_trial(base,geometry,backend,conditions,start,seconds)
            write(joinpath(out,label*".json"),JSON3.write(record))
            for a in LW.IDS
                training=record.training[a]
                println((;start,actor=a,lesson=training.lesson["status"],
                    focus=count(v->v.actor==a && v.focus,record.visits),deposits=filter(r->r.actor==a,record.receipts)))
            end
            flush(stdout)
        end
    finally
        VillageEyes.FOOD_ROUTES[]=false
        VillageEyes.ENTRY_SURFACE_ENABLED[]=nothing
        VillageEyes.BACKEND[]=nothing
        close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    @assert length(ARGS)==2 || (length(ARGS)==3 && ARGS[3] in ("--routes","--forage-routes"))
    mode=get(ARGS,3,"")
    run_house_stores(ARGS[1],ARGS[2];compare_routes=mode=="--routes",compare_forage=mode=="--forage-routes")
end
