# Replay the six outings. Geometry is audit only.
include("gradient_compare.jl")
include("gradient_probe.jl")
load_gradient_probe(;steering="""
    Main.visibility_walk!(a,sec,now,plan,yaw[a],social_views,get(ground_receipts,a,nothing),
        ground_models[a]["structures"],w,high,houses,visual_illumination,local_lighting,peer_motion)
    """)

const visible_steps=NamedTuple[]
const blind_steps=NamedTuple[]
const image_half_angle=50. # gui-p5/village eye probe. Same yaw here, not a pixel test.

function sight_geometry(p,q,yaw,sight,high,houses,illumination,lighting)
    x,z=q.-p
    distance=hypot(x,z)
    sn,cs=sincosd(yaw)
    bearing=distance==0 ? 0. : atand(x*cs-z*sn,x*sn+z*cs)
    limit=min(12.,LW.local_visual_range(lighting,q,illumination,12.))
    blocked=any(o->LW.segment_hit(p,q,o,0.),high)
    valid=abs(bearing)<=sight["half_fov"] && distance<=limit && !blocked
    # Houses are open shelters in LW. Exclude either endpoint in the shelter.
    crossed=any(houses) do h
        r=p.-(h.x,h.z)
        s=q.-(h.x,h.z)
        min(hypot(r...),hypot(s...))>h.radius && passage_gap(r,s)<h.radius
    end
    (;bearing,distance,limit,blocked,valid,crossed,peripheral=abs(bearing)>image_half_angle)
end

# Isolate the effect of a pending pass after loss of its participant. No
# additional draw from the real walker, no simulated feedback into the run.
function fresh_pass(side,sec,choices,pending,span)
    resolve_method!(side.loop,pending.attempt.source,nothing,nothing;creditable=false)
    best=max(choices.left.field.expected,choices.right.field.expected)
    scale=span*(1-cosd(first(gradient_rules.angles)))
    options=filter(c->choices[Symbol(c["method"])].field.expected>choices.straight.field.expected,
        side_candidates(side,OUTING_MODE))
    for c in options
        c["priority"]+=(choices[Symbol(c["method"])].field.expected-best)/scale
    end
    choose_method!(side.loop,options,sec)["method"]
end

function movement_class(plan)
    plan["action"]=="walk" || return plan["action"]
    get(plan,"safety",false) && return "safety"
    for key in ("learning_target","camp_trade_target","house_target","social_peer")
        haskey(plan,key) && return key
    end
    "walk"
end

function visibility_walk!(a,sec,now,plan,yaw,views,receipt,structures,w,high,houses,illumination,lighting,motion)
    sight=get(views,a,nothing)
    ids=sight===nothing ? String[] : [p["ref"] for p in sight["peers"]]
    pending=get(outing[].pending,a,nothing)
    eligible=motion!==nothing
    lost=pending!==nothing && !(pending.peer in ids)
    person=outing[].people[a]
    shadow=lost && eligible && !isempty(ids) ? deepcopy(person.side) : nothing
    before=length(peer_steps)
    original=eligible && isempty(ids) ? copy(plan) : nothing
    function record(tracks,pressures,peer,choices,span)
        step=last(peer_steps)
        @assert sight["actor"]==a && sight["capture_us"]==now
        @assert [t.id for t in tracks]==ids && sum(pressures)==step.risk
        neighbors=map(tracks,pressures) do track,pressure
            id=track.id
            geometry=sight_geometry(w.positions[a],w.positions[id],yaw,sight,high,houses,illumination,lighting)
            reciprocal=haskey(views,id) && any(p->p["ref"]==a,views[id]["peers"])
            (;id,pressure,reciprocal,geometry...)
        end
        main=neighbors[argmax(pressures)]
        @assert main.id==peer.id
        changed=step.turn!=0 || step.pace!=1
        replacement=if lost && step.turn!=0
            selected=step.turn<0 ? "left" : "right"
            fresh=fresh_pass(shadow,sec,choices,pending,span)
            current=outing[].pending[a]
            @assert current.peer==peer.id && current.attempt.source==sec
            @assert fresh==selected==current.attempt.side
            (;previous=pending.peer,prior=pending.attempt.side,selected,fresh)
        end
        push!(visible_steps,(;step...,changed,lost,replacement,main,neighbors,
            movement=movement_class(plan),method=get(plan,"method",nothing),motion.heading,span))
    end
    gradient_walk!(a,sec,plan,yaw,sight,receipt,structures;audit=record,motion)
    @assert length(peer_steps)-before==Int(eligible && !isempty(ids))
    if lost
        closed=last(person.turns)
        @assert closed.peer==pending.peer && closed.done==sec+1 && closed.status==:unknown
        @assert !haskey(outing[].pending,a) || outing[].pending[a].peer in ids
    end
    if eligible && isempty(ids)
        @assert isequal(original,plan) && !haskey(peer_observations,a)
        push!(blind_steps,(;a,t=sec+1,pending=pending!==nothing,movement=movement_class(plan)))
    end
end

function visibility_summary(seed)
    changed=filter(s->s.changed,visible_steps)
    replacements=filter(s->s.replacement!==nothing,changed)
    (;seed,empty=length(blind_steps),empty_pending=count(s->s.pending,blind_steps),
      visible=length(visible_steps),tracks=sum(s->length(s.neighbors),visible_steps),
      positive=sum(s->count(n->n.pressure>0,s.neighbors),visible_steps),
      invalid=sum(s->count(n->!n.valid,s.neighbors),visible_steps),
      changed=length(changed),peripheral=count(s->s.main.peripheral,changed),
      only_peripheral=count(s->all(n->n.peripheral,s.neighbors),changed),
      through_house=count(s->s.main.crossed,changed),
      any_house=count(s->any(n->n.crossed && n.pressure>0,s.neighbors),changed),
      one_way=count(s->!s.main.reciprocal,changed),
      lost=count(s->s.lost,visible_steps),new_pass=length(replacements),
      different=count(s->s.replacement.fresh!=s.replacement.selected,replacements))
end

function visibility_audit(source)
    label="movement"
    ref=JSON3.read(read(joinpath(@__DIR__,"gradient.json")))
    @assert bytes2hex(open(sha256,source))==ref.source_sha
    base=JSON3.read(read(source))
    mkpath(gradient_dir)
    runs=NamedTuple[]
    movements=NamedTuple[]
    println("Four houses, doors, same 6 gradient seeds, 600 seconds, no deer/trade/training, ",
        "configured_peer_gradient enabled for all movement, release lost peer before steering")
    println(gradient_rules)
    flush(stdout)
    for run in ref.runs
        run.mode=="gradient" || continue
        empty!(visible_steps)
        empty!(blind_steps)
        reset_gradient!()
        state=outing[]=outing_state(run.seed,false)
        trial=village_trial(base,"four_houses","doors",run.seed,ref.seconds)
        people=[person_row(state.people[a],Tuple(gradient_reference.home)) for a in LW.IDS]
        positions=[f.positions for f in trial]
        push!(positions,[last(state.people[a].path)[2:3] for a in LW.IDS])
        changes=gradient_summary(positions)
        for movement in union([s.movement for s in visible_steps],[s.movement for s in blind_steps])
            matches=[s for s in visible_steps if s.movement==movement]
            push!(movements,(;run.seed,movement,visible=length(matches),changed=count(s->s.changed,matches),
                blind=count(s->s.movement==movement,blind_steps)))
        end
        metrics=encounter_metrics(positions,LW.IDS,ref.diameter)
        @assert length(visible_steps)==length(peer_steps)
        write(joinpath(gradient_dir,"$label-$(run.seed).json"),JSON3.write(visible_steps))
        trips=[t for p in people for t in p.trips]
        summary=(;visibility_summary(run.seed)...,contacts=length(metrics.episodes),metrics.pair_seconds,
            trips=length(trips),returns=count(t->t.arrival!==nothing,trips),
            loaded=count(t->t.arrival!==nothing && t.load>0,trips),
            pickups=sum(p->length(p.pickups),people),deposits=sum(p->p.unloaded,people))
        @assert changes.changed==summary.changed && changes.visible==summary.visible
        write(joinpath(gradient_dir,"$label-outing-$(run.seed).json"),
            JSON3.write((;run.seed,people,changes,metrics...)))
        println(summary)
        flush(stdout)
        push!(runs,summary)
    end
    @assert length(runs)==6
    totals=NamedTuple(k=>sum(r->r[k],runs) for k in keys(first(runs)) if k!=:seed)
    println(totals)
    write(joinpath(gradient_dir,"$label.json"),
        JSON3.write((;ref.source_sha,ref.seconds,image_half_angle,settings=gradient_rules,runs,totals,movements))*"\n")
    @assert totals.invalid==0
end

if abspath(PROGRAM_FILE)==@__FILE__
    visibility_audit(ARGS[1])
end
