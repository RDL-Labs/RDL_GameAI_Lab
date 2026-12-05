using Test, Serialization, JSON3, Random

# Authored initial classroom, not a normal LW life run. The course supplies the
# occasion and role order; heard words and visible demonstrations still create
# each learner's own memory. Physical time, body consumption and trade assets
# are not advanced. Scan plans are applied to actual headings before the next
# communication frame. No API or direct learner vocabulary injection is used.
module TeachingCourseChecks
using Test, Serialization, JSON3, Random
baremodule LW
using Base
include(path::AbstractString)=Base.include(@__MODULE__,path)
include(joinpath(@__DIR__,"../../src/lw/simulation/integrated.jl"))
include(joinpath(@__DIR__,"../../src/lw/world/generation.jl"))
include(joinpath(@__DIR__,"../../src/lw/simulation/policies.jl"))
end
include("social_vocabulary_training_fixture.jl")

const TC_CHECK_RULES=(seed=73,step_us=1_000_000,start_us=2_000_000,
    finish_us=120_000_000,steps=36,actors=("npc_c","npc_a","npc_b"))
const TC_EVIDENCE=Dict{String,Any}()
tc_memory(state)=state["symbol_mb_language"]["memory"]
tc_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end
tc_roundtrip(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
tc_known(state,concept="accept")=begin
    ref=LW.configured_social_training_ref(state,concept)
    ref===nothing ? nothing : LW.configured_symbol_mb_known_expression(state,ref)
end
tc_words(f)=Dict(actor=>tc_known(f.states[actor],f.concept) for actor in TC_CHECK_RULES.actors)
tc_assets(f)=(positions=deepcopy(f.w.positions),bodies=deepcopy(f.w.bodies),
    inventory=deepcopy(f.w.inventory),seconds=f.w.seconds)
tc_world_readout(f)=Dict("seconds"=>f.w.seconds,
    "actors"=>Dict(actor=>Dict("position"=>f.w.positions[actor],
        "inventory"=>get(f.w.inventory,actor,0),
        "body"=>Dict(String(field)=>getfield(f.w.bodies[actor],field)
            for field in fieldnames(typeof(f.w.bodies[actor])))) for actor in TC_CHECK_RULES.actors))

function tc_fixture(;seed=TC_CHECK_RULES.seed,enabled=true,concept="accept",word="よい",
        grounded=true,ranked=false,source="initial-teaching-contract")
    classroom=social_training_fixture(;seed)
    states=classroom.states;maps=classroom.maps;w=classroom.world;yaw=classroom.yaw
    for actor in keys(states)
        w.bodies[actor]=LW.RDLBody.Body(10.,0.,100.,0.)
        w.hearing[actor]=true
        LW.configured_negotiation_observation_setup!(states[actor],true)
    end
    # Only C observes a public initial lesson. A/B are not offered an observation
    # of this source. Its word is deliberately different from the built-in term.
    if grounded
        term=only(row for row in LW.SOCIAL_VOCABULARY_TRAINING_TERMS if row.concept==concept)
        event=(id=source*":teacher-initial-lesson",speaker=classroom.teacher,
            text=word,us=TC_CHECK_RULES.step_us)
        demo=(speaker=event.speaker,us=event.us,motion=term.motion)
        observed=LW.configured_social_training_observe!(states["npc_c"],maps["npc_c"],w,
            yaw["npc_c"],event,demo;illumination=1.,peer_ids=classroom.ids)
        observed.learned || error("public instructor preparation failed")
    end
    w.positions["npc_c"]=(0.,.75);w.positions["npc_a"]=(0.,0.)
    w.positions["npc_b"]=(.75,0.)
    yaw["npc_c"]=180.;yaw["npc_a"]=0.;yaw["npc_b"]=-90.
    course=LW.configured_teaching_course_setup!(states,enabled;
        actors=TC_CHECK_RULES.actors,concept,source,start_us=TC_CHECK_RULES.start_us,
        finish_us=TC_CHECK_RULES.finish_us)
    if ranked
        for state in values(states)
            haskey(state,"negotiation_repair") &&
                (state["negotiation_repair"]["loop"].probabilistic=false)
        end
    end
    (;states,maps,w,yaw,course,concept,word,source)
end

function tc_step!(f,now;attending=actor->true,illumination=1.,visual_obstacles=f.w.obstacles)
    response=LW.configured_teaching_course_step!(f.course,f.states,f.maps,f.w,f.yaw,now;
        attending,illumination,visual_obstacles)
    if response.plan!==nothing
        plan=response.plan
        @test plan["action"]=="scan"
        @test plan["actor"] in TC_CHECK_RULES.actors
        f.yaw[plan["actor"]]=plan["yaw"]
    end
    (;now,status=response.status,learned=response.learned,plan=deepcopy(response.plan),words=tc_words(f))
end

function tc_run!(f;start=TC_CHECK_RULES.start_us,limit=TC_CHECK_RULES.steps,kwargs...)
    trace=Any[]
    for offset in 0:limit-1
        row=tc_step!(f,start+offset*TC_CHECK_RULES.step_us;kwargs...)
        push!(trace,row)
        row.status in ("completed","deferred","disabled","outside_training","needs_grounding") && break
    end
    trace
end

function tc_choice_records(f)
    Dict(actor=>[deepcopy(row) for row in get(get(f.states[actor],"negotiation_repair",LW.D()),"records",Any[])
        if row["event"]=="choice"] for actor in TC_CHECK_RULES.actors)
end

const TC_TEST_RESULT=@testset "initial teaching course and learner role swap" begin
    @testset "public demonstration, fresh use, then learner becomes teacher" begin
        f=tc_fixture(;ranked=true)
        @test tc_known(f.states["npc_c"])=="よい"
        @test isempty(tc_memory(f.states["npc_a"])["words"])
        @test isempty(tc_memory(f.states["npc_b"])["words"])
        before=tc_bytes(tc_assets(f))
        first_step=tc_step!(f,TC_CHECK_RULES.start_us)
        @test !first_step.learned
        @test tc_known(f.states["npc_a"])===nothing
        @test tc_known(f.states["npc_b"])===nothing
        teacher_channel=f.states["npc_c"]["negotiation_language"]
        original=only(row for row in teacher_channel["records"] if row["event"]=="spoken")
        @test original["status"]=="unknown"
        question=f.states["npc_a"]["negotiation_repair"]["pending"]["reaction"]
        @test question.form=="meaning_question"
        @test !any(name->name in keys(question),(:intent,:concept,:ref))
        trace=vcat([first_step],tc_run!(f;start=TC_CHECK_RULES.start_us+TC_CHECK_RULES.step_us))
        @test last(trace).status=="completed"
        @test count(row->row.learned,trace)>=2
        @test any(row->row.status=="role_swapped",trace)
        @test all(row->row.words["npc_b"]===nothing,
            trace[1:findfirst(row->row.status=="role_swapped",trace)])
        @test all(actor->tc_known(f.states[actor])=="よい",TC_CHECK_RULES.actors)
        @test tc_bytes(tc_assets(f))==before
        refs=[LW.configured_social_training_ref(f.states[actor],"accept") for actor in TC_CHECK_RULES.actors]
        @test length(unique(refs))==3
        for (index,actor) in enumerate(TC_CHECK_RULES.actors)
            payload=tc_memory(f.states[actor])["targets"][refs[index]]
            @test payload["owner"]==actor
            @test payload["concept"]=="accept"
            for other in setdiff(collect(TC_CHECK_RULES.actors),[actor])
                @test !haskey(tc_memory(f.states[other])["targets"],refs[index])
            end
        end
        a_ref=LW.configured_social_training_ref(f.states["npc_a"],"accept")
        b_ref=LW.configured_social_training_ref(f.states["npc_b"],"accept")
        a_payload=tc_memory(f.states["npc_a"])["targets"][a_ref]
        b_payload=tc_memory(f.states["npc_b"])["targets"][b_ref]
        @test a_payload !== b_payload && a_payload["evidence"] !== b_payload["evidence"]
        @test all(row->row["peer"]=="npc_a",b_payload["evidence"])
        @test !any(row->row["peer"]=="npc_c",b_payload["evidence"])
        snapshot=tc_bytes((f.states,f.maps))
        cached=LW.configured_negotiation_message!(f.states["npc_c"],f.states["npc_a"],f.w,
            "accept",original["source"],original["us"])
        @test cached.status=="unknown" && !cached.understood
        @test tc_bytes((f.states,f.maps))==snapshot
        use=LW.configured_negotiation_message!(f.states["npc_b"],f.states["npc_a"],f.w,
            "accept",f.source*":independent-use",last(trace).now+TC_CHECK_RULES.step_us)
        @test use.understood && use.concept=="accept" && use.packet.text=="よい"
        @test tc_bytes(tc_assets(f))==before
        TC_EVIDENCE["ranked_contract"]=Dict("selection"=>"best score for contract isolation only",
            "trace"=>trace,"course"=>f.course,"choices"=>tc_choice_records(f),
            "original_message_still_unknown"=>cached,"fresh_use"=>use,"world_unchanged"=>true)
    end

    @testset "refusal meaning is preserved after teaching and role swap" begin
        f=tc_fixture(;ranked=true,concept="decline",word="ちがう",source="course-decline")
        before=tc_bytes(tc_assets(f));trace=tc_run!(f)
        @test last(trace).status=="completed"
        message=LW.configured_negotiation_message!(f.states["npc_b"],f.states["npc_a"],f.w,
            "decline","course-decline:use",last(trace).now+TC_CHECK_RULES.step_us)
        @test message.understood && message.concept=="decline"
        @test message.packet.text=="ちがう"
        @test tc_known(f.states["npc_b"],"accept")===nothing
        @test tc_bytes(tc_assets(f))==before
        TC_EVIDENCE["decline"]=Dict("trace"=>trace,"use"=>message)
    end

    @testset "instructor can defer; no mandatory vocabulary grant" begin
        f=tc_fixture(;ranked=true,source="course-hold")
        teacher_loop=f.states["npc_c"]["negotiation_repair"]["loop"]
        teacher_loop.methods["teach"]=LW.MethodNode(32.,teacher_loop.threshold,0)
        before=tc_bytes(tc_assets(f));trace=tc_run!(f)
        @test last(trace).status=="deferred"
        @test tc_known(f.states["npc_a"])===nothing && tc_known(f.states["npc_b"])===nothing
        @test teacher_loop.methods["teach"].H==32.
        @test tc_bytes(tc_assets(f))==before
        frozen=tc_bytes((f.states,f.maps))
        later=tc_step!(f,last(trace).now+TC_CHECK_RULES.step_us)
        @test later.status=="deferred"
        @test tc_bytes((f.states,f.maps))==frozen
        TC_EVIDENCE["deferred"]=Dict("trace"=>trace,"choices"=>tc_choice_records(f))
    end

    @testset "no teacher knowledge or sensory opportunity means no knowledge" begin
        f=tc_fixture(;ranked=true,grounded=false,source="course-ignorant")
        trace=tc_run!(f)
        @test last(trace).status=="needs_grounding"
        @test all(actor->isempty(tc_memory(f.states[actor])["words"]),TC_CHECK_RULES.actors)
        for barrier in ("inattentive","deaf","far")
            fixture=tc_fixture(;ranked=true,source="course-barrier:"*barrier)
            barrier=="deaf" && (fixture.w.hearing["npc_a"]=false)
            barrier=="far" && (fixture.w.positions["npc_a"]=(100.,100.))
            tc_run!(fixture;limit=8,attending=actor->barrier!="inattentive" || actor!="npc_a")
            @test tc_known(fixture.states["npc_a"])===nothing
            @test tc_known(fixture.states["npc_b"])===nothing
        end
    end

    @testset "OFF and outside-course frames do not change learner state" begin
        base=social_training_fixture();before=tc_bytes((base.states,base.maps))
        course=LW.configured_teaching_course_setup!(base.states,false;actors=TC_CHECK_RULES.actors)
        @test tc_bytes((base.states,base.maps))==before
        disabled=LW.configured_teaching_course_step!(course,base.states,base.maps,base.world,base.yaw,0;
            illumination=1.)
        @test disabled.status=="disabled"
        @test tc_bytes((base.states,base.maps))==before
        f=tc_fixture(;ranked=true,source="course-boundary")
        before=tc_bytes((f.states,f.maps))
        @test tc_step!(f,TC_CHECK_RULES.start_us-TC_CHECK_RULES.step_us).status=="outside_training"
        @test tc_step!(f,TC_CHECK_RULES.finish_us).status=="outside_training"
        @test tc_bytes((f.states,f.maps))==before
    end

    @testset "saved course resumes both roles with the same vocabulary and RNG" begin
        original=tc_fixture(;ranked=true,source="course-resume")
        prefix=tc_run!(original;limit=3)
        resumed=tc_roundtrip(original)
        start=last(prefix).now+TC_CHECK_RULES.step_us
        first_trace=tc_run!(original;start);resumed_trace=tc_run!(resumed;start)
        @test last(first_trace).status=="completed"
        @test first_trace==resumed_trace
        @test original.course==resumed.course
        @test original.yaw==resumed.yaw
        @test tc_bytes(tc_assets(original))==tc_bytes(tc_assets(resumed))
        for actor in TC_CHECK_RULES.actors
            @test LW.symbol_snapshot(tc_memory(original.states[actor]))==LW.symbol_snapshot(tc_memory(resumed.states[actor]))
            @test rand(deepcopy(tc_memory(original.states[actor])["rng"]),UInt64)==rand(deepcopy(tc_memory(resumed.states[actor])["rng"]),UInt64)
            @test rand(deepcopy(original.states[actor]["negotiation_repair"]["loop"].rng),UInt64)==
                rand(deepcopy(resumed.states[actor]["negotiation_repair"]["loop"].rng),UInt64)
        end
        before=tc_bytes((original.course,original.states,original.maps))
        cached=tc_step!(original,last(first_trace).now)
        @test cached==last(first_trace)
        @test tc_bytes((original.course,original.states,original.maps))==before
        TC_EVIDENCE["save_restore"]=Dict("prefix"=>prefix,"continuation"=>first_trace,
            "same_course_vocabulary_headings_and_next_rng"=>true)
    end

    @testset "course episode identity cannot replay completed messages as new lessons" begin
        f=tc_fixture(;ranked=true,source="course-identity")
        frozen=tc_bytes((f.states,f.maps))
        @test_throws ErrorException LW.configured_teaching_course_setup!(f.states,true;
            actors=TC_CHECK_RULES.actors,concept=f.concept,source=f.source,
            start_us=TC_CHECK_RULES.start_us,finish_us=TC_CHECK_RULES.finish_us)
        @test tc_bytes((f.states,f.maps))==frozen
        new_course=LW.configured_teaching_course_setup!(f.states,true;
            actors=TC_CHECK_RULES.actors,concept=f.concept,source=f.source*":new",
            start_us=TC_CHECK_RULES.start_us,finish_us=TC_CHECK_RULES.finish_us)
        @test new_course["source"]!=f.course["source"]
        @test new_course["stage"]=="announce" && new_course["pair_index"]==1
        @test tc_known(f.states["npc_a"])===nothing && tc_known(f.states["npc_b"])===nothing
        # Restore uses the persisted course, not setup! with a reused identity.
        restored=tc_roundtrip(f)
        @test last(tc_run!(restored)).status=="completed"
    end
end

# Retain normal stochastic teacher selection in a separate evidence run. Holding
# is a valid result; this run does not search for a seed which guarantees success.
probabilistic=tc_fixture(;seed=TC_CHECK_RULES.seed,source="course-probabilistic")
probabilistic_before=tc_bytes(tc_assets(probabilistic))
probabilistic_world_before=tc_world_readout(probabilistic)
probabilistic_trace=tc_run!(probabilistic)
TC_EVIDENCE["probabilistic_run"]=Dict("seed"=>TC_CHECK_RULES.seed,
    "selection"=>"unchanged probabilistic teacher choice","trace"=>probabilistic_trace,
    "course"=>probabilistic.course,"choices"=>tc_choice_records(probabilistic),
    "known_words"=>tc_words(probabilistic),"outcome"=>last(probabilistic_trace).status,
    "world_before"=>probabilistic_world_before,"world_after"=>tc_world_readout(probabilistic),
    "world_unchanged"=>tc_bytes(tc_assets(probabilistic))==probabilistic_before)

if !isempty(ARGS)
    evidence_path=abspath(first(ARGS));mkpath(dirname(evidence_path))
    totals=Test.get_test_counts(TC_TEST_RESULT)
    TC_EVIDENCE["tests"]=Dict("passed"=>totals.passes+totals.cumulative_passes,
        "failed"=>totals.fails+totals.cumulative_fails,"errors"=>totals.errors+totals.cumulative_errors)
    TC_EVIDENCE["scope"]="local authored initial course; public instructor seed, learners start empty, real headings; no normal LW/API/physical-time or body-cost run"
    TC_EVIDENCE["completed"]=true
    write(evidence_path,JSON3.write(TC_EVIDENCE))
end
end # module TeachingCourseChecks
