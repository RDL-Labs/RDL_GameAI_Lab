using Test, Random, Serialization
include("../../src/lw/LW.jl")

tentative_candidate(method,priority)=LW.D("method"=>method,"priority"=>priority,"question"=>"food_delivered")
tentative_bytes(value)=begin
    io=IOBuffer();serialize(io,value);take!(io)
end

# Keep the old algorithm in this test as an executable compatibility oracle.
# Inputs are already valid; validation is tested on the new hook separately.
function choose_before_hook!(loop,candidates,source)
    for candidate in candidates
        get!(() -> LW.MethodNode(0,loop.threshold,0),loop.methods,candidate["method"])
    end
    probabilities=loop.probabilistic ? LW.method_distribution(loop,candidates) : nothing
    selected=if probabilities===nothing
        LW.method_choice(loop,candidates)
    else
        draw=rand(loop.rng);index=length(candidates);cumulative=0.
        for i in eachindex(candidates)
            cumulative+=probabilities[i]
            if draw<cumulative;index=i;break;end
        end
        candidates[index]
    end
    loop.sequence+=1;loop.methods[selected["method"]].last_selected=loop.sequence
    loop.trial=(source=source,method=selected["method"],question=selected["question"])
    out=copy(selected);out["selection_mode"]=loop.probabilistic ? "probabilistic_H" : "weighted"
    if probabilities!==nothing
        index=findfirst(c->c===selected,candidates)
        out["selection_probability"]=probabilities[index]
        out["candidate_count"]=length(candidates)
        out["failure_repulsion"]=LW.method_score_parts(loop,selected).repulsion
    end
    loop.last_method=selected["method"];out
end

@testset "absent hook preserves existing choice, state and RNG" begin
    for probabilistic in (false,true), seed in (0,1,91), singleton in (false,true)
        rows=singleton ? [tentative_candidate("give",.2)] :
            [tentative_candidate("hold",0.),tentative_candidate("give",.2)]
        loop=LW.BasicLoop("hook-contract";probabilistic,seed)
        loop.H=3.;loop.methods["give"]=LW.MethodNode(.1,2.,2)
        baseline=deepcopy(loop)
        expected=choose_before_hook!(baseline,rows,"source")
        actual=LW.choose_method!(loop,rows,"source")
        @test actual==expected
        @test tentative_bytes(loop)==tentative_bytes(baseline)
        @test rand(copy(loop.rng))==rand(copy(baseline.rng))
    end
end

@testset "callback sees one tentative choice, only final method starts a trial" begin
    rows=[tentative_candidate("hold",0.),tentative_candidate("give",1.)]
    for probabilistic in (false,true)
        loop=LW.BasicLoop("hook-contract";probabilistic,seed=41)
        baseline=deepcopy(loop)
        expected=LW.choose_method!(baseline,rows,"source")
        calls=Ref(0);seen=Ref("")
        callback=(tentative,candidates)->begin
            calls[]+=1;seen[]=tentative["method"]
            @test loop.trial===nothing && loop.sequence==0 && loop.last_method===nothing
            other=only(c for c in candidates if c["method"]!=tentative["method"])
            merge(copy(other),LW.D("priority"=>2.,"refined_evidence"=>"owner_future_meal"))
        end
        selected=LW.choose_method!(loop,rows,"source";reconsider=callback)
        @test calls[]==1 && seen[]==expected["method"]
        @test selected["method"]!=expected["method"]
        @test loop.trial.method==selected["method"] && loop.trial.question=="food_delivered"
        @test loop.methods[expected["method"]].last_selected==0
        @test loop.methods[selected["method"]].last_selected==loop.sequence==1
        @test loop.last_method==selected["method"]
        @test all(node.H==0 && node.failure_count==0 && node.reward==0 for node in values(loop.methods))
        @test isempty(loop.events) && isempty(loop.credit_path) && isempty(loop.forecast_balances)
        @test rand(copy(loop.rng))==rand(copy(baseline.rng))
        @test selected["selection_probability"]===nothing
        @test selected["selection_mode"]=="reconsidered"
        @test selected["tentative_method"]==expected["method"]
        @test selected["tentative_selection_probability"]==get(expected,"selection_probability",nothing)
        LW.resolve_method!(loop,"source",nothing,nothing;creditable=false,goal_H_increment=0.)
        @test only(loop.events).method==selected["method"]
        @test all(node.H==0 && node.failure_count==0 for node in values(loop.methods))
    end
end

@testset "unchanged tentative is preserved without another draw" begin
    rows=[tentative_candidate("hold",0.),tentative_candidate("give",.2)]
    for probabilistic in (false,true), seed in (0,3,98)
        loop=LW.BasicLoop("hook-preserve";probabilistic,seed)
        baseline=deepcopy(loop);expected=LW.choose_method!(baseline,rows,"source")
        original=tentative_bytes(rows)
        actual=LW.choose_method!(loop,rows,"source";reconsider=(tentative,candidates)->tentative)
        @test actual["tentative_method"]==expected["method"]
        @test actual["selection_mode"]==expected["selection_mode"]
        @test get(actual,"selection_probability",nothing)==get(expected,"selection_probability",nothing)
        delete!(actual,"tentative_method");delete!(actual,"tentative_selection_probability")
        @test actual==expected
        @test tentative_bytes(loop)==tentative_bytes(baseline)
        @test tentative_bytes(rows)==original
    end
end

@testset "revised metadata is not reported as the original distribution" begin
    loop=LW.BasicLoop("metadata";probabilistic=true)
    rows=[tentative_candidate("hold",0.),tentative_candidate("give",1.)]
    original=tentative_bytes(rows)
    selected=LW.choose_method!(loop,rows,"source";reconsider=(tentative,candidates)->begin
        tentative["priority"]+=.4;tentative
    end)
    @test selected["selection_probability"]===nothing
    @test selected["tentative_selection_probability"] isa Float64
    @test selected["selection_mode"]=="reconsidered"
    @test tentative_bytes(rows)==original
end

@testset "invalid revised candidates never register a trial" begin
    rows=[tentative_candidate("hold",0.),tentative_candidate("give",1.)]
    invalid=Any[nothing,LW.D(),tentative_candidate("unknown",2.),
        merge(tentative_candidate("give",1.),LW.D("question"=>"another_question")),
        tentative_candidate("give",NaN),
        merge(tentative_candidate("give",1.),LW.D("decision_H"=>-1.)),
        merge(tentative_candidate("give",1.),LW.D("forecast_H"=>-1.)),
        merge(tentative_candidate("give",1.),LW.D("observation_log_prior"=>Inf))]
    for revised in invalid
        loop=LW.BasicLoop("invalid";probabilistic=true,seed=19)
        baseline=deepcopy(loop);LW.choose_method!(baseline,rows,"source")
        @test_throws Exception LW.choose_method!(loop,rows,"source";reconsider=(tentative,candidates)->revised)
        @test loop.trial===nothing && loop.sequence==0 && loop.last_method===nothing
        @test isempty(loop.events) && all(node.last_selected==0 && node.H==0 for node in values(loop.methods))
        @test rand(copy(loop.rng))==rand(copy(baseline.rng)) # tentative draw was consumed once
    end
    loop=LW.BasicLoop("throws";probabilistic=true)
    @test_throws ErrorException LW.choose_method!(loop,rows,"source";reconsider=(tentative,candidates)->error("detail failed"))
    @test loop.trial===nothing && loop.sequence==0 && loop.last_method===nothing
end
