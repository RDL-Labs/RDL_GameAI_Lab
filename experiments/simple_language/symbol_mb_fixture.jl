# Local-only fixture. Caller loads LW and explicitly includes symbol_relations
# into LW. No normal LW behavior or existing language mode is changed.
isdefined(@__MODULE__,:SYMBOL_MB_LOCAL) ||
    include("../../src/lw/configured_paths/symbol_mb_local.jl")

function symbol_mb_fixture(seed=1)
    w=LW.world(true);empty!(w.obstacles)
    length(LW.IDS)>=3 || error("symbol fixture requires three actors")
    a,b,c=LW.IDS[1:3]
    for actor in LW.IDS
        w.bodies[actor]=LW.RDLBody.Body(10.,0.,SYMBOL_MB_LOCAL.initial_energy,0.)
        w.positions[actor]=(SYMBOL_MB_LOCAL.far_distance,0.)
    end
    w.positions[a]=(0.,0.)
    w.positions[b]=(0.,-SYMBOL_MB_LOCAL.near_distance)
    w.positions[c]=(2.,-SYMBOL_MB_LOCAL.near_distance)
    # Non-food custom kind. The symbol learner sees only remembered appearance.
    items=LW.portable_items((portable_items=[(id=1,kind=SYMBOL_MB_LOCAL.object_kind,
        owner=a,location="held",x=0.,z=0.,color="magenta",
        size=SYMBOL_MB_LOCAL.object_size,light_source=.02)],),w)
    landmarks=LW.prepare_landmark_objects([
        (x=-6.,z=12.,radius=2.5,height=4.,color="cyan"),
        (x=5.,z=16.,radius=3.,height=5.,color="amber"),
        (x=0.,z=24.,radius=3.,height=7.,color="violet")])
    actors=(a,b,c)
    minds=Dict(actor=>LW.symbol_memory(actor;seed=seed+i) for (i,actor) in enumerate(actors))
    refs=Dict(actor=>Dict(topic=>"$actor:local-symbol-target:$i" for (i,topic) in
        enumerate(("object","place","action","episode"))) for actor in actors)
    payloads=Dict(actor=>Dict{String,Any}() for actor in actors)
    owner_memories=Dict{String,Any}()
    audit=Any[]
    f=(w=w,items=items,landmarks=landmarks,a=a,b=b,c=c,minds=minds,
        refs=refs,payloads=payloads,owner_memories=owner_memories,audit=audit)
    for (actor_index,actor) in enumerate(actors)
        own_items=LW.incidental_item_state(actor,seed+actor_index)
        own_map=LW.mb_map_state(actor)
        own_general=LW.general_sleep_state()
        own_bundles=LW.bundle_state(actor)

        # Fixed initial observation/experience opportunities. These are seed
        # materials already in each actor's memory, not knowledge of any word.
        feature=first(configured_symbol_mb_item_features(f,actor,0))
        object_ref=refs[actor]["object"]
        own_items["memory"][object_ref]=LW.D("method"=>object_ref,
            "feature"=>deepcopy(feature),"context"=>LW.D("observation"=>true),
            "attempts"=>0,"successes"=>0,"cost_total"=>0.,"last_success"=>nothing,"last_us"=>0)
        payloads[actor][object_ref]=own_items["memory"][object_ref]

        frame=configured_symbol_mb_scene(f,actor,0)
        frame===nothing && error("fixture place must be observed")
        # Existing mb_map node representation, precomputed features avoid a
        # lazy cache write into the registered payload during later matching.
        own_map["nodes"][frame.key]=LW.D("signature"=>frame.signature,
            "features"=>deepcopy(frame.features),"home"=>false,"food"=>false,"seen"=>0)
        own_map["current"]=frame;own_map["current_us"]=0
        payloads[actor][refs[actor]["place"]]=own_map["nodes"][frame.key]

        # 暫定固定: own scan -> walk experiences are injected locally; this is
        # not a simulation of executing them or reading the teacher's memory.
        for (index,action) in enumerate(("scan","walk"))
            executed=index*SYMBOL_MB_LOCAL.event_interval_us
            LW.remember_general!(own_general,actor,"$actor:experience:$index",
                action,"succeeded",nothing,"exploration",executed;
                context=LW.D("observed_scene"=>frame.signature))
            record=deepcopy(last(own_general["history"]))
            record["operation"]=record["id"];record["capture_us"]=executed
            LW.remember_bundle!(own_bundles,record)
        end
        payloads[actor][refs[actor]["action"]]=first(own_general["history"])
        # Fixed local formation trigger, not inferred food pressure or reward.
        LW.form_bundle!(own_bundles,LW.D("actor"=>actor,"comparisons"=>1,
            "H"=>SYMBOL_MB_LOCAL.episode_fixture_H,
            "threshold"=>SYMBOL_MB_LOCAL.episode_fixture_threshold),
            SYMBOL_MB_LOCAL.episode_formation_us)
        payloads[actor][refs[actor]["episode"]]=first(own_bundles["active"])
        owner_memories[actor]=(items=own_items,map=own_map,general=own_general,bundles=own_bundles)
        for (ref,payload) in payloads[actor]
            LW.symbol_register!(minds[actor],ref,payload)
        end
    end
    f
end

function symbol_mb_teach!(f;rounds=SYMBOL_MB_LOCAL.rounds,teacher=f.a,
        learners=(f.b,),topics=("object","place","action","episode"))
    rounds>=0 || error("nonnegative teaching rounds required")
    words=Dict(topic=>LW.symbol_name!(f.minds[teacher],f.refs[teacher][topic]) for topic in topics)
    events=Any[];observations=Any[]
    start_index=length(f.audit)
    for round in 1:rounds,topic in topics
        index=start_index+length(events)+1
        event=symbol_mb_event("lesson:$teacher:$index",teacher,words[topic];
            us=SYMBOL_MB_LOCAL.episode_formation_us+index*SYMBOL_MB_LOCAL.event_interval_us)
        presentation=symbol_mb_presentation(f,topic)
        push!(events,event)
        for observer in learners
            observation=configured_symbol_mb_observe(f,observer,event,presentation)
            learned=observation.heard && LW.symbol_observe!(f.minds[observer],event.id,
                observation.text,observation.activations)
            push!(observations,(observer=observer,event=event,observation=observation,learned=learned))
        end
        # Audit-only truth is separate from public event and learner input.
        push!(f.audit,(event=event,topic_for_audit=topic,round=round))
    end
    (words=words,events=events,observations=observations)
end
