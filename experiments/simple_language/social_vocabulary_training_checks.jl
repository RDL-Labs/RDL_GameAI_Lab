using Test, Serialization, Random
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_social_training_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/social_vocabulary_training.jl"))
include("social_vocabulary_training_fixture.jl")

function svt_probe(fixture,speaker,listener,concept,id;now=6*SVT_FIXTURE_RULES.day_us)
    packet=LW.configured_social_training_emit!(fixture.states[speaker],concept,id,now)
    packet===nothing && return (packet=nothing,interpretation=nothing)
    interpretation=LW.configured_social_training_hear!(fixture.states[listener],fixture.world,packet)
    (;packet,interpretation)
end
function svt_observe_frame(fixture,actor,frame;attending=true,demo=frame.demo,refresh=true,illumination=1.)
    refresh && frame.concept=="camp" && social_training_refresh!(fixture,actor,frame.now)
    LW.configured_social_training_observe!(fixture.states[actor],fixture.maps[actor],fixture.world,
        fixture.yaw[actor],frame.event,demo;attending,illumination,peer_ids=fixture.ids)
end

@testset "five-day local social vocabulary course" begin
    @testset "empty names, actual remembered place, and extended opportunities" begin
        short=social_training_fixture(;days=3)
        full=social_training_fixture(;days=5)
        @test all(isempty(svt_memory(state)["words"]) for state in values(full.states))
        @test all(!isempty(map["place_mb"]["members"]) && !map["place_mb"]["complete"] for map in values(full.maps))
        @test length(full.schedule)>length(short.schedule)
        short_concepts=Set(svt_field(row,"concept") for row in short.schedule)
        full_concepts=Set(svt_field(row,"concept") for row in full.schedule)
        @test issubset(short_concepts,full_concepts) && short_concepts!=full_concepts
        social_training_run!(short);social_training_run!(full)
        @test length(full.daily)==5 && length(short.daily)==3
        @test sum(row.frames for row in full.daily)>sum(row.frames for row in short.daily)
        first_learner=first(full.learners)
        @test length(svt_memory(full.states[first_learner])["words"])>
            length(svt_memory(short.states[first_learner])["words"])
        @test LW.configured_social_training_emit!(short.states[first_learner],"wait","not-taught",0)===nothing
        @test LW.configured_social_training_emit!(short.states[first_learner],"decline","not-taught-either",0)===nothing
        @test all(!map["place_mb"]["complete"] for map in values(full.maps))
        @test all(!isempty(row.words[first_learner]) for row in full.daily)
        # Duration creates teaching opportunities, not direct knowledge grants.
        untouched=social_training_fixture(;days=5)
        @test all(isempty(svt_memory(state)["words"]) for state in values(untouched.states))
    end
    @testset "learners speak their acquired words; listeners use only own MBs" begin
        fixture=social_training_fixture();a,b,c=fixture.learners
        social_training_run!(fixture;attending=(actor,day)->actor!=c)
        @test isempty(svt_memory(fixture.states[c])["words"])
        concepts=sort!(unique(String(svt_field(row,"concept")) for row in fixture.schedule))
        for concept in concepts
            probe=svt_probe(fixture,a,b,concept,"probe:$concept")
            @test probe.packet!==nothing
            @test Set(keys(probe.packet))==Set((:id,:speaker,:text,:us))
            @test probe.interpretation.status=="interpreted" && probe.interpretation.concept==concept
            @test probe.interpretation.ref==LW.configured_social_training_ref(fixture.states[b],concept)
            @test probe.interpretation.ref!=LW.configured_social_training_ref(fixture.states[a],concept)
            unknown=LW.configured_social_training_hear!(fixture.states[c],fixture.world,probe.packet)
            @test unknown.status=="unknown" && unknown.concept===nothing
            @test isempty(svt_memory(fixture.states[c])["words"])
        end
        @test !haskey(fixture.states,fixture.teacher) # public performer, no teacher-private MB is given to learners
    end
    @testset "unseen, unheard, absent and mismatched demonstration never teaches" begin
        for condition in ("absent","back","ear_off","far","dark","wrong_speaker","wrong_time")
            fixture=social_training_fixture();actor=first(fixture.learners)
            row=first(fixture.schedule);frame=social_training_frame(fixture,row,1)
            condition=="back" && (fixture.yaw[actor]=180.)
            condition=="ear_off" && (fixture.world.hearing[actor]=false)
            condition=="far" && (fixture.world.positions[actor]=(100.,100.))
            demo=condition=="wrong_speaker" ? merge(frame.demo,(speaker="unseen-other",)) :
                condition=="wrong_time" ? merge(frame.demo,(us=frame.now+1,)) : frame.demo
            result=svt_observe_frame(fixture,actor,frame;attending=condition!="absent",demo,
                illumination=condition=="dark" ? 0. : 1.)
            @test !result.learned
            @test isempty(svt_memory(fixture.states[actor])["words"])
            @test LW.configured_social_training_emit!(fixture.states[actor],"camp","no-name",frame.now)===nothing
        end
        fixture=social_training_fixture(;no_camp=[LW.IDS[1]])
        actor=first(fixture.learners);frame=social_training_frame(fixture,first(fixture.schedule),1)
        result=svt_observe_frame(fixture,actor,frame)
        @test result.status=="no_evidence" && !result.learned
        @test isempty(svt_memory(fixture.states[actor])["words"])
        @test isempty(fixture.maps[actor]["place_mb"]["members"])
        @test !fixture.maps[actor]["place_mb"]["complete"]
        fixture=social_training_fixture();actor=first(fixture.learners)
        frame=social_training_frame(fixture,fixture.schedule[2],2)
        result=svt_observe_frame(fixture,actor,frame;refresh=false)
        @test result.status=="no_evidence" && !result.learned # old scene cannot ground a new place gesture
    end
    @testset "duplicate evidence, finite course window and OFF" begin
        fixture=social_training_fixture();actor=first(fixture.learners)
        frame=social_training_frame(fixture,first(fixture.schedule),1)
        @test svt_observe_frame(fixture,actor,frame).learned
        memory=svt_memory(fixture.states[actor]);before=svt_bytes(memory)
        @test !svt_observe_frame(fixture,actor,frame;refresh=false).learned
        @test svt_bytes(memory)==before
        edge_event=merge(frame.event,(id="after-course",us=5*SVT_FIXTURE_RULES.day_us))
        edge_demo=merge(frame.demo,(us=edge_event.us,))
        social_training_refresh!(fixture,actor,edge_event.us)
        before=svt_bytes(memory) # the owned place MB was refreshed, before attempting the lesson
        result=LW.configured_social_training_observe!(fixture.states[actor],fixture.maps[actor],
            fixture.world,fixture.yaw[actor],edge_event,edge_demo;peer_ids=fixture.ids)
        @test result.status=="outside_training" && !result.learned
        @test svt_bytes(memory)==before
        before=svt_bytes(memory)
        LW.configured_social_training_setup!(fixture.states[actor],true;days=5)
        @test svt_bytes(memory)==before
        off=social_training_fixture(;enabled=false);actor=first(off.learners)
        frame=social_training_frame(off,first(off.schedule),1)
        @test svt_observe_frame(off,actor,frame).status=="disabled"
        @test LW.configured_social_training_emit!(off.states[actor],"camp","disabled",0)===nothing
        @test isempty(svt_memory(off.states[actor])["words"])
    end
    @testset "a learned alternate name has no globally fixed meaning" begin
        fixture=social_training_fixture(;camp_name="もり")
        social_training_run!(fixture)
        speaker,listener,_=fixture.learners
        probe=svt_probe(fixture,speaker,listener,"camp","alias-camp")
        @test probe.packet.text=="もり"
        @test probe.interpretation.concept=="camp"
        ordinary=(id="untaught-name",speaker=speaker,text=SVT_FIXTURE_RULES.camp_name,us=probe.packet.us+1)
        unknown=LW.configured_social_training_hear!(fixture.states[listener],fixture.world,ordinary)
        @test unknown.status=="unknown" && unknown.concept===nothing
    end
    @testset "swapped role words follow experience rather than Japanese labels" begin
        terms=map(LW.SOCIAL_VOCABULARY_TRAINING_TERMS) do term
            term.concept=="request" ? merge(term,(text="いや",)) :
                term.concept=="decline" ? merge(term,(text="ほしい",)) : term
        end
        fixture=social_training_fixture(;terms);social_training_run!(fixture)
        speaker,listener,_=fixture.learners
        request=svt_probe(fixture,speaker,listener,"request","swapped-request")
        decline=svt_probe(fixture,speaker,listener,"decline","swapped-decline")
        @test request.packet.text=="いや" && request.interpretation.concept=="request"
        @test decline.packet.text=="ほしい" && decline.interpretation.concept=="decline"
        @test request.interpretation.ref==LW.configured_social_training_ref(fixture.states[listener],"request")
        @test decline.interpretation.ref==LW.configured_social_training_ref(fixture.states[listener],"decline")
    end
    @testset "save and resume preserve learned relations and following choices" begin
        fixture=social_training_fixture();social_training_run!(fixture;last_day=2)
        restored=svt_roundtrip(fixture)
        social_training_run!(fixture;first_day=3)
        social_training_run!(restored;first_day=3)
        for actor in fixture.learners
            @test LW.symbol_snapshot(svt_memory(fixture.states[actor]))==
                LW.symbol_snapshot(svt_memory(restored.states[actor]))
            @test fixture.maps[actor]["place_mb"]==restored.maps[actor]["place_mb"]
        end
        speaker,listener,_=fixture.learners
        original=svt_probe(fixture,speaker,listener,"exchange","after-restore")
        resumed=svt_probe(restored,speaker,listener,"exchange","after-restore")
        @test original==resumed
        @test rand(deepcopy(svt_memory(fixture.states[listener])["rng"]),UInt64)==
            rand(deepcopy(svt_memory(restored.states[listener])["rng"]),UInt64)
    end
end
