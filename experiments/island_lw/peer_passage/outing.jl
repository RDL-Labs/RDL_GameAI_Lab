# Four-house day 435 district, fresh residents. Only the disposable Julia
# source copy receives the local steering and measurement hooks.
using SHA
include("run.jl")
include("../village_encounters.jl")
function load_outing_probe(hooks=();steering="Main.outing_turn!(a,sec,plan,yaw[a],get(social_views,a,nothing))",
                           before_load="")
    load_village_probe((
    "if get(spec,:gradient_roll,false) && !approaching_food && basic_loop" =>
        steering*"\n            ",
    "sig=(phase,leg,action,get(plan,\"target\",nothing),status," =>
        "Main.outing_receipt!(sec,a,action,status,op,delivered,plan,food,w.positions[a])\n            ",
    "if island_life!==nothing && get(island_life,:observe_tick,nothing)!==nothing" =>
        "Main.outing_frame!(sec,w,previous,storage_stats[\"home_activity\"],cargo)\n        ",hooks...);before_load)
end

const OUTING_MODE=only(mode for mode in CONDITIONS if mode.practice && mode.residual)
const outing=Ref{NamedTuple}()
distance_between(a,b)=hypot((a.-b)...)

function outing_state(seed,enabled)
    rng=Xoshiro(seed)
    setting=configured_outing_passage(BODY_ACTION;enabled=true)
    people=Dict(a=>(;actor=a,side=walker(rand(rng,UInt64),setting.sides),
        trips=NamedTuple[],pickups=NamedTuple[],deposits=NamedTuple[],
        path=Tuple{Int,Float64,Float64}[],turns=NamedTuple[]) for a in LW.IDS)
    (;seed,enabled,setting=enabled ? setting : nothing,people,
        pending=Dict{String,NamedTuple}(),near=Dict{String,String}())
end

function outing_turn!(actor,sec,plan,yaw,sight)
    state=outing[]
    state.enabled || return
    if haskey(state.near,actor) && (sight===nothing ||
        !any(p->p["contact"] && p["ref"]==state.near[actor],sight["peers"]))
        delete!(state.near,actor)
    end
    plan["action"]=="walk" && !haskey(state.pending,actor) || return
    heading=get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1])
    peer=configured_outing_peer(state.setting,plan,sight,heading)
    (peer===nothing || peer==get(state.near,actor,nothing)) && return
    attempt=choose_side!(state.people[actor].side,OUTING_MODE,sec)
    turn=attempt.side=="right" ? state.setting.turn : -state.setting.turn
    plan["approach_angle"]=heading+turn
    state.near[actor]=peer
    state.pending[actor]=(;peer,attempt,axis=sincosd(yaw+heading),turn,travel=0.)
end

# World measurement only. Do not give the walker the other plan or exact
# location. Native LW has no person collision stop. Touch is a failed pass,
# even if the two centers are already separated again at the tick boundary.
include("encounter_metrics.jl")

function close_pass!(state,actor,sec,status,travel)
    pending=state.pending[actor]
    (;peer,attempt,turn)=pending
    person=state.people[actor]
    if status in (:touch,:passed)
        # The opt-in step forecast already owns the clearance evidence.
        # Retain side practice, without a second H update on contact.
        fixture=get(state,:running,nothing)
        mode=fixture!==nothing && fixture.relative && sec+1>=fixture.t ?
            merge(OUTING_MODE,(residual=false,)) : OUTING_MODE
        @assert finish_side!(person.side,mode,attempt,(;travel,passed=status==:passed))
    else
        resolve_method!(person.side.loop,attempt.source,nothing,nothing;creditable=false)
    end
    push!(person.turns,(;t=attempt.source+1,done=sec+1,peer,attempt.side,turn,status,travel))
    delete!(state.pending,actor)
    get(pending,:gradient,false) && delete!(state.near,actor)
end

function outing_feedback!(state,sec,positions)
    for actor in LW.IDS
        haskey(state.pending,actor) || continue
        pending=state.pending[actor]
        (;peer,attempt,axis)=pending
        gradient=get(pending,:gradient,false)
        # The walk hook can be skipped entirely. Never score a pass from
        # world coordinates without the observer's current confirmation.
        if gradient && get(state.near,actor,nothing)!=peer
            close_pass!(state,actor,sec,:unknown,pending.travel)
            continue
        end
        before=frames[end].positions
        i=findfirst(==(actor),LW.IDS)
        j=findfirst(==(peer),LW.IDS)
        r0=before[j].-before[i]
        r1=positions[peer].-positions[actor]
        travel=sec==attempt.source ? distance_between(positions[actor],before[i]) : pending.travel
        # A sliding path can touch and leave the surface within one second.
        # With the contact solver, use actual impacts, not an endpoint chord.
        touches=get(state,:touches,nothing)
        status=if iszero(travel)
            # Pressure is felt even if there was no executed side to score.
            :blocked
        elseif touches!==nothing && (actor,peer) in touches
            :touch
        elseif gradient && sec==attempt.source && hypot(r0...)<=2HUMAN_COLLISION_RADIUS
            # An existing overlap cannot establish a new contact.
            :unknown
        elseif touches===nothing && passage_gap(r0,r1)<=2HUMAN_COLLISION_RADIUS
            :touch
        elseif sum(r1.*axis)<=0
            :passed
        elseif !haskey(state.near,actor) || sec+1==trial_seconds[]
            :unknown
        else
            state.pending[actor]=merge(pending,(;travel))
            gradient && delete!(state.near,actor) # renew from sight next step
            continue
        end
        close_pass!(state,actor,sec,status,travel)
    end
end

function outing_receipt!(sec,actor,action,status,op,delivered,plan,food,position)
    person=outing[].people[actor]
    if hasproperty(outing[],:avoidance)
        # Project world contact to an anonymous bodily yes/no sample.
        touched=any(pair->first(pair)==actor,outing[].touches)
        memory=outing[].avoidance[actor]
        closed=avoidance_receipt!(memory,sec+1,action,status,touched)
        if closed && hasproperty(outing[],:passage)
            outing[].passage.receipt(actor,last(memory.events))
        end
    end
    if action=="pickup" && status=="picked_up"
        site=food[plan["food_ref"]+1]
        kind=get(site,:berry,false) ? "木苺" : site.appearance=="ridged_shell" ? "貝" :
            site.appearance=="brown_capped_ovoid" ? "ドングリ" : "果実"
        push!(person.pickups,(;t=sec+1,x=position[1],z=position[2],kind,op))
    elseif action=="deposit" && !isempty(delivered)
        push!(person.deposits,(;t=sec+1,refs=copy(delivered)))
    end
end

function outing_frame!(sec,w,previous,activity,cargo)
    state=outing[]
    outing_feedback!(state,sec,w.positions)
    for (i,a) in enumerate(LW.IDS)
        person=state.people[a]
        p=w.positions[a]
        sec==0 && push!(person.path,(0,frames[end].positions[i]...))
        p!=frames[end].positions[i] && push!(person.path,(sec+1,p...))
        sig=get(previous,a,())
        open_trip=!isempty(person.trips) && last(person.trips).arrival===nothing
        if !open_trip && length(sig)>=5 && sig[2]=="food" && sig[3] in ("walk","run","climb") &&
             sig[5]=="performed" && p!=frames[end].positions[i] &&
             distance_between(p,LW.ISLAND_DISTRICT.local_home)>LW.ISLAND_DISTRICT.clearing
            push!(person.trips,(depart=sec+1,arrival=nothing,load=0))
        elseif open_trip && LW.home_activity_inside(p,LW.ISLAND_DISTRICT.local_home)
            @assert any(e->e["us"]==village_sample_us(sec+1) && e["kind"]=="returns" &&
                        e["actor"]==a,activity["events"])
            person.trips[end]=merge(last(person.trips),(arrival=sec+1,load=count(!isnothing,cargo[a])))
        end
        if sec+1==trial_seconds[]
            # Items already in hand at setup have no pickup operation ID.
            # The house-store probe checks these separately at the transfer.
            unreferenced=get(get(state,:observe_geometry,(;)),:unreferenced_units,nothing)
            extra=unreferenced===nothing ? 0 : unreferenced[a]
            @assert sum(d->length(d.refs),person.deposits;init=0)+extra==activity["totals"][a]["unloaded_units"]
        end
    end
end

function person_row(person,home)
    (;actor,side,trips,pickups,deposits,turns)=person
    refs=[ref for d in deposits for ref in d.refs]
    @assert allunique(refs) && all(ref->any(p->p.op==ref,pickups),refs)
    @assert side.loop.trial===nothing
    maximum_lw=maximum(distance_between((x,z),home) for (_,x,z) in person.path)
    (;actor,trips,pickups,deposits,unloaded=length(refs),maximum_lw,turns,
      next_right=snapshot(side,OUTING_MODE).right_probability)
end

function follow_outing(base,seed,actor,trace,horizon)
    println("Replay unfinished trip through ",horizon," s | ",seed," ",actor)
    flush(stdout)
    outing[]=outing_state(seed,true)
    follow=village_trial(base,"four_houses","doors",seed,horizon)
    @assert follow[1:length(trace)]==trace
    person=outing[].people[actor]
    (;seed,actor,horizon,prefix_matched=length(trace),path=person.path,
      trips=person.trips,pickups=person.pickups,deposits=person.deposits)
end

function outing_report(source,output;seconds=600,seeds=20261007:20261012,example_seed=20261009,follow_seconds=1800)
    base=JSON3.read(read(source))
    home=Tuple(base.scene.home)
    @assert home==LW.ISLAND_DISTRICT.local_home && Tuple(base.scene.landscape.origin).+home==(1748,86)
    @assert 0<seconds<follow_seconds<base.clock.day_us÷1_000_000 && all(iszero,base.scene.initial_inventory)
    @assert example_seed in seeds
    houses=[h.rest_position for h in LW.personal_houses(LW.island_village(NamedTuple(base.scene),"four_houses"),LW.IDS)]
    clearing=LW.ISLAND_DISTRICT.clearing
    deposit=LW.HOME_ACTIVITY_RADIUS
    setting=configured_outing_passage(BODY_ACTION;enabled=true)
    println("Four empty-handed walkers, own doors | district only, no deer, trade or teaching | social sight on, daily delivery, fatigue, house idle retained")
    println("Island 435 | seconds=",seconds," native clock | seeds=",seeds," | clearing>",clearing,
        " home<=",deposit," | baseline vs observed single near peer, walk only ",setting,
        " | contact measured, no new collision stop | ",OUTING_MODE,
        " | follow unfinished trials to ",follow_seconds," s")
    flush(stdout)
    runs=NamedTuple[]
    example=NamedTuple[]
    extensions=NamedTuple[]
    for seed in seeds, enabled in (false,true)
        outing[]=outing_state(seed,enabled)
        trial=@timed village_trial(base,"four_houses","doors",seed,seconds)
        people=[person_row(outing[].people[a],home) for a in LW.IDS]
        if enabled && seed==example_seed
            example=[(;row...,path=outing[].people[row.actor].path) for row in people]
        end
        prefix_sha=bytes2hex(sha256(JSON3.write(trial.value[1:min(seconds,240)])))
        push!(runs,(;seed,enabled,people,prefix_sha))
        println((;seed,enabled,wall=round(trial.time;digits=2),
            trips=[(length(r.trips),count(t->t.arrival!==nothing,r.trips),length(r.pickups),
                r.unloaded,length(r.turns)) for r in people]))
        flush(stdout)
        for person in people
            if enabled && any(t->t.arrival===nothing,person.trips)
                push!(extensions,follow_outing(base,seed,person.actor,trial.value,follow_seconds))
                println(last(extensions).trips)
            end
        end
    end
    report=(;source_sha=bytes2hex(open(sha256,source)),julia=string(VERSION),seconds,seed_example=example_seed,
            home,clearing,deposit,houses,setting,mode=OUTING_MODE,runs,example,extensions)
    mkpath(dirname(output))
    write(output,JSON3.write(report)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    load_outing_probe()
    Base.invokelatest(outing_report,ARGS[1],get(ARGS,2,joinpath(@__DIR__,"../../../outputs/peer-passage/outing.json")))
end
