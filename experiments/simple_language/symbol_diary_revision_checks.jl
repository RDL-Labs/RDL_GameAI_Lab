using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_symbol_diary_revise!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_diary_revision.jl"))
isdefined(LW,:configured_symbol_diary_meeting_finish!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/symbol_diary_meeting.jl"))

sdrev_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
sdrev_restore(value)=begin io=IOBuffer();serialize(io,value);seekstart(io);deserialize(io) end
sdrev_memory(state)=state["symbol_mb_language"]["memory"]
function sdrev_owner(actor;seed=193)
    state=LW.incidental_item_state(actor,seed)
    LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed)
    state
end
function sdrev_target!(state,key;word="X")
    payload=LW.D("owner"=>state["actor"],"observed_feature"=>key,"H"=>2.75,
        "reward"=>-.5,"unknown_reason"=>nothing)
    ref=LW.configured_symbol_mb_bind!(state,"object",key,payload)
    LW.symbol_observe!(sdrev_memory(state),"own-prior:"*key,word,Dict(ref=>1.))
    ref
end
function sdrev_diary(state,refs)
    diary=LW.SymbolDiary.diary_readout(state,
        [(owner=state["actor"],source="owner-recall",us=30,refs=collect(refs))];start_us=0,end_us=100)
    row=LW.configured_symbol_diary_json(diary)
    row["status"]="written";row["day"]=1
    row
end
function sdrev_agree!(states,refs,word,proposal;unhearing=Set{String}(),now=150)
    members=sort!(collect(keys(states)));confirmations=Dict{String,String}()
    for actor in members
        state=states[actor];memory=sdrev_memory(state);ref=refs[actor]
        LW.configured_symbol_agreement_setup!(state,true;group="home",members)
        LW.symbol_observe_expression!(memory,"$proposal:teaching:$actor",word,Dict(ref=>1.))
        decision=LW.symbol_begin!(memory,word,"$proposal:comparison:$actor")
        @test decision!==nothing && decision.ref==ref
        @test LW.symbol_feedback!(memory,decision.source,Dict(ref=>1.))
        receipt=(id="$proposal:point:$actor",actor=actor,text=word,gesture="point",
            display="public-demo",status="performed",us=now)
        @test LW.configured_symbol_agreement_confirm!(state,"home",proposal,decision;now,receipt)
        confirmations[actor]=receipt.id
    end
    for actor in members
        source="$proposal:announcement"
        adopted=LW.configured_symbol_agreement_announce!(states[actor],"home",proposal,word,confirmations;
            source,now=now+1,receipt=(id=source,observer=actor,display="public-demo",heard=!(actor in unhearing),us=now+1))
        @test adopted==!(actor in unhearing)
    end
    nothing
end

sdrev_report=Dict{String,Any}()
@testset "diary revisions preserve originals and owner-local meaning" begin
    states=LW.D(actor=>sdrev_owner(actor) for actor in ("rev-a","rev-b","rev-c"))
    refs=Dict(actor=>sdrev_target!(states[actor],"walk-example") for actor in keys(states))
    other_ref=sdrev_target!(states["rev-a"],"different-meaning-same-spelling")
    rows=LW.D(actor=>sdrev_diary(states[actor],actor=="rev-a" ? [refs[actor],other_ref] : [refs[actor]]) for actor in keys(states))
    daily=Any[LW.D("symbol_diary"=>rows)]
    originals=Dict(actor=>(text=row["text"],entries=deepcopy(row["entries"])) for (actor,row) in rows)
    @test rows["rev-a"]["text"]=="X X"
    pre_agreement=sdrev_bytes(states)
    initial=LW.configured_symbol_diary_revise!(daily,states,1)
    @test initial["revised_rows"]==0
    @test all(row["revised_text"]==row["text"] && isempty(row["revision_history"]) for row in values(rows))
    @test sdrev_bytes(states)==pre_agreement
    sdrev_agree!(states,refs,"あるく","rev-first";unhearing=Set(["rev-c"]))
    before=sdrev_bytes(states)
    result=LW.configured_symbol_diary_revise!(daily,states,2)
    @test result["revised_rows"]==2
    @test rows["rev-a"]["revised_text"]=="あるく（X） X"
    @test rows["rev-b"]["revised_text"]=="あるく（X）"
    @test rows["rev-c"]["revised_text"]=="X"
    @test only(rows["rev-a"]["revision_changes"])["ref"]==refs["rev-a"]
    @test only(rows["rev-a"]["revision_changes"])["proposal_id"]=="rev-first"
    @test sdrev_bytes(states)==before
    for (actor,row) in rows
        @test row["text"]==originals[actor].text
        @test row["entries"]==originals[actor].entries
    end
    before_repeat=sdrev_bytes((daily,states))
    @test LW.configured_symbol_diary_revise!(daily,states,2)["revised_rows"]==0
    @test sdrev_bytes((daily,states))==before_repeat
    restored_daily,restored_states=sdrev_restore((daily,states))
    before_restore=sdrev_bytes((restored_daily,restored_states))
    @test LW.configured_symbol_diary_revise!(restored_daily,restored_states,2)["revised_rows"]==0
    @test sdrev_bytes((restored_daily,restored_states))==before_restore
    sdrev_agree!(states,refs,"すすむ","rev-second";unhearing=Set(["rev-c"]),now=250)
    before=sdrev_bytes(states)
    @test LW.configured_symbol_diary_revise!(daily,states,3)["revised_rows"]==2
    @test rows["rev-a"]["revised_text"]=="すすむ（X） X"
    @test !occursin("あるく（",rows["rev-a"]["revised_text"])
    @test length(rows["rev-a"]["revision_history"])==2
    @test first(rows["rev-a"]["revision_history"])["text"]=="あるく（X） X"
    @test sdrev_bytes(states)==before
    future=sdrev_diary(states["rev-a"],[refs["rev-a"]])
    @test future["text"]=="すすむ"
    @test only(only(future["entries"])["annotations"])["scope"]=="camp_shared"
    @test LW.configured_symbol_agreement_withdraw!(states["rev-a"],refs["rev-a"];
        source="new-contradiction",now=350,reason="owner_reconsiders")
    before=sdrev_bytes(states)
    @test LW.configured_symbol_diary_revise!(daily,states,4)["revised_rows"]==1
    @test rows["rev-a"]["revised_text"]=="X X"
    @test isempty(rows["rev-a"]["revision_changes"])
    @test length(rows["rev-a"]["revision_history"])==3
    @test rows["rev-b"]["revised_text"]=="すすむ（X）"
    @test sdrev_bytes(states)==before
    before_skipped=sdrev_bytes(rows["rev-b"])
    LW.configured_symbol_diary_revise!(daily,states,5;eligible=actor->actor!="rev-b")
    @test sdrev_bytes(rows["rev-b"])==before_skipped
    @test_throws ErrorException LW.configured_symbol_diary_revise!(daily,states,0)
    altered=deepcopy(daily);altered[1]["symbol_diary"]["rev-a"]["owner"]="rev-b"
    @test_throws ErrorException LW.configured_symbol_diary_revise!(altered,states,5)
    sdrev_report["original_and_revisions"]=deepcopy(rows["rev-a"])
    sdrev_report["unhearing_original"]=deepcopy(rows["rev-c"])
end

@testset "agreed diary topic reads future own episodes without merging history" begin
    states=LW.D(actor=>sdrev_owner(actor) for actor in LW.IDS);teacher=LW.D()
    LW.configured_symbol_diary_meeting_setup!(teacher,states,true)
    daily=Any[];episode_refs=Dict(actor=>String[] for actor in LW.IDS)
    for day in 1:3
        rows=LW.D()
        for actor in LW.IDS
            state=states[actor]
            payload=LW.D("actor"=>actor,"id"=>"episode:$actor:$day","action"=>"walk",
                "outcome"=>"performed","H"=>3.5,"unknown_reason"=>nothing)
            ref=LW.configured_symbol_mb_bind!(state,"episode","episode:$day",payload)
            push!(episode_refs[actor],ref)
            LW.symbol_observe!(sdrev_memory(state),"old-spelling:$day","X",Dict(ref=>1.))
            rows[actor]=sdrev_diary(state,[ref]);rows[actor]["day"]=day
        end
        push!(daily,LW.D("symbol_diary"=>rows))
    end
    original_payloads=Dict(actor=>[deepcopy(sdrev_memory(states[actor])["targets"][ref]) for ref in episode_refs[actor]] for actor in LW.IDS)
    response=(presentations,names;profile)->LW.D("status"=>"validated",
        "proposals"=>[LW.D("topic_id"=>entry["topic_id"],"word"=>"あるく") for entry in presentations])
    meeting=LW.configured_symbol_diary_meeting_finish!(teacher,states,daily,3,100;propose=response)
    @test only(meeting["topics"])["status"]=="agreed"
    @test Set(only(meeting["topics"])["adopted_by"])==Set(LW.IDS)
    before=sdrev_bytes(states)
    @test LW.configured_symbol_diary_revise!(daily,states,3)["revised_rows"]==3*length(LW.IDS)
    @test sdrev_bytes(states)==before
    for actor in LW.IDS
        state=states[actor];memory=sdrev_memory(state)
        for (index,ref) in enumerate(episode_refs[actor])
            @test memory["targets"][ref]==original_payloads[actor][index]
            row=daily[index]["symbol_diary"][actor]
            @test row["text"]=="X" && row["revised_text"]=="あるく（X）"
            @test only(row["revision_changes"])["ref"]==ref
            @test only(row["revision_changes"])["meaning_ref"]!=ref
        end
        payload=LW.D("actor"=>actor,"id"=>"episode:$actor:future","action"=>"walk",
            "outcome"=>"performed","H"=>6.25,"unknown_reason"=>nothing)
        future_ref=LW.configured_symbol_mb_bind!(state,"episode","future",payload)
        experience=(owner=actor,source="future-own-memory",us=350,refs=[future_ref])
        state_before=sdrev_bytes(state)
        future=LW.SymbolDiary.diary_compose!(state,[experience];start_us=300,end_us=400,name_missing=true)
        @test future.text=="あるく" && isempty(future.created_names)
        @test only(only(future.entries).annotations).ref==future_ref
        @test only(only(future.entries).annotations).meaning_ref!=future_ref
        @test only(only(future.entries).annotations).scope=="camp_shared"
        @test sdrev_bytes(state)==state_before
        @test LW.SymbolDiary.diary_known_expression(state,future_ref;group="away")===nothing
        topic_ref=LW.configured_symbol_diary_topic_ref(state,future_ref)
        @test LW.configured_symbol_agreement_withdraw!(state,topic_ref;
            source="reconsider-projection",now=400,reason="new_conflict")
        @test LW.SymbolDiary.diary_known_expression(state,future_ref)===nothing
    end
    sdrev_report["projected_old_diary"]=deepcopy(daily[1]["symbol_diary"][first(LW.IDS)])
end

output=isempty(ARGS) ? mktempdir() : abspath(first(ARGS));mkpath(output)
write(joinpath(output,"revision_checks.json"),JSON3.write(sdrev_report))
println("Diary revision evidence: ",output)
