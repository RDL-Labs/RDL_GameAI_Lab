# Four-house local experiment. The only state carried into the next
# encounter and request is A's own social relation memory.
include("relative_motion.jl")
const TRUST_RULES=merge(gradient_rules,(relative=true,max_step=BODY_ACTION.run_distance))
const TRUST_SPACE=configured_personal_space(BODY_ACTION;enabled=true)

function trust_frame(setting)
    report=JSON3.read(read(joinpath(@__DIR__,"relative_motion.json")))
    @assert report.source_sha==SPACE_REFERENCE.source_sha && report.diameter==TRUST_RULES.diameter
    run=only(r for r in report.runs if r.seed==setting.seed && r.mode=="combined" && r.runner===nothing)
    frame=only(f for f in run.history if f.t==setting.t)
    @assert Tuple(p.actor for p in frame.people)==LW.IDS[1:2]
    frame
end

function trust_view(t,positions,yaw)
    a,b=LW.IDS[1:2]
    world=LW.world(true)
    world.positions[a],world.positions[b]=positions
    LW.social_sight(world,a,yaw,t*1_000_000;illumination=1.,peer_ids=(a,b))
end

# Re-run the recorded proposals, not the recorded verdict. The observer only
# receives a coarse view and a touch signal. The two-person fixture is isolated.
function trust_encounter!(owner,frame,t)
    a=owner["actor"]
    proposal=first(frame.people)
    points=[Tuple(first(path)) for path in frame.paths]
    strides=[Tuple(p.delta) for p in frame.people]
    decision=proposal.decision
    step_heading=decision.heading+decision.turn
    yaw=atand(first(strides)...)-step_heading
    sight=trust_view(t-1,points,yaw)
    reset_gradient!()
    tracks=observed_peers!(a,sight,nothing,TRUST_RULES)
    memory=avoidance_memory()
    step=hypot(first(strides)...).*sincosd(step_heading)
    begin_avoidance!(memory,t,proposal.action,(decision.turn,decision.pace),tracks,step,TRUST_RULES)
    world_step=BodyContact.solve(points,strides,TRUST_RULES.diameter)
    touched=!isempty(world_step.impacts)
    avoidance_receipt!(memory,t,proposal.action,"performed",touched)
    following=touched ? nothing : trust_view(t,last.(world_step.paths),yaw+step_heading)
    touched || avoidance_sight!(memory,t+1,following)
    event=only(memory.events)
    @assert LW.social_passage_outcome!(owner,sight,event;following)
    @assert !LW.social_passage_outcome!(owner,sight,event;following)
    event.evidence
end

function trust_share!(owner,w,t)
    a,b=LW.IDS[1:2]
    k=LW.RDLBody.FRUIT_FOOD
    before=(w.inventory[a],w.inventory[b])
    context=LW.food_social_context(w.bodies[a])
    value=LW.food_aid_values(w.bodies[a],nothing,fill(k,w.inventory[a]))[k]
    w.seconds=Float64(t)
    op="share-$t"
    result=LW.communicate!(w,b,op,"give",a;food_kind=k,unsolicited=true)
    result["status"]=="transferred" || return false
    @assert (w.inventory[a],w.inventory[b])==before.+(1,-1)
    msg=only(m for m in LW.observe(w,a)["messages"] if m["id"]==b*":"*op)
    @assert msg["kind"]=="given" && msg["food_kind"]==k
    LW.social_relation_event!(owner,msg["sender"],"aid_received",msg["id"],t*1_000_000;
        outcome=msg["kind"],food_kind=msg["food_kind"],context,value)
end

trust_passage(owner,peer)=LW.social_mb_predict(owner,peer,"passage")
function trust_prediction(owner,peer)
    passage=trust_passage(owner,peer)
    space=passage_space_margin(passage,TRUST_SPACE)
    context=LW.food_social_context(LW.world(true).bodies[owner["actor"]])
    aid=LW.social_mb_predict(owner,peer,"aid_received";situation=context)
    (;space...,aid_probability=aid["probability"],passages=passage["evidence"],
        receipts=aid["success_evidence"])
end

# Match the same request and competing peer each time. Compare the actual
# candidate probabilities including the option of continuing alone.
function trust_request(owner)
    a,b,c=LW.IDS[1:3]
    pressure=LW.social_aid_pressure(LW.social_aid_state(a))
    situation=LW.food_social_context(LW.world(true).bodies[a])
    _,trace=LW.select_target([b,c],D(),pressure;relation=owner,seed="passage-trust",situation)
    mass=Dict(row["target"]=>p for (row,p) in zip(trace["candidates"],trace["probabilities"]))
    (;B=mass[b],C=mass[c],defer=mass[nothing])
end

# Independent re-encounters. Keep relative-speed pressure and the normal
# side choice, with no previous pain or method H on any branch.
function trust_walk(owner,seed,other,distance,bearing)
    a=owner["actor"]
    w=LW.world(true)
    w.positions[a]=(0.,0.)
    w.positions[other]=distance.*sincosd(bearing)
    sight=LW.social_sight(w,a,0.,0;illumination=1.,peer_ids=(a,other))
    reset_gradient!()
    outing[]=outing_state(seed,false)
    plan=D("action"=>"walk","direction"=>2,"approach_angle"=>0.)
    space_for=id->passage_space_margin(trust_passage(owner,id),TRUST_SPACE).margin
    gradient_walk!(a,0,plan,0.,sight,nothing,nothing;rules=TRUST_RULES,space_for)
    choice=only(peer_steps)
    (;distance,bearing,choice.risk,choice.turn,choice.pace)
end

function trust_case(setting,frame,collisions,sharing)
    a,b,c=LW.IDS[1:3]
    owner=LW.social_relations_state(a;relational=true)
    w=LW.world(true)
    history=NamedTuple[]
    for i in 1:setting.rounds
        t=setting.t+2(i-1)
        if collisions
            @assert trust_encounter!(owner,frame,t)==:touch
        end
        if sharing
            @assert trust_share!(owner,w,t+1)
        end
        push!(history,trust_prediction(owner,b))
    end
    @assert w.inventory[a]==(sharing ? setting.rounds : 0)
    request=trust_request(owner)
    end_us=(setting.t+2setting.rounds)*1_000_000
    @assert LW.social_mb_sleep_freeze!(owner,1,end_us)
    @assert LW.social_mb_sleep_review!(owner,1,end_us+1)
    @assert last(history)==trust_prediction(owner,b) && request==trust_request(owner)
    walks=[trust_walk(owner,setting.seed,b,d,bearing)
        for d in (1.,1.5,3.) for bearing in -90:15:90]
    control=trust_prediction(owner,c)
    (;collisions,sharing,history,request,control,walks)
end

function compare_trust()
    setting=configured_passage_history(enabled=true)
    frame=trust_frame(setting)
    println((;setting,actors=LW.IDS[1:3],observer=:A,peer=:B,other=:C,fruit=true,
        passage_history=true,anonymous_touch=true,carry_pain=false,carry_method_H=false,
        fixed_next_choice=false,request_options=(:B,:C,:defer),sleep_review=true))
    flush(stdout)
    cases=[trust_case(setting,frame,touch,give) for (touch,give) in
        ((false,false),(true,false),(false,true),(true,true))]
    rows=map(cases) do c
        paired=zip(first(cases).walks,c.walks)
        changed=count(p->(p[1].turn,p[1].pace)!=(p[2].turn,p[2].pace),paired)
        stronger=count(p->p[2].risk>p[1].risk,paired)
        report=(;c.collisions,c.sharing,final=last(c.history),c.request,changed,stronger)
        println(report)
        (;report...,c.history,c.control)
    end
    baseline=first(cases).walks
    @assert cases[1].walks==cases[3].walks && cases[2].walks==cases[4].walks
    @assert cases[1].request==cases[2].request && cases[3].request==cases[4].request
    @assert all(c->c.control==last(first(cases).history),cases)
    @assert rows[4].final.margin>rows[1].final.margin && rows[4].request.B>rows[1].request.B
    @assert any(r->r[1].risk<r[2].risk,zip(baseline,cases[4].walks))
    mkpath(gradient_dir)
    write(joinpath(gradient_dir,"passage_trust.json"),
        JSON3.write((;setting,rows,baseline,after_touch=cases[2].walks))*"\n")
    cases
end

if abspath(PROGRAM_FILE)==@__FILE__
    compare_trust()
end
