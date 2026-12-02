using Test, Random, Serialization
isdefined(@__MODULE__,:LW) || include(joinpath(@__DIR__,"../../src/lw/LW.jl"))

# A small owner-local relation graph, not a food registry or a cooking recipe.
function sx_fixture(owner="compound-owner";seed=34)
    memory=LW.symbol_memory(owner;seed)
    refs=Dict(key=>LW.symbol_register!(memory,owner*":"*key,LW.D("local_concept"=>key))
        for key in ("fish","acorn","roast","salt","cooked_fish","roasted_acorn","salted_fish"))
    for (key,word) in (("fish","さかな"),("acorn","どんぐり"),("roast","やき"),("salt","しお"))
        LW.symbol_observe!(memory,"initial:"*key,word,Dict(refs[key]=>1.))
    end
    LW.symbol_composition!(memory,refs["cooked_fish"],[refs["roast"],refs["fish"]])
    LW.symbol_composition!(memory,refs["roasted_acorn"],[refs["roast"],refs["acorn"]])
    LW.symbol_composition!(memory,refs["salted_fish"],[refs["salt"],refs["roast"],refs["fish"]])
    (memory=memory,refs=refs)
end
sx_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
sx_roundtrip(value)=begin
    buffer=IOBuffer();serialize(buffer,value);seekstart(buffer);deserialize(buffer)
end
sx_primitive_rows(memory)=Dict(word=>LW.symbol_distribution(memory,word) for word in keys(memory["words"]))

@testset "expressions combine independently named component MBs" begin
    f=sx_fixture();m=f.memory;r=f.refs
    @test LW.symbol_expression_valid("やき さかな")
    @test LW.symbol_expression_valid("しお やき さかな")
    @test !LW.symbol_valid_word("やき さかな")
    for text in (" やき さかな","やき  さかな","やき\tさかな","やき さかな ","やき さかな やき さかな やき")
        @test !LW.symbol_expression_valid(text)
    end
    @test LW.symbol_name!(m,r["cooked_fish"])=="やき さかな"
    @test LW.symbol_name!(m,r["roasted_acorn"])=="やき どんぐり"
    @test LW.symbol_name!(m,r["salted_fish"])=="しお やき さかな"
    @test only(LW.symbol_distribution(m,"やき さかな")).ref==r["cooked_fish"]
    @test only(LW.symbol_distribution(m,"やき どんぐり")).ref==r["roasted_acorn"]
    @test only(LW.symbol_distribution(m,"しお やき さかな")).ref==r["salted_fish"]
    @test isempty(LW.symbol_distribution(m,"しお どんぐり"))
    @test isempty(LW.symbol_distribution(m,"さかな やき"))
    @test isempty(LW.symbol_distribution(m,"ふしぎ さかな"))
    @test !haskey(m["words"],"やき さかな")
    @test all(!haskey(node["links"],r["cooked_fish"]) for node in values(m["words"]))
    before=sx_bytes(m)
    for _ in 1:3
        LW.symbol_distribution(m,"やき さかな");LW.symbol_snapshot(m)
        LW.symbol_expression_live(m,"やき さかな",r["cooked_fish"])
        LW.symbol_target_named(m,r["cooked_fish"])
    end
    @test sx_bytes(m)==before
    # A modifier's newly learned alias is shared by both owner-local compounds.
    for n in 1:4;LW.symbol_observe!(m,"new-roast:$n","あぶる",Dict(r["roast"]=>1.));end
    @test LW.symbol_name!(m,r["cooked_fish"])=="あぶる さかな"
    @test LW.symbol_name!(m,r["roasted_acorn"])=="あぶる どんぐり"
    @test only(LW.symbol_distribution(m,"あぶる さかな")).ref==r["cooked_fish"]
    @test only(LW.symbol_distribution(m,"やき さかな")).ref==r["cooked_fish"]
    # Existing holistic aliases can coexist; initial setup does not force them.
    LW.symbol_observe!(m,"whole-alias","うおやき",Dict(r["cooked_fish"]=>1.))
    @test only(LW.symbol_distribution(m,"うおやき")).ref==r["cooked_fish"]
    @test LW.symbol_expression_live(m,"あぶる さかな",r["cooked_fish"])
end

@testset "whole-product evidence updates only the composed relation" begin
    f=sx_fixture();m=f.memory;r=f.refs
    before_components=sx_primitive_rows(m)
    decision=LW.symbol_begin!(m,"やき さかな","wrong-result")
    @test decision.ref==r["cooked_fish"]
    @test LW.symbol_feedback!(m,"wrong-result",Dict(r["fish"]=>1.))
    @test only(LW.symbol_distribution(m,"やき さかな")).H>0
    @test sx_primitive_rows(m)==before_components
    @test m["pending"]===nothing
    @test !haskey(m["words"],"やき さかな")
    before=sx_bytes(m)
    @test !LW.symbol_feedback!(m,"wrong-result",Dict(r["fish"]=>1.))
    @test sx_bytes(m)==before
    components_after=sx_primitive_rows(m)
    @test LW.symbol_observe_expression!(m,"product-view","やき さかな",Dict(r["cooked_fish"]=>1.))
    @test sx_primitive_rows(m)==components_after
    before=sx_bytes(m)
    @test !LW.symbol_observe_expression!(m,"product-view","やき さかな",Dict(r["cooked_fish"]=>1.))
    @test sx_bytes(m)==before
    @test_throws Exception LW.symbol_observe_expression!(m,"product-view","やき さかな",Dict(r["fish"]=>1.))
    @test !LW.symbol_observe_expression!(m,"unknown-view","ふしぎ さかな",Dict(r["cooked_fish"]=>1.))
    @test !haskey(m["words"],"ふしぎ")
    @test !haskey(m["words"]["さかな"]["links"],r["cooked_fish"])
    LW.symbol_begin!(m,"やき さかな","unobserved")
    H_before=only(LW.symbol_distribution(m,"やき さかな")).H
    @test LW.symbol_feedback!(m,"unobserved",nothing)
    @test only(LW.symbol_distribution(m,"やき さかな")).H==H_before
end

@testset "actual expression use protects components; reading candidates does not" begin
    f=sx_fixture();m=f.memory;r=f.refs
    for node in values(m["words"]),link in values(node["links"]);link["used_since_sleep"]=false;end
    before=sx_bytes(m)
    @test LW.symbol_name!(m,r["cooked_fish"])=="やき さかな"
    @test sx_bytes(m)==before
    @test LW.symbol_mark_used!(m,"やき さかな",r["cooked_fish"];source="spoken-one",role="spoken",now=1)
    @test m["words"]["やき"]["links"][r["roast"]]["used_since_sleep"]
    @test m["words"]["さかな"]["links"][r["fish"]]["used_since_sleep"]
    @test !m["words"]["どんぐり"]["links"][r["acorn"]]["used_since_sleep"]
    before=sx_bytes(m)
    @test !LW.symbol_mark_used!(m,"やき さかな",r["cooked_fish"];source="spoken-one",role="spoken",now=1)
    @test sx_bytes(m)==before
    LW.symbol_sleep_forget!(m,1)
    @test m["words"]["やき"]["links"][r["roast"]]["support"]==1.
    @test m["words"]["さかな"]["links"][r["fish"]]["support"]==1.
    @test m["words"]["どんぐり"]["links"][r["acorn"]]["support"]==LW.SYMBOL_FORGETTING_RULES.retention
end

@testset "composition registration and pending interpretation survive restoration" begin
    f=sx_fixture();m=f.memory;r=f.refs
    before=sx_bytes(m)
    LW.symbol_composition!(m,r["cooked_fish"],[r["roast"],r["fish"]])
    @test sx_bytes(m)==before
    @test_throws Exception LW.symbol_composition!(m,r["cooked_fish"],[r["fish"],r["roast"]])
    @test_throws Exception LW.symbol_composition!(m,r["fish"],[r["roast"],r["cooked_fish"]])
    @test_throws Exception LW.symbol_composition!(m,r["salted_fish"],[r["salt"],"foreign:fish"])
    @test sx_bytes(m)==before
    # Ambiguous local composition hypotheses preserve their own RNG and outcome.
    second=LW.symbol_register!(m,"compound-owner:alternative",LW.D("local_concept"=>"alternative"))
    LW.symbol_composition!(m,second,[r["roast"],r["fish"]])
    @test length(LW.symbol_distribution(m,"やき さかな"))==2
    LW.symbol_begin!(m,"やき さかな","pending")
    restored=sx_roundtrip(m)
    @test LW.symbol_feedback!(m,"pending",Dict(r["cooked_fish"]=>1.))
    @test LW.symbol_feedback!(restored,"pending",Dict(r["cooked_fish"]=>1.))
    @test LW.symbol_snapshot(m)==LW.symbol_snapshot(restored)
    next_original=LW.symbol_begin!(m,"やき さかな","next")
    next_restored=LW.symbol_begin!(restored,"やき さかな","next")
    @test next_original==next_restored
    @test LW.symbol_snapshot(m)==LW.symbol_snapshot(restored)
end
