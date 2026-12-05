using Test, Serialization, JSON3

# A five-person source fixture without changing the production roster or any
# frozen run. Existing meeting tests are also exercised with five participants.
baremodule LW
using Base
function newcomer_check_roster(expression)
    if expression isa Expr && expression.head==:const && length(expression.args)==1
        assignment=only(expression.args)
        if assignment isa Expr && assignment.head==:(=) && first(assignment.args)==:IDS
            return :(const IDS=("npc_a","npc_b","npc_c","npc_d","npc_e"))
        end
    end
    expression
end
include(path::AbstractString)=Base.include(newcomer_check_roster,@__MODULE__,path)
include(joinpath(@__DIR__,"../../src/lw/simulation/integrated.jl"))
include(joinpath(@__DIR__,"../../src/lw/world/generation.jl"))
include(joinpath(@__DIR__,"../../src/lw/simulation/policies.jl"))
end
include("symbol_diary_meeting_checks.jl")

const NEWCOMER_OLD_MEMBERS=("npc_a","npc_b","npc_c","npc_d")
function newcomer_check_confirm!(state,ref,proposal;word="くだもの",now=100)
    memory=state["symbol_mb_language"]["memory"]
    source="$proposal:$(state["actor"])"
    LW.symbol_observe!(memory,source*":observed",word,Dict(ref=>1.))
    decision=LW.symbol_begin!(memory,word,source*":interpret")
    @test decision!==nothing
    LW.symbol_feedback!(memory,decision.source,Dict(ref=>1.))
    receipt=(id=source*":reply",actor=state["actor"],text=word,gesture="point",
        display="visible-fruit",status="performed",us=now)
    @test LW.configured_symbol_agreement_confirm!(state,"home",proposal,decision;now,receipt)
    receipt.id
end
function newcomer_check_announce!(state,proposal,confirmations;word="くだもの",now=200,source=proposal*":announce")
    receipt=(id=source,observer=state["actor"],display="visible-fruit",heard=true,us=now)
    LW.configured_symbol_agreement_announce!(state,"home",proposal,word,confirmations;source,now,receipt)
end
function newcomer_check_old_agreements!(fixture)
    refs=Dict{String,String}();confirmations=Dict{String,String}()
    for actor in NEWCOMER_OLD_MEMBERS
        state=fixture.states[actor]
        LW.configured_symbol_agreement_setup!(state,true;members=NEWCOMER_OLD_MEMBERS)
        refs[actor],_=LW.configured_symbol_mb_object!(state,"red_round_fruit")
        confirmations[actor]=newcomer_check_confirm!(state,refs[actor],"old-four")
    end
    for actor in NEWCOMER_OLD_MEMBERS
        @test newcomer_check_announce!(fixture.states[actor],"old-four",confirmations)
    end
    (;refs,confirmations)
end

@testset "new member is not old consensus" begin
    fixture=sdm_fixture(;missing="npc_e")
    old=newcomer_check_old_agreements!(fixture)
    actor="npc_a";state=fixture.states[actor]
    group=LW.configured_symbol_agreement_group(state,"home")
    newcomer_check_confirm!(state,old.refs[actor],"unfinished-old";now=210)
    old_memory=sdm_bytes(state["symbol_mb_language"]["memory"])
    old_relations=sdm_bytes(group["relations"])
    old_announcements=sdm_bytes(group["announcements"])
    old_confirmations=sdm_bytes(group["confirmations"])
    old_state=sdm_bytes(state)
    @test_throws ErrorException LW.configured_symbol_agreement_setup!(state,true;members=LW.IDS)
    @test sdm_bytes(state)==old_state
    @test_throws ErrorException LW.configured_symbol_agreement_setup!(state,true;
        members=LW.IDS,allow_member_join=true)
    @test sdm_bytes(state)==old_state
    @test_throws ErrorException LW.configured_symbol_agreement_setup!(state,true;
        members=("npc_a","npc_b","npc_e"),allow_member_join=true,now=220)
    @test sdm_bytes(state)==old_state
    @test_throws ErrorException LW.configured_symbol_agreement_setup!(state,true;
        members=LW.IDS,allow_member_join=true,now=true)

    LW.configured_symbol_agreement_setup!(state,true;members=LW.IDS,allow_member_join=true,now=220)
    @test group["members"]==collect(LW.IDS)
    @test sdm_bytes(state["symbol_mb_language"]["memory"])==old_memory
    @test sdm_bytes(group["relations"])==old_relations
    @test sdm_bytes(group["announcements"])==old_announcements
    @test sdm_bytes(group["confirmations"])==old_confirmations
    @test Set(group["relations"][old.refs[actor]]["confirmed_by"])==Set(NEWCOMER_OLD_MEMBERS)
    @test LW.configured_symbol_agreement_word(state,old.refs[actor])=="くだもの"
    @test Set(("old-four","unfinished-old")) ⊆ group["closed_proposals"]
    record=last(state["symbol_mb_language"]["name_agreements"]["records"])
    @test record["event"]=="members_joined"
    @test record["added_members"]==["npc_e"]
    @test record["previous_members"]==collect(NEWCOMER_OLD_MEMBERS)
    unchanged=sdm_bytes(state)
    LW.configured_symbol_agreement_setup!(state,true;members=reverse(LW.IDS),allow_member_join=true,now=230)
    @test sdm_bytes(state)==unchanged
    restored=sdm_clone(state)
    @test LW.configured_symbol_agreement_word(restored,old.refs[actor])=="くだもの"
    late=copy(old.confirmations);late["npc_e"]="not-an-observed-reply"
    @test !newcomer_check_announce!(state,"old-four",late;now=240,source="late-old")
    @test !newcomer_check_announce!(state,"unfinished-old",late;now=240,source="late-pending")
    @test isempty(fixture.states["npc_e"]["symbol_mb_language"]["memory"]["words"])
    @test isempty(fixture.states["npc_e"]["symbol_mb_language"]["memory"]["targets"])

    # Fresh receipts from the expanded group are required. Four confirmations
    # remain insufficient even when all earlier participants know the word.
    confirmations=Dict{String,String}()
    for member in LW.IDS
        owner=fixture.states[member]
        LW.configured_symbol_agreement_setup!(owner,true;members=LW.IDS,allow_member_join=true,now=250)
        ref=member=="npc_e" ? first(LW.configured_symbol_mb_object!(owner,"red_round_fruit")) : old.refs[member]
        confirmations[member]=newcomer_check_confirm!(owner,ref,"new-five";now=260)
    end
    four=copy(confirmations);delete!(four,"npc_e")
    @test !newcomer_check_announce!(state,"new-five",four;now=270,source="incomplete-new")
    @test newcomer_check_announce!(state,"new-five",confirmations;now=280,source="complete-new")
    @test Set(group["relations"][old.refs[actor]]["confirmed_by"])==Set(LW.IDS)
end

@testset "normal diary meeting after newcomer arrival" begin
    fixture=sdm_fixture(;missing="npc_e")
    old=newcomer_check_old_agreements!(fixture)
    old_relations=Dict(actor=>sdm_bytes(LW.configured_symbol_agreement_group(fixture.states[actor],"home")["relations"])
        for actor in NEWCOMER_OLD_MEMBERS)
    newcomer_words=sdm_bytes(fixture.states["npc_e"]["symbol_mb_language"]["memory"]["words"])
    result=sdm_finish(fixture)
    @test result["status"]=="completed"
    @test all(topic["status"]=="deferred" for topic in result["topics"])
    @test all(topic["participants"]["npc_e"]=="no_own_evidence" for topic in result["topics"])
    @test all(isempty(topic["adopted_by"]) for topic in result["topics"])
    @test sdm_bytes(fixture.states["npc_e"]["symbol_mb_language"]["memory"]["words"])==newcomer_words
    for actor in NEWCOMER_OLD_MEMBERS
        group=LW.configured_symbol_agreement_group(fixture.states[actor],"home")
        @test group["members"]==collect(LW.IDS)
        @test sdm_bytes(group["relations"])==old_relations[actor]
        @test LW.configured_symbol_agreement_word(fixture.states[actor],old.refs[actor])=="くだもの"
    end
    stable=sdm_bytes(fixture)
    @test sdm_finish(fixture)==result
    @test sdm_bytes(fixture)==stable
end
