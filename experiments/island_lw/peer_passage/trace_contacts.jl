# Diagnostic only. The decision code never sees these positions or alternatives.
include("outing.jl")
load_outing_probe(("w.seconds=sec+1" =>
    "Main.contact_plans!(sec,w,plans,yaw,social_views,base_resistance_at)\n        ",))

const contact_frames=Dict{Int,Any}()
const last_contact_frame=Ref(0)
function contact_plans!(sec,w,plans,yaw,views,ground)
    sec+1<=last_contact_frame[] || return
    state=outing[]
    rows=Dict{String,Any}()
    for a in LW.IDS
        plan=get(plans,a,D())
        action=get(plan,"action","inactive")
        walk=action=="walk"
        heading=walk ? get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1]) : nothing
        peers=haskey(views,a) ? [(;id=p["ref"],angle=p["angle"],near=p["contact"]) for p in views[a]["peers"]] : []
        pending=get(state.pending,a,nothing)
        first_turn=pending!==nothing && pending.attempt.source==sec
        turn=first_turn ? pending.turn : 0.
        position=w.positions[a]
        function clearance(delta)
            span=get(plan,"approach_span",BODY_ACTION.walk_distance)
            endpoint=position.+span.*sincosd(yaw[a]+heading+delta)
            LW.movement_clear(w,position,endpoint,ground)
        end
        rows[a]=(;position,action,method=get(plan,"method",nothing),yaw=yaw[a],heading,turn,peers,
            near=get(state.near,a,nothing),pending=pending===nothing ? nothing : pending.peer,
            intended=first_turn ? atand(pending.axis...) : nothing,
            right_probability=first_turn ? snapshot(state.people[a].side,OUTING_MODE).right_probability : nothing,
            straight_clear=first_turn ? clearance(-turn) : nothing,
            opposite_clear=first_turn ? clearance(-2turn) : nothing,
            left_clear=walk ? clearance(-state.setting.turn) : nothing,
            right_clear=walk ? clearance(state.setting.turn) : nothing)
    end
    contact_frames[sec+1]=rows
end

function trace_contacts(source,output)
    report=JSON3.read(read(joinpath(@__DIR__,"outing.json")))
    @assert bytes2hex(open(sha256,source))==report.source_sha
    base=JSON3.read(read(source))
    results=NamedTuple[]
    println("Replay enabled seeds, original district, own doors, no deer / trade / teaching. ",
        report.seconds," s. Same steering, ground checks for diagnostics only.")
    for ref in report.runs
        ref.enabled || continue
        events=[(;actor=p.actor,t.peer,t.t,t.done,t.turn) for p in ref.people for t in p.turns if t.status=="touch"]
        empty!(contact_frames)
        last_contact_frame[]=maximum(e->e.done+1,events;init=0)
        @assert last_contact_frame[]<report.seconds
        outing[]=outing_state(ref.seed,true)
        trial=village_trial(base,"four_houses","doors",ref.seed,report.seconds)
        @assert ref.prefix_sha==bytes2hex(sha256(JSON3.write(trial[1:240])))
        people=[person_row(outing[].people[a],Tuple(report.home)) for a in LW.IDS]
        @assert JSON3.read(JSON3.write(people))==ref.people
        details=map(events) do e
            # If the initial discs already overlap, follow that overlap back
            # to its first tick, including the preceding decisions.
            start=e.t
            while start>1 && distance_between(contact_frames[start][e.actor].position,
                    contact_frames[start][e.peer].position)<=2HUMAN_COLLISION_RADIUS
                start-=1
            end
            history=map(max(1,start-2):e.done+1) do t
                function actor_frame(a)
                    idx=findfirst(==(a),LW.IDS)
                    row=contact_frames[t][a]
                    @assert row.position==trial[t].positions[idx]
                    (;row...,finish=trial[t+1].positions[idx])
                end
                (;t,actor=actor_frame(e.actor),peer=actor_frame(e.peer))
            end
            (;e...,first_contact=start<e.t ? start : e.done,history)
        end
        push!(results,(;seed=ref.seed,details))
        println("Matched ",ref.seed," | ",length(events)," actor contacts")
        flush(stdout)
    end
    mkpath(dirname(output))
    write(output,JSON3.write((;diameter=2HUMAN_COLLISION_RADIUS,results))*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    trace_contacts(ARGS[1],get(ARGS,2,joinpath(@__DIR__,"../../../outputs/peer-passage/contact_frames.json")))
end
