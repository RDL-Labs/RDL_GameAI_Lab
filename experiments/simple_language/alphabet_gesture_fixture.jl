# 暫定固定: stationary awake actors, two held objects, alternating topics,
# first encounter points to the pair; subsequent turns use the letter alone.
# At most one question/repair per opportunity. No spontaneous social scheduling.
const ALPHABET_EXPERIMENT=(seeds=64,rounds=12,benchmark_repeats=40,
    initial_energy=90.,near_distance=3.,far_distance=40.)
function alphabet_fixture(seed=1;scenario="repair")
    w=LW.world(true);empty!(w.obstacles)
    a,b,c=LW.IDS
    for actor in LW.IDS
        w.bodies[actor]=LW.RDLBody.Body(10.,0.,ALPHABET_EXPERIMENT.initial_energy,0.)
    end
    w.positions[a]=(0.,0.)
    w.positions[b]=(0.,scenario=="far" ? -ALPHABET_EXPERIMENT.far_distance : -ALPHABET_EXPERIMENT.near_distance)
    w.positions[c]=(ALPHABET_EXPERIMENT.far_distance,0.)
    objects=[(id=1,kind=1,owner=a,location="held",x=0.,z=0.,color="red",size=.1),
             (id=2,kind=2,owner=a,location="held",x=0.,z=0.,color="blue",size=.2)]
    items=LW.portable_items((portable_items=objects,),w)
    minds=Dict(actor=>configured_alphabet_mind(actor;seed=seed+index) for (index,actor) in enumerate(LW.IDS))
    (w=w,items=items,minds=minds,a=a,b=b,c=c,yaw=scenario=="back_turned" ? 180. : 0.)
end
alphabet_event(id,source,text;motion=nothing,raised_ref=nothing,bearing=0.)=
    (id=id,source=source,text=text,motion=motion,raised_ref=raised_ref,bearing=bearing)

function alphabet_trial!(f;scenario="repair",details=false)
    rows=Any[];questions=0;shows=0;repeats=0
    # Producer knows its own held appearances; receiver gets no copy of this map.
    own=LW.item_inventory(f.items,f.a)["held"]
    targets=Dict(row["ref"]=>configured_alphabet_appearance(row) for row in own)
    words=Dict(id=>configured_alphabet_word!(f.minds[f.a],targets[id]) for id in sort(collect(keys(targets))))
    function receive!(observer,yaw,event)
        observation=configured_alphabet_observe(f.items,f.w,observer,yaw,event)
        learn_observed_words!(f.minds[observer].vocabulary,observation)
        observation
    end
    for round in 1:ALPHABET_EXPERIMENT.rounds
        target=1+mod(round-1,2);word=words[target]
        motion=scenario=="clear_show_no_question" ? :show :
            round<=2 && scenario!="no_gesture" ? :point : nothing
        event=alphabet_event("round:$round",f.a,word;motion,
            raised_ref=motion==:show ? target : nothing)
        observation=receive!(f.b,f.yaw,event)
        receive!(f.c,270.,event)
        response=configured_alphabet_response!(f.minds[f.b],observation,event.id*":response";
            question_enabled=!(scenario in ("no_question","clear_show_no_question")))
        repair=nothing;repaired=nothing
        if response.method=="question"
            questions+=1
            question=alphabet_event(event.id*":question",f.b,"";
                motion=scenario=="no_gesture" ? nothing : :question)
            question_seen=configured_alphabet_observe(f.items,f.w,f.a,180.,question)
            repair=configured_alphabet_repair!(f.minds[f.a],question_seen,event.id*":repair")
            if repair.method in ("show","repeat")
                shows+=repair.method=="show";repeats+=repair.method=="repeat"
                clarification=alphabet_event(event.id*":clarify",f.a,word;
                    motion=repair.method=="show" ? :show : nothing,
                    raised_ref=repair.method=="show" ? target : nothing)
                repaired=receive!(f.b,f.yaw,clarification)
                receive!(f.c,270.,clarification)
            end
        end
        details && push!(rows,(round=round,word=word,target_for_audit=target,
            observation=observation,response=response,repair=repair,repaired=repaired,
            prediction=observed_word_prediction(f.minds[f.b].vocabulary,word)))
    end
    # Separate word-only probe: no gesture and no intended referent supplied to B.
    probes=Any[]
    for id in sort(collect(keys(words)))
        event=alphabet_event("probe:$id",f.a,words[id])
        observation=configured_alphabet_observe(f.items,f.w,f.b,f.yaw,event)
        word=observation===nothing ? "" : observation.text
        prediction=observed_word_prediction(f.minds[f.b].vocabulary,word)
        # Correctness is evaluated only here, after prediction, outside the mind.
        push!(probes,(word=words[id],prediction=prediction,
            correct=prediction.appearance==targets[id]))
    end
    LW.item_audit!(f.items,f.w)
    (questions=questions,shows=shows,repeats=repeats,probes=probes,
        correct=sum(p.correct for p in probes),outsider_words=length(f.minds[f.c].vocabulary.evidence),
        rows=rows)
end
