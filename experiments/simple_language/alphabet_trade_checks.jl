using Test, JSON3, Random, Statistics, Serialization
include("../../src/lw/LW.jl")
include("trade_observation.jl")
include("voice_dialogue.jl")
include("../../src/lw/configured_paths/alphabet_gesture_local.jl")
include("alphabet_gesture_fixture.jl")
include("../../src/lw/configured_paths/alphabet_trade_local.jl")

# 暫定固定: A demonstrates the same two objects separately to B and C using the
# previous 12-opportunity lesson. A then distributes one object to each learner,
# and leaves. Opposite initial preferences create a reason to trade, not a forced
# acceptance. One public request, one counterprice, one accept/hold opportunity.
const ALPHABET_TRADE_EXPERIMENT=(seeds=64,benchmark_repeats=40,preferred=4.,ordinary=.5,
    teaching="independent 12-opportunity clarification lessons",normal_lw=false)

function alphabet_trade_fixture(seed=1;scenario="learned")
    f=alphabet_fixture(seed)
    first_lesson=alphabet_trial!(f)
    f.w.positions[f.b]=(ALPHABET_EXPERIMENT.far_distance,0.)
    f.w.positions[f.c]=(0.,-ALPHABET_EXPERIMENT.near_distance)
    second_lesson=alphabet_trial!(merge(f,(b=f.c,c=f.b)))
    f.w.positions[f.b]=(0.,-.5);f.w.positions[f.c]=(.5,0.)
    stores=Dict(actor=>0 for actor in LW.IDS)
    # Real initial handovers. Separate from the subsequent negotiated exchange.
    for (ref,recipient) in ((1,f.b),(2,f.c))
        receipt=LW.item_execute!(f.items,nothing,f.w,stores,(0.,0.),f.a,"initial:$ref",
            "item_give",ref;item_id=ref,target=recipient)
        receipt["status"]=="given" || error("initial distribution failed")
    end
    f.w.positions[f.a]=(ALPHABET_EXPERIMENT.far_distance,0.)
    red=configured_alphabet_appearance(LW.item_inventory(f.items,f.b)["held"][1])
    blue=configured_alphabet_appearance(LW.item_inventory(f.items,f.c)["held"][1])
    high,low=ALPHABET_TRADE_EXPERIMENT.preferred,ALPHABET_TRADE_EXPERIMENT.ordinary
    preferences=Dict(f.b=>Dict(red=>low,blue=>high),f.c=>Dict(red=>high,blue=>low))
    trial=merge(f,(requester=f.b,supplier=f.c,stores=stores,headings=Dict(f.b=>45.,f.c=>225.),
        preferences=preferences,trade_loops=Dict(actor=>LW.BasicLoop("$actor:symbol-trade";probabilistic=true,seed=seed+index)
            for (index,actor) in enumerate((f.b,f.c))),sessions=Dict{String,Any}(),
        lessons=(requester=first_lesson.correct,supplier=second_lesson.correct)))
    if scenario=="requester_unlearned"
        empty!(trial.minds[f.b].vocabulary.evidence)
    elseif scenario=="supplier_unlearned"
        empty!(trial.minds[f.c].vocabulary.evidence)
    elseif scenario=="supplier_swapped"
        # Different personal associations, not a global truth check.
        for evidence in values(trial.minds[f.c].vocabulary.evidence)
            rv,bv=get(evidence,red,0.),get(evidence,blue,0.)
            evidence[red]=bv;evidence[blue]=rv
        end
    elseif scenario=="no_stock" || scenario=="no_payment"
        actor,ref=scenario=="no_stock" ? (f.c,2) : (f.b,1)
        receipt=LW.item_execute!(f.items,nothing,f.w,stores,(0.,0.),actor,"remove-held","item_drop",3;item_id=ref)
        receipt["status"]=="dropped" || error("fixture removal failed")
    elseif scenario=="deaf_supplier"
        trial.w.hearing[f.c]=false
    elseif scenario=="supplier_keeps_own"
        trial.preferences[f.c][red]=low;trial.preferences[f.c][blue]=high
    end
    trial
end

function alphabet_trade_run(seed;scenario="learned")
    f=alphabet_trade_fixture(seed;scenario)
    result=configured_alphabet_trade!(f;request_audio=scenario!="no_request_symbol",
        reply_audio=scenario!="no_reply_symbol")
    f,result
end

println("CONDITIONS ",JSON3.write((experiment=ALPHABET_TRADE_EXPERIMENT,
    local_rules=ALPHABET_TRADE_LOCAL,roles=["request","offer","accept","decline","?"],
    learned_letters=true,shared_dictionary=false,private_stores=true,food=false)))

@testset "learned production and no dictionary fallback" begin
    memory=ObservedVocabulary();appearance="observed-shape"
    @test configured_alphabet_learned_word(memory,appearance)===nothing
    for i in 1:2
        learn_observed_words!(memory,(id="learn:$i",text="R",appearances=[appearance]))
    end
    @test configured_alphabet_learned_word(memory,appearance).word=="R"
    @test configured_alphabet_trade_decode(memory,(text="R",motion=:request),:request)==appearance
    @test configured_alphabet_trade_decode(memory,(text="R",motion=:offer),:request)===nothing
    @test configured_alphabet_trade_decode(memory,(text="",motion=:request),:request)===nothing
    @test configured_alphabet_learned_word(memory,"unseen-shape")===nothing
end

summaries=Dict{String,Any}();examples=Dict{String,Any}();success_seed=nothing
@testset "learned request, counterprice and physical barter" begin
    for scenario in ("learned","requester_unlearned","supplier_unlearned","supplier_swapped",
            "no_stock","no_payment","no_request_symbol","no_reply_symbol","deaf_supplier","supplier_keeps_own")
        counts=Dict{String,Int}();requests=0;replies=0;offers=0;both_learned=0
        for seed in 1:ALPHABET_TRADE_EXPERIMENT.seeds
            f,result=alphabet_trade_run(seed;scenario)
            status=result["status"];counts[status]=get(counts,status,0)+1
            requests+=any(m->m.event.id=="trade:request",result["messages"])
            replies+=any(m->m.event.id=="trade:payment-word",result["messages"])
            offers+=haskey(result,"offer")
            both_learned+=f.lessons.requester==2 && f.lessons.supplier==2
            @test isempty(f.minds[f.requester].production) && isempty(f.minds[f.supplier].production)
            @test LW.item_audit!(f.items,f.w)===nothing
            @test isempty(f.items["offers"])
            for message in result["messages"]
                @test message.observed===nothing || isempty(message.observed.appearances)
                if !isempty(message.event.text)
                    @test haskey(f.minds[message.source].vocabulary.evidence,message.event.text)
                end
            end
            if status=="exchanged"
                @test f.items["items"][1]["owner"]==f.supplier
                @test f.items["items"][2]["owner"]==f.requester
                @test f.items["counts"]["exchanged"]==1
                if scenario=="learned" && success_seed===nothing
                    global success_seed=seed
                    examples["successful"]=(seed=seed,lessons=f.lessons,result=result)
                end
            else
                @test f.items["counts"]["exchanged"]==0
            end
            seed==1 && (examples[scenario]=(seed=seed,lessons=f.lessons,result=result))
        end
        summaries[scenario]=(seeds=ALPHABET_TRADE_EXPERIMENT.seeds,both_learned_before_ablation=both_learned,
            requests=requests,price_replies=replies,world_offers=offers,statuses=counts)
        if !(scenario in ("learned","supplier_keeps_own"))
            @test get(counts,"exchanged",0)==0
        end
    end
end

@testset "teacher privacy, persistence and duplicate delivery" begin
    @test success_seed!==nothing
    f=alphabet_trade_fixture(success_seed)
    detached=deepcopy(f)
    empty!(detached.minds[f.a].production)
    detached.minds[f.a].production["unrelated"]="Z"
    @test configured_alphabet_trade!(f)==configured_alphabet_trade!(detached)
    before=deepcopy(f.items)
    cached=configured_alphabet_trade!(f)
    @test f.items==before
    @test cached["status"]=="exchanged"
    @test_throws ErrorException configured_alphabet_trade!(f;reply_audio=false)
    @test_throws ArgumentError configured_alphabet_trade!(f;episode="second")
    io=IOBuffer();serialize(io,f);seekstart(io);restored=deserialize(io)
    @test configured_alphabet_trade!(restored)==cached
    @test restored.items==before
    # Also restore BEFORE action: choices, words and transfers continue identically.
    fresh=alphabet_trade_fixture(success_seed)
    io=IOBuffer();serialize(io,fresh);seekstart(io);restored=deserialize(io)
    @test configured_alphabet_trade!(fresh)==configured_alphabet_trade!(restored)
    @test fresh.items==restored.items
    # The world receipt itself is idempotent, not only the dialogue cache.
    receipt=cached["receipt"]
    repeated=LW.item_execute!(f.items,nothing,f.w,f.stores,(0.,0.),f.requester,"trade:finish",
        "item_accept",ALPHABET_TRADE_LOCAL.start_us+ALPHABET_TRADE_LOCAL.step_us;offer_id=cached["offer"]["offer_id"])
    @test repeated==receipt
    @test f.items==before
end

# Warm end-to-end negotiation only; lessons, fixtures, serialization and JSON IO excluded.
configured_alphabet_trade!(alphabet_trade_fixture(success_seed))
measurements=Any[]
for seed in 1:ALPHABET_TRADE_EXPERIMENT.benchmark_repeats
    f=alphabet_trade_fixture(seed)
    measured=@timed configured_alphabet_trade!(f)
    push!(measurements,(seconds=measured.time,bytes=measured.bytes,gc_seconds=measured.gctime,status=measured.value["status"]))
end
successful=filter(m->m.status=="exchanged",measurements)
benchmark=(repeats=length(measurements),median_seconds=median(m.seconds for m in measurements),
    min_seconds=minimum(m.seconds for m in measurements),max_seconds=maximum(m.seconds for m in measurements),
    median_bytes=median(m.bytes for m in measurements),gc_seconds=sum(m.gc_seconds for m in measurements),
    exchanges=length(successful),exchange_median_seconds=isempty(successful) ? nothing : median(m.seconds for m in successful))
open(joinpath(@__DIR__,"alphabet_trade_result.json"),"w") do io
    JSON3.pretty(io,(conditions=ALPHABET_TRADE_EXPERIMENT,summary=summaries,examples=examples,benchmark=benchmark,measurements=measurements))
end
println("SUMMARY ",JSON3.write(summaries))
println("BENCHMARK ",JSON3.write(benchmark))
