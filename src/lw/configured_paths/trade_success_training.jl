# 暫定固定・局所研修専用: configured_trade_success_training_setup(false) が既定。
# caller が参加者、有限の時間/回数、役割順、実在する教材と公開する食品kind/capを指定する。
# 所有者本人の指定kindの在庫から min(cap, own_count) だけを公開提示する教材設定であり、
# 相手の全倉庫を観測したことにはしない。open_stores=false の通常観測を使う。
# 提案/継続/逆提案/拒否/受諾は既存の選択、通信、実移転、本人の評価に任せる。
# 成功まで再抽選せず、成功記録・語彙・好み・H・RNG・他者の在庫認識を注入しない。
# 通常LWには未接続。course と世界/本人stateを一緒に保存する。記録先は course.records。
# 将来は本人が選ぶ練習目的、公開提示、相手/教材選択へ置換する。

function configured_trade_success_training_setup(enabled=false;actors=nothing,source=nothing,
        start_us=nothing,finish_us=nothing,max_steps=nothing)
    enabled isa Bool || error("trade success training flag must be Bool")
    enabled || return D("enabled"=>false)
    actors===nothing && error("trade success training requires participants")
    training_actors=String.(collect(actors))
    length(training_actors)>=2 && length(unique(training_actors))==length(training_actors) &&
        all(actor->actor in IDS,training_actors) || error("trade success training participants")
    source isa AbstractString && !isempty(source) || error("trade success training source")
    start_us isa Integer && !(start_us isa Bool) && start_us>=0 &&
        finish_us isa Integer && !(finish_us isa Bool) && finish_us>start_us &&
        finish_us<=typemax(Int)-ITEM_OFFER_TTL_US || error("trade success training time window")
    max_steps isa Integer && !(max_steps isa Bool) && 0<max_steps<=typemax(Int) ||
        error("trade success training step limit")
    D("enabled"=>true,"actors"=>training_actors,"source"=>String(source),
        "start_us"=>Int(start_us),"finish_us"=>Int(finish_us),"max_steps"=>Int(max_steps),
        "steps"=>0,"last_us"=>-1,"status"=>"active","receipts"=>D(),"records"=>Any[])
end

# Public quantities are configured presentations by their owner. This adapter
# reads only the explicitly named kind; a received packet is not a stock survey.
function configured_trade_success_training_announcements(course,foods,w,announced_terms,attending)
    announced_terms isa AbstractDict || error("trade success training announced_terms must be a dictionary")
    announcements=D()
    for (actor,term) in announced_terms
        actor in course["actors"] || error("trade success training announcement owner")
        kind=item_field(term,:kind,nothing);cap=item_field(term,:cap,nothing)
        kind isa Integer && !(kind isa Bool) && kind in RDLBody.FOOD_KIND_IDS ||
            error("trade success training announcement kind")
        cap isa Integer && !(cap isa Bool) && 0<=cap<=4 ||
            error("trade success training announcement cap must fit ordinary offer terms")
        foods===nothing && error("trade success training food announcement requires personal food")
        attending(actor) && body_alive(w.bodies[actor]) || continue
        owner_count=foods.personal[actor][kind]
        announcements[actor]=Dict(Int(kind)=>min(Int(cap),owner_count))
    end
    announcements
end

function configured_trade_success_training_view(course,items,foods,w,home,yaw,actor,now,announcements;
        visual_obstacles=w.obstacles,illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    view=item_visible(items,w,home,actor,yaw[actor],now;
        open_stores=false,foods,visual_obstacles,illumination,lighting)
    filter!(peer->peer in course["actors"],view["trade_partners"])
    filter!(offer->offer["proposer"] in course["actors"],view["incoming"])
    # Only a currently contacting participant can receive the public display.
    view["announced_food_offers"]=D(peer=>copy(announcements[peer]) for peer in view["trade_partners"]
        if haskey(announcements,peer))
    view
end

function configured_trade_success_training_learning(states,relations,actors)
    D(actor=>begin
        state=states[actor]
        memory=get(state,"exchange_relations",Any[])
        relation=relations===nothing ? nothing : relations[actor]
        peers=relation===nothing ? D() : get(relation,"peers",D())
        D("exchange_successes"=>sum((entry["successes"] for entry in memory);init=0),
            "exchange_failures"=>sum((entry["failures"] for entry in memory);init=0),
            "exchange_relations"=>length(memory),
            "recalled_choices"=>get(state,"exchange_recalled_choices",0),
            "social_trade_samples"=>sum((peer["trade_value_samples"] for peer in values(peers));init=0))
    end for actor in actors)
end

function configured_trade_success_training_step!(course,items,foods,w,stores,states,maps,relations,
        home,yaw,actor,now;announced_terms=D(),guts=nothing,kitchen=actor->nothing,
        attending=actor->true,observation_context=nothing,visual_obstacles=w.obstacles,
        illumination=AmbientVision.illumination(w.seconds),lighting=nothing)
    get(course,"enabled",false) || return D("status"=>"disabled","plan"=>nothing,"receipt"=>nothing)
    actor in course["actors"] || error("trade success training actor")
    now isa Integer && !(now isa Bool) && 0<=now<=typemax(Int)-ITEM_OFFER_TTL_US ||
        error("trade success training time")
    announced_terms isa AbstractDict || error("trade success training announced_terms must be a dictionary")
    participant_attendance=D(participant=>attending(participant) for participant in course["actors"])
    all(attendance isa Bool for attendance in values(participant_attendance)) ||
        error("trade success training attending must return Bool")
    # Explicit caller inputs identify the operation; mutable world/learned state
    # does not. Another participant may legitimately change those before replay.
    signature=D("announced_terms"=>deepcopy(announced_terms),"attendance"=>participant_attendance,
        "home"=>collect(home),"source"=>course["source"],"actors"=>copy(course["actors"]),
        "start_us"=>course["start_us"],"finish_us"=>course["finish_us"],"max_steps"=>course["max_steps"])
    # One caller-chosen role per step, no selection retry. Replay is read-only,
    # including replay after the final allowed step or after another actor acted.
    previous=get(course["receipts"],actor,nothing)
    if previous!==nothing && previous["us"]==now
        previous["signature"]==signature || error("conflicting trade success training step")
        return deepcopy(previous)
    end
    now<course["last_us"] && error("trade success training clock rewind")
    course["status"]=="active" || return D("actor"=>actor,"us"=>Int(now),
        "status"=>course["status"],"plan"=>nothing,"receipt"=>nothing)
    if now<course["start_us"] || now>=course["finish_us"] || course["steps"]>=course["max_steps"]
        status=now<course["start_us"] ? "before_training" :
            now>=course["finish_us"] ? "time_limit" : "step_limit"
        status=="before_training" || (course["status"]=status)
        return D("actor"=>actor,"us"=>Int(now),"status"=>status,"plan"=>nothing,"receipt"=>nothing)
    end
    for participant in course["actors"]
        haskey(states,participant) && states[participant]["actor"]==participant &&
            haskey(w.bodies,participant) && haskey(yaw,participant) ||
            error("trade success training participant state")
    end
    # The caller supplies sleep/attention availability; normal body collapse also
    # blocks observation. No notice is delivered to an inactive learner here.
    active_participants=D(participant=>(participant_attendance[participant] &&
        body_alive(w.bodies[participant]) && !configured_collapse_active(w.bodies[participant]))
        for participant in course["actors"])
    training_attending=participant->get(active_participants,participant,false)
    announcements=configured_trade_success_training_announcements(course,foods,w,announced_terms,training_attending)
    learning_before=configured_trade_success_training_learning(states,relations,course["actors"])
    previous_outcomes=Set((participant,record["source"],record["status"],record["us"])
        for participant in course["actors"]
        for record in get(get(states[participant],"social",D()),"records",Any[]))
    item_expire!(items,now)
    views=D()
    for participant in course["actors"]
        training_attending(participant) || continue
        view=configured_trade_success_training_view(course,items,foods,w,home,yaw,participant,now,announcements;
            visual_obstacles,illumination,lighting)
        views[participant]=view
        item_social_observe!(states[participant],view;
            relation=relations===nothing ? nothing : relations[participant])
    end
    relation=relations===nothing ? nothing : relations[actor]
    plan=training_attending(actor) ? item_social_plan!(states[actor],views[actor],w.bodies[actor],
        guts===nothing ? nothing : guts[actor],foods===nothing ? nothing : foods.personal[actor],now;
        map=maps===nothing ? nothing : maps[actor],kitchen=kitchen(actor),relation) : nothing
    receipt=nothing
    status=training_attending(actor) ? "no_selection" : "not_attending"
    if plan!==nothing
        operation=course["source"]*":step:"*string(course["steps"]+1)*":"*actor
        receipt=configured_negotiation_execute!(items,foods,w,stores,home,states,actor,operation,plan["action"],now;
            attending=training_attending,observation_context,
            item_id=get(plan,"item_id",0),target=get(plan,"target",nothing),offer_id=get(plan,"offer_id",nothing),
            give_items=get(plan,"give_items",Int[]),want_items=get(plan,"want_items",Int[]),
            give_food=get(plan,"give_food",zeros(Int,length(RDLBody.FOOD_KIND_IDS))),
            want_food=get(plan,"want_food",zeros(Int,length(RDLBody.FOOD_KIND_IDS))))
        item_social_executed!(states[actor],plan,receipt;relation)
        status=receipt["status"]
    end
    # Acceptance resolves the recipient immediately and the proposer from their
    # own notice. Refresh both views; never fabricate a mirror success receipt.
    for participant in course["actors"]
        training_attending(participant) || continue
        view=configured_trade_success_training_view(course,items,foods,w,home,yaw,participant,now,announcements;
            visual_obstacles,illumination,lighting)
        item_social_observe!(states[participant],view;
            relation=relations===nothing ? nothing : relations[participant])
    end
    outcomes=Any[merge(deepcopy(record),D("actor"=>participant))
        for participant in course["actors"]
        for record in get(get(states[participant],"social",D()),"records",Any[])
        if !((participant,record["source"],record["status"],record["us"]) in previous_outcomes)]
    training_result=D("actor"=>actor,"us"=>Int(now),"status"=>status,
        "signature"=>signature,
        "plan"=>deepcopy(plan),"receipt"=>deepcopy(receipt),"announcements"=>deepcopy(announcements),
        "learning_before"=>learning_before,
        "learning_after"=>configured_trade_success_training_learning(states,relations,course["actors"]),
        "outcomes"=>outcomes)
    course["steps"]+=1;course["last_us"]=Int(now)
    course["steps"]>=course["max_steps"] && (course["status"]="step_limit")
    course["receipts"][actor]=deepcopy(training_result)
    push!(course["records"],deepcopy(training_result))
    training_result
end
