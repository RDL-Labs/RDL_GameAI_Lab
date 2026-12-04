using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_social_training_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/social_vocabulary_training.jl"))
isdefined(@__MODULE__,:social_training_fixture) || include("social_vocabulary_training_fixture.jl")

# Authored, observed course plus a small food-tasting vocabulary. The language
# packet test does not force a transaction or provide another owner's inventory.
function svc_food_words!(fixture)
    for actor in fixture.learners
        state=fixture.states[actor];own_map=fixture.maps[actor]
        for (word,kind) in (("かじつ",1),("さかな",5))
            LW.food_remember_taste!(own_map,kind,2,.5,0)
            LW.configured_symbol_mb_sync_food!(state,own_map;kind)
            ref=state["symbol_mb_language"]["kind_refs"][kind]
            for sample in 1:2
                LW.symbol_observe!(svt_memory(state),"camp-food:$kind:$sample",word,Dict(ref=>1.))
            end
        end
    end
    fixture
end
function svc_fixture(;enabled=true,terms=LW.SOCIAL_VOCABULARY_TRAINING_TERMS,absent=false)
    fixture=social_training_fixture(;enabled,terms)
    social_training_run!(fixture;attending=(actor,day)->!absent || actor!=last(fixture.learners))
    svc_food_words!(fixture)
end
function svc_call(actor,id;direction="buy",quantity=true)
    event=LW.D("id"=>id,"caller"=>actor,"direction"=>direction,"kind"=>5,
        "offered"=>Dict(1=>2),"processing_inputs"=>Dict{Int,Any}(),
        "created_us"=>6*SVT_FIXTURE_RULES.day_us,"expires_us"=>7*SVT_FIXTURE_RULES.day_us,
        "addressee"=>nothing)
    quantity && (event["row"]=LW.D("kind"=>5,"quantity"=>1,"private_value"=>999))
    event
end
svc_link_state(state,word)=Dict(row.ref=>(row.H,row.score) for row in LW.symbol_distribution(svt_memory(state),word))

@testset "learned request/offer words in ordinary camp packets" begin
    @testset "heard words determine direction without outcome reinforcement" begin
        fixture=svc_fixture(;absent=true);speaker,listener,unknown=fixture.learners
        now=6*SVT_FIXTURE_RULES.day_us
        for (direction,word) in (("buy","ほしい"),("sell","わたせる"))
            event=svc_call(speaker,"camp:$direction";direction)
            @test LW.configured_alphabet_encode_call!(fixture.states[speaker],fixture.maps[speaker],event,now)
            packet=event["alphabet_packet"]
            @test packet["role_word"]==word
            @test all(key->!haskey(packet,key),("role","concept","ref","kind","payload"))
            @test packet["speaker"]==speaker && packet["us"]==now
            @test Set(keys(packet))==Set(("role_word","id","speaker","us","word","offered","processing","quantity"))
            role_before=svc_link_state(fixture.states[listener],word)
            link_before=deepcopy(svt_memory(fixture.states[listener])["words"][word]["links"])
            # Private desired meanings and values are deliberately unreadable.
            for key in ("direction","kind","offered","processing_inputs","row")
                event[key]="private-unreadable"
            end
            event["private_stock"]="not public"
            decoded=LW.configured_alphabet_decode_call(fixture.states[listener],fixture.maps[listener],event,now+1)
            @test decoded!==nothing && decoded["direction"]==direction
            @test decoded["kind"]==5 && decoded["offered"]==Dict(1=>2)
            @test !haskey(decoded,"private_stock")
            @test direction=="sell" ? decoded["row"]==LW.D("kind"=>5,"quantity"=>1) : !haskey(decoded,"row")
            @test svc_link_state(fixture.states[listener],word)==role_before
            for (ref,before) in link_before
                after=svt_memory(fixture.states[listener])["words"][word]["links"][ref]
                @test all(after[key]==before[key] for key in ("support","outcome_sum","outcome_samples"))
                @test after["used_since_sleep"]
            end
            @test svt_memory(fixture.states[listener])["pending"]===nothing
            @test LW.configured_alphabet_decode_call(fixture.states[unknown],fixture.maps[unknown],event,now+1)===nothing
        end
        event=svc_call(unknown,"unknown-speaker")
        @test !LW.configured_alphabet_encode_call!(fixture.states[unknown],fixture.maps[unknown],event,now)
        @test !haskey(event,"alphabet_packet")
    end

    @testset "opposite learned meanings change the interpreted direction" begin
        ordinary=svc_fixture()
        swapped_terms=map(LW.SOCIAL_VOCABULARY_TRAINING_TERMS) do term
            term.concept=="request" ? merge(term,(text="わたせる",)) :
                term.concept=="offer" ? merge(term,(text="ほしい",)) : term
        end
        swapped=svc_fixture(;terms=swapped_terms)
        speaker,listener,_=ordinary.learners;now=6*SVT_FIXTURE_RULES.day_us
        for (direction,interpreted) in (("buy","sell"),("sell","buy"))
            event=svc_call(speaker,"swapped:$direction";direction)
            @test LW.configured_alphabet_encode_call!(ordinary.states[speaker],ordinary.maps[speaker],event,now)
            # Even malicious metadata in a word packet is not an interpretation.
            event["alphabet_packet"]["role"]=direction
            decoded=LW.configured_alphabet_decode_call(swapped.states[listener],swapped.maps[listener],event,now+1)
            @test decoded!==nothing && decoded["direction"]==interpreted
        end
        event=svc_call(speaker,"swapped:missing-quantity";quantity=false)
        @test LW.configured_alphabet_encode_call!(ordinary.states[speaker],ordinary.maps[speaker],event,now)
        @test LW.configured_alphabet_decode_call(swapped.states[listener],swapped.maps[listener],event,now+1)===nothing
        @test last(swapped.states[listener]["alphabet_language"]["records"])["reason"]=="missing_sale_quantity"
    end

    @testset "unknown or absent role words never fall back to metadata" begin
        fixture=svc_fixture();speaker,listener,_=fixture.learners;now=6*SVT_FIXTURE_RULES.day_us
        for missing in (false,true)
            event=svc_call(speaker,"unknown-role:$missing")
            @test LW.configured_alphabet_encode_call!(fixture.states[speaker],fixture.maps[speaker],event,now)
            event["alphabet_packet"]["role"]="buy"
            missing ? delete!(event["alphabet_packet"],"role_word") :
                (event["alphabet_packet"]["role_word"]="みしらぬ")
            @test LW.configured_alphabet_decode_call(fixture.states[listener],fixture.maps[listener],event,now+1)===nothing
        end
    end

    @testset "disabled course preserves the previous packet and interpretation" begin
        fixture=svc_fixture(;enabled=false);speaker,listener,_=fixture.learners;now=6*SVT_FIXTURE_RULES.day_us
        for direction in ("buy","sell")
            event=svc_call(speaker,"legacy:$direction";direction)
            @test LW.configured_alphabet_encode_call!(fixture.states[speaker],fixture.maps[speaker],event,now)
            @test event["alphabet_packet"]==LW.D("role"=>direction,"word"=>"さかな",
                "offered"=>[LW.D("word"=>"かじつ","quantity"=>2)],"processing"=>Any[],"quantity"=>1)
            decoded=LW.configured_alphabet_decode_call(fixture.states[listener],fixture.maps[listener],event,now+1)
            @test decoded["direction"]==direction && decoded["kind"]==5
            @test decoded["offered"]==Dict(1=>2)
        end
        LW.configured_alphabet_setup!(fixture.states[speaker],false)
        event=svc_call(speaker,"alphabet-off")
        @test LW.configured_alphabet_encode_call!(fixture.states[speaker],fixture.maps[speaker],event,now)
        @test !haskey(event,"alphabet_packet")
        @test LW.configured_alphabet_decode_call(fixture.states[speaker],fixture.maps[speaker],event,now)===event
    end

    @testset "restored ownership and following interpretation agree" begin
        fixture=svc_fixture();restored=svt_roundtrip(fixture)
        speaker,listener,_=fixture.learners;now=6*SVT_FIXTURE_RULES.day_us
        original_event=svc_call(speaker,"restored-call");restored_event=deepcopy(original_event)
        @test LW.configured_alphabet_encode_call!(fixture.states[speaker],fixture.maps[speaker],original_event,now)
        @test LW.configured_alphabet_encode_call!(restored.states[speaker],restored.maps[speaker],restored_event,now)
        @test original_event==restored_event
        original=LW.configured_alphabet_decode_call(fixture.states[listener],fixture.maps[listener],original_event,now+1)
        resumed=LW.configured_alphabet_decode_call(restored.states[listener],restored.maps[listener],restored_event,now+1)
        @test original==resumed
        @test LW.symbol_snapshot(svt_memory(fixture.states[listener]))==LW.symbol_snapshot(svt_memory(restored.states[listener]))
        @test rand(deepcopy(svt_memory(fixture.states[listener])["rng"]),UInt64)==rand(deepcopy(svt_memory(restored.states[listener])["rng"]),UInt64)
        @test LW.configured_alphabet_decode_call(fixture.states[listener],fixture.maps[listener],original_event,now+2)===nothing
    end
end
