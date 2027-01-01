# Opt-in four-resident experiment. The camera is used for the live outing.
# Guided and independent practice still use the existing daylight LW lesson.
include("run_godot.jl")

# Observation window only. Recheck the last-minute catch whose doorway
# crossing fell on the final tick of the ordinary sample.
const STORE_FOLLOW_SECONDS=60

function house_store_probe(probe,houses,visits,receipts)
    unreferenced_units=Dict(a=>0 for a in LW.IDS)
    pending=Dict{String,NamedTuple}()
    function account(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity=nothing)
        probe.storage(stage,sec,actor,w,stores,foods,cargo,maps,plan,status,activity)
        action=plan["action"]
        if stage==:before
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
        action=="deposit" || return
        before=pop!(pending,actor)
        @assert before.sec==sec && before.held==length(before.refs)==length(before.kinds)
        events=filter(e->e["actor"]==actor && e["kind"]=="unload" &&
            e["us"]==(sec+1)*1_000_000,activity["events"])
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

function run_house_stores(source,out)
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
        for label in ("doors","return","loaded","return-follow")
            follow=label=="return-follow"
            start=follow ? "return" : label
            seconds=follow ? VILLAGE_SECONDS+STORE_FOLLOW_SECONDS : VILLAGE_SECONDS
            visits,receipts=NamedTuple[],NamedTuple[]
            setup=probe->house_store_probe(probe,houses,visits,receipts)
            result=run_camera(base,geometry,true,seconds;backend,start,all_houses=true,probe_setup=setup)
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
            write(joinpath(out,label*".json"),JSON3.write(record))
            for a in LW.IDS
                training=record.training[a]
                println((;start,actor=a,lesson=training.lesson["status"],
                    focus=count(v->v.actor==a && v.focus,visits),deposits=filter(r->r.actor==a,receipts)))
            end
            flush(stdout)
        end
    finally
        VillageEyes.BACKEND[]=nothing
        close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_house_stores(ARGS...)
end
