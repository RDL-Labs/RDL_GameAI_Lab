using Test, JSON3, Random, Statistics, Serialization
include("../../src/lw/LW.jl")
include("trade_observation.jl")
include("voice_dialogue.jl")
include("../../src/lw/configured_paths/alphabet_gesture_local.jl")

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

println("CONDITIONS ",JSON3.write((rules=ALPHABET_GESTURE_LOCAL,experiment=ALPHABET_EXPERIMENT,
    normal_lw=false,shared_dictionary=false,fixed_gestures=["point","show","?"],
    initial_word_experience=0,scripted_topics=true,attention=true,illumination=1.)))

@testset "alphabet perception boundaries and private memory" begin
    f=alphabet_fixture();a,b,c=f.a,f.b,f.c
    show=alphabet_event("show",a,"Q";motion=:show,raised_ref=1)
    observation=configured_alphabet_observe(f.items,f.w,b,0.,show)
    @test observation.text=="Q" && length(observation.appearances)==1
    @test !occursin("kind",first(observation.appearances))
    @test !occursin("ref",first(observation.appearances))
    @test learn_observed_words!(f.minds[b].vocabulary,observation)
    before=deepcopy(f.minds[b].vocabulary.evidence)
    @test !learn_observed_words!(f.minds[b].vocabulary,observation)
    @test f.minds[b].vocabulary.evidence==before
    f.minds[a].production["secret-other-meaning"]="Q"
    @test configured_alphabet_observe(f.items,f.w,b,0.,show)==observation
    @test isempty(f.minds[a].vocabulary.evidence) && isempty(f.minds[c].vocabulary.evidence)
    @test configured_alphabet_observe(f.items,f.w,b,0.,show;attending=false)===nothing
    @test configured_alphabet_observe(f.items,f.w,c,270.,show)===nothing
    hidden=configured_alphabet_observe(f.items,f.w,b,180.,show)
    @test hidden.text=="Q" && isempty(hidden.appearances) && hidden.motion===nothing
    deaf=deepcopy(f);deaf.w.hearing[b]=false
    gesture_only=configured_alphabet_observe(deaf.items,deaf.w,b,0.,show)
    learn_observed_words!(deaf.minds[b].vocabulary,merge(gesture_only,(id="silent-show",)))
    @test gesture_only.text=="" && length(gesture_only.appearances)==1
    @test deaf.minds[b].vocabulary.evidence==before
    # A visible speaker pointing at a separately occluded ground object does not
    # transmit its appearance through the pointer. Geometry is checked separately.
    blocked=deepcopy(f)
    merge!(blocked.items["items"][1],LW.D("location"=>LW.ITEM_GROUND,"owner"=>nothing,"position"=>(2.,0.)))
    point=alphabet_event("point",a,"Q";motion=:point,bearing=90.)
    unblocked=configured_alphabet_observe(blocked.items,blocked.w,b,0.,point)
    @test length(unblocked.appearances)==2
    push!(blocked.w.obstacles,LW.RDLMigrationProbe.Circle(1.,-1.5,.2))
    occluded=configured_alphabet_observe(blocked.items,blocked.w,b,0.,point)
    @test occluded.motion==:point && length(occluded.appearances)==1
    @test !(first(observation.appearances) in occluded.appearances)
    UTTERANCE_LIVE_CONTEXT[]=(sentinel=true,)
    try
        @test_throws ErrorException configured_alphabet_observe(f.items,f.w,b,0.,show)
    finally
        UTTERANCE_LIVE_CONTEXT[]=nothing
    end
    # Stored, far and ground objects cannot be passed off as held show targets.
    for (location,owner,position) in ((LW.ITEM_STORED,a,(0.,0.)),
            (LW.ITEM_GROUND,nothing,(0.,40.)),(LW.ITEM_HELD,c,(0.,0.)))
        alternate=deepcopy(f)
        merge!(alternate.items["items"][1],LW.D("location"=>location,"owner"=>owner,"position"=>position))
        observed=configured_alphabet_observe(alternate.items,alternate.w,b,0.,show)
        @test observed.motion==:show && isempty(observed.appearances)
    end
    # A question is a gesture with no lexical appearance pairing.
    question=configured_alphabet_observe(f.items,f.w,a,180.,alphabet_event("?",b,"";motion=:question))
    @test question.motion==:question && isempty(question.appearances)
    @test !learn_observed_words!(f.minds[a].vocabulary,question)
    # Two owners can learn contradictory associations for exactly the same letter.
    f.w.positions[c]=(3.,0.)
    other=configured_alphabet_observe(f.items,f.w,c,270.,alphabet_event("other",a,"Q";motion=:show,raised_ref=2))
    for i in 1:3
        learn_observed_words!(f.minds[b].vocabulary,merge(observation,(id="b:$i",)))
        learn_observed_words!(f.minds[c].vocabulary,merge(other,(id="c:$i",)))
    end
    @test observed_word_prediction(f.minds[b].vocabulary,"Q").appearance!=
        observed_word_prediction(f.minds[c].vocabulary,"Q").appearance
    # Same symbol can remain ambiguous with contradictory personal evidence.
    ambiguous=ObservedVocabulary()
    for i in 1:3, obs in (observation,other)
        learn_observed_words!(ambiguous,merge(obs,(id="$(obs.id):$i",)))
    end
    @test observed_word_prediction(ambiguous,"Q").status=="ambiguous"
    io=IOBuffer();serialize(io,f.minds);seekstart(io);restored=deserialize(io)
    @test restored[b].vocabulary.evidence==f.minds[b].vocabulary.evidence
    @test restored[b].vocabulary.seen==f.minds[b].vocabulary.seen
    @test configured_alphabet_word!(restored[a],"new")==configured_alphabet_word!(f.minds[a],"new")
    for i in 1:4
        @test configured_alphabet_response!(restored[b],observation,"restore:$i")==
            configured_alphabet_response!(f.minds[b],observation,"restore:$i")
    end
end

summaries=Dict{String,Any}();examples=Dict{String,Any}()
@testset "repair and controls; word-only probes" begin
    for scenario in ("repair","no_question","clear_show_no_question","no_gesture","far","back_turned")
        trials=[alphabet_trial!(alphabet_fixture(seed;scenario);scenario,details=seed==1) for seed in 1:ALPHABET_EXPERIMENT.seeds]
        for trial in trials
            @test trial.outsider_words==0
            @test all(p->length(p.word)==1 && only(p.word) in 'A':'Z',trial.probes)
        end
        summaries[scenario]=(trials=length(trials),questions=sum(t.questions for t in trials),
            shows=sum(t.shows for t in trials),repeats=sum(t.repeats for t in trials),
            correct_word_probes=sum(t.correct for t in trials),probe_count=2length(trials),
            both_words=sum(t.correct==2 for t in trials))
        examples[scenario]=first(trials)
        # Do not assert stochastic learning counts. Controls have no identifying evidence.
        scenario in ("no_question","no_gesture","far","back_turned") && @test all(t.correct==0 for t in trials)
        scenario=="clear_show_no_question" && @test all(t.correct==2 for t in trials)
    end
end

# Warmed sequential end-to-end LOCAL dialogue. Fixture setup, compile, file IO and
# assertions excluded. Includes sensing/selection/learning and final item audit.
alphabet_trial!(alphabet_fixture())
measurements=Any[]
for seed in 1:ALPHABET_EXPERIMENT.benchmark_repeats
    f=alphabet_fixture(seed)
    measured=@timed alphabet_trial!(f)
    push!(measurements,(seconds=measured.time,bytes=measured.bytes,gc_seconds=measured.gctime))
end
benchmark=(repeats=length(measurements),rounds=ALPHABET_EXPERIMENT.rounds,
    median_seconds=median(m.seconds for m in measurements),
    min_seconds=minimum(m.seconds for m in measurements),max_seconds=maximum(m.seconds for m in measurements),
    median_bytes=median(m.bytes for m in measurements),gc_seconds=sum(m.gc_seconds for m in measurements))
output=(conditions=ALPHABET_EXPERIMENT,summary=summaries,examples=examples,benchmark=benchmark,measurements=measurements)
open(joinpath(@__DIR__,"alphabet_gesture_result.json"),"w") do io
    JSON3.pretty(io,output)
end
println("SUMMARY ",JSON3.write(summaries))
println("BENCHMARK ",JSON3.write(benchmark))
