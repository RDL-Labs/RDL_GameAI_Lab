using Test, Random, Serialization
include("../../src/lw/LW.jl")

reconsider_row(method,priority;fields...)=merge(
    LW.D("method"=>method,"priority"=>priority,"question"=>"food_delivered"),
    LW.D(string(key)=>value for (key,value) in fields))
function reconsider_bytes(value)
    io=IOBuffer();serialize(io,value);take!(io)
end
reconsider_restore(value)=deserialize(IOBuffer(reconsider_bytes(value)))

@testset "unchanged evaluation preserves tentative identity without drawing" begin
    original=[reconsider_row("hold",0.),reconsider_row("give",.25)]
    variants=[deepcopy(original),reverse(deepcopy(original)),
        [merge(copy(original[1]),LW.D("remembered"=>"new description")),copy(original[2])],
        [copy(original[1]),reconsider_row("give",.5;observation_log_prior=-.25)],
        [copy(original[1]),reconsider_row("give",nextfloat(.25))]]
    for revised in variants
        loop=LW.BasicLoop("reconsider-equal";probabilistic=true,seed=7)
        loop.H=31.;loop.methods["give"]=LW.MethodNode(.4,2.,9)
        before=reconsider_bytes(loop);rows_before=reconsider_bytes((original,revised))
        result=LW.reconsider_method_choice!(loop,original,revised,original[1];
            draw=()->error("unchanged evaluation must not draw"))
        @test result.selected["method"]=="hold" # retain even the nonmaximum tentative choice
        @test !result.evaluation_changed && !result.resampled
        @test result.probabilities===nothing && result.draw===nothing
        @test result.selected_probability===nothing
        @test reconsider_bytes(loop)==before
        @test reconsider_bytes((original,revised))==rows_before
    end
end

@testset "changed evaluation samples softmax rather than forcing the maximum" begin
    loop=LW.BasicLoop("reconsider-softmax";probabilistic=true,seed=13)
    original=[reconsider_row("hold",0.),reconsider_row("give",-.5)]
    revised=[reconsider_row("hold",0.),reconsider_row("give",.75)]
    expected=LW.method_distribution(loop,revised)
    before=reconsider_bytes(loop)
    @test 0<expected[1]<expected[2]<1
    for (sample,method) in ((0.,"hold"),(prevfloat(1.),"give"))
        calls=Ref(0)
        result=LW.reconsider_method_choice!(loop,original,revised,original[1];
            draw=()->begin calls[]+=1;sample end)
        @test result.evaluation_changed && result.resampled
        @test result.selected["method"]==method
        @test result.probabilities≈expected
        @test result.draw==sample && calls[]==1
        @test result.selected_probability==expected[findfirst(c->c["method"]==method,revised)]
        @test reconsider_bytes(loop)==before # supplied draw; evaluation has no action-side effects
    end
    # A new draw may return the same method. That still counts as resampling.
    same=LW.reconsider_method_choice!(loop,original,revised,original[1];draw=()->0.)
    @test same.resampled && same.selected["method"]==original[1]["method"]
    @test same.selected["reconsidered_selection"]["probability_scope"]=="conditional_on_refined_evaluation"
end

@testset "own-H and observation terms participate, parent H does not flatten" begin
    original=[reconsider_row("hold",0.),reconsider_row("give",.25)]
    for revised in ([copy(original[1]),reconsider_row("give",.25;forecast_H=2.)],
                    [copy(original[1]),reconsider_row("give",.25;observation_log_prior=.8)])
        low=LW.BasicLoop("reconsider-terms";probabilistic=true,seed=4)
        high=deepcopy(low);high.H=32.
        a=LW.reconsider_method_choice!(low,original,revised,original[2];draw=()->.5)
        b=LW.reconsider_method_choice!(high,original,revised,original[2];draw=()->.5)
        @test a.evaluation_changed && a.resampled
        @test a.probabilities≈LW.method_distribution(low,revised)
        @test a.probabilities==b.probabilities && a.selected==b.selected
        @test low.H==0. && high.H==32.
        @test low.trial===nothing && high.trial===nothing
    end
    # Real small differences survive the numerical-roundoff allowance.
    small=[copy(original[1]),reconsider_row("give",.25+1e-8)]
    @test LW.reconsider_method_choice!(LW.BasicLoop("small"),original,small,original[1];draw=()->.5).resampled
end

@testset "only feasible choices receive probability, including one survivor" begin
    original=[reconsider_row("hold",0.),reconsider_row("give",1.)]
    revised=[reconsider_row("hold",0.),reconsider_row("give",100.;feasible=false)]
    loop=LW.BasicLoop("reconsider-feasible";probabilistic=true)
    calls=Ref(0)
    result=LW.reconsider_method_choice!(loop,original,revised,original[2];
        draw=()->begin calls[]+=1;prevfloat(1.) end)
    @test result.selected["method"]=="hold"
    @test result.probabilities==[1.,0.]
    @test result.resampled && calls[]==1 && result.selected_probability==1.
    one=[reconsider_row("hold",0.)];one_revised=[reconsider_row("hold",.5)]
    singleton=LW.reconsider_method_choice!(loop,one,one_revised,one[1];
        draw=()->begin calls[]+=1;.7 end)
    @test singleton.resampled && calls[]==2
    @test singleton.probabilities==[1.] && singleton.selected["method"]=="hold"
end

@testset "RNG advances exactly once only for changed evaluation; restore agrees" begin
    original=[reconsider_row("hold",0.),reconsider_row("give",.25)]
    revised=[reconsider_row("hold",0.),reconsider_row("give",.75)]
    loop=LW.BasicLoop("reconsider-state";probabilistic=true,seed=56)
    loop.H=3.;loop.methods["give"]=LW.MethodNode(.5,2.,5)
    loop.methods["give"].reward=.2
    before=reconsider_bytes(loop)
    LW.reconsider_method_choice!(loop,original,deepcopy(original),original[2])
    @test reconsider_bytes(loop)==before
    expected=deepcopy(loop);expected_draw=rand(expected.rng)
    restored=reconsider_restore(loop)
    result=LW.reconsider_method_choice!(loop,original,revised,original[2])
    replay=LW.reconsider_method_choice!(restored,original,revised,original[2])
    @test result.draw==expected_draw
    @test reconsider_bytes(loop)==reconsider_bytes(expected)
    @test result==replay
    @test reconsider_bytes(loop)==reconsider_bytes(restored)
    @test loop.trial===nothing && loop.sequence==0 && loop.last_method===nothing
    @test loop.methods["give"].H==.5 && loop.methods["give"].reward==.2
    @test isempty(loop.events) && isempty(loop.credit_path) && isempty(loop.forecast_balances)
end

@testset "invalid refined inputs fail before consuming a draw" begin
    original=[reconsider_row("hold",0.),reconsider_row("give",.25)]
    invalid=[
        [original[1]],
        [original[1],reconsider_row("other",1.)],
        [original[1],original[1]],
        [original[1],merge(copy(original[2]),LW.D("question"=>"different_goal"))],
        [original[1],reconsider_row("give",NaN)],
        [original[1],reconsider_row("give",.25;observation_log_prior=Inf)],
        [original[1],reconsider_row("give",.25;forecast_H=-1.)],
        [reconsider_row("hold",0.;feasible=false),reconsider_row("give",.25;feasible=false)]]
    for revised in invalid
        loop=LW.BasicLoop("reconsider-invalid";probabilistic=true,seed=1)
        before=reconsider_bytes(loop);calls=Ref(0)
        @test_throws Exception LW.reconsider_method_choice!(loop,original,revised,original[1];
            draw=()->begin calls[]+=1;.5 end)
        @test calls[]==0
        @test reconsider_bytes(loop)==before
    end
end

@testset "normal choice hook registers only final trial with two total draws" begin
    original=[reconsider_row("hold",0.),reconsider_row("give",.25)]
    loop=LW.BasicLoop("reconsider-hook";probabilistic=true,seed=17)
    expected_rng=copy(loop.rng);rand(expected_rng);rand(expected_rng)
    review=Ref{Any}(nothing);tentative=Ref("")
    selected=LW.choose_method!(loop,original,"one-source";reconsider=(proposal,rows)->begin
        @test loop.trial===nothing && loop.sequence==0
        tentative[]=proposal["method"]
        revised=[copy(rows[1]),merge(copy(rows[2]),LW.D("priority"=>.75))]
        review[]=LW.reconsider_method_choice!(loop,rows,revised,proposal)
        review[].selected
    end)
    @test review[].resampled
    @test rand(copy(loop.rng),UInt64)==rand(expected_rng,UInt64)
    @test loop.sequence==1 && loop.trial.source=="one-source"
    @test loop.trial.method==selected["method"]==loop.last_method
    @test loop.methods[selected["method"]].last_selected==1
    @test all(node.last_selected==0 for (method,node) in loop.methods if method!=selected["method"])
    @test all(node.H==0. && node.reward==0. && node.failure_count==0 for node in values(loop.methods))
    @test isempty(loop.events) && isempty(loop.credit_path)
    @test selected["tentative_method"]==tentative[]
    @test selected["selection_probability"]===nothing
    @test selected["selection_mode"]=="reconsidered"
    @test selected["reconsidered_selection"]["selected_probability"]==review[].selected_probability
end
