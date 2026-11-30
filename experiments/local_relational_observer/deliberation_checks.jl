using Test, Random, Serialization
include("deliberation_local.jl")

deliberation_bytes(value)=begin
    io=IOBuffer();serialize(io,value);take!(io)
end

@testset "controlled immediate/review/hold cases" begin
    expected=(
        ("review","hold",1,-.07),
        ("commit","give",0,.4),
        ("commit","give",0,.4),
        ("review","give",1,.53),
        ("review","give",1,.33),
        ("review","hold",1,-.07),
        ("commit","hold",0,0.),
    )
    rows=deliberation_local_results()
    for (row,wanted) in zip(rows,expected)
        @test row.record.gate==wanted[1]
        @test row.record.final_method==wanted[2]
        @test row.record.detail_calls==wanted[3]
        @test row.harness_outcome.observed_net≈wanted[4]
    end
    @test rows[1].harness_outcome.difference>0
    @test rows[6].harness_outcome.difference<0 # reconsideration is no oracle
    @test rows[5].record.observation_status=="unobserved"
    @test rows[5].record.rough_evaluation==rows[5].record.refined_evaluation
    @test rows[7].record.tentative=="hold" # avoidable loss relative to hold, not bad give
    @test rows[1].record.review_evaluation==rows[4].record.review_evaluation==
          rows[5].record.review_evaluation==rows[6].record.review_evaluation
    @test rows[1].record.paid_review_cost==rows[5].record.paid_review_cost==
          rows[6].record.paid_review_cost
end

@testset "review value, cost and own H have separate effects" begin
    rough=deliberation_fixture_choices(.4)
    review_probability(;kwargs...)=deliberation_gate(DeliberationEpisode(rough,
        deliberation_fixture_prior(;kwargs...))).probabilities[2]
    @test review_probability(benefit=.1)<review_probability(benefit=1.)<review_probability(benefit=2.)
    @test review_probability(delay=0.)>review_probability(delay=.5)>review_probability(delay=2.)
    @test review_probability(effort=0.)>review_probability(effort=.5)>review_probability(effort=2.)
    @test review_probability(misleading_loss=0.)>review_probability(misleading_loss=1.)
    # Cost is NOT multiplied by the chance of helpful information.
    for probability in (0.,.2,1.)
        free=LW.outcome_value(deliberation_fixture_prior(;probability,effort=0.,delay=0.)).net
        paid=LW.outcome_value(deliberation_fixture_prior(;probability,effort=.3,delay=.4)).net
        @test free-paid≈.7
    end
    review_loop=LW.BasicLoop("review";seed=91)
    baseline=deliberation_gate(DeliberationEpisode(rough,deliberation_fixture_prior();review_loop))
    review_loop.H=128.
    @test deliberation_gate(DeliberationEpisode(rough,deliberation_fixture_prior();review_loop))==baseline
    review_loop.methods["review"]=LW.MethodNode(4.,2.,0)
    penalized=DeliberationEpisode(rough,deliberation_fixture_prior();review_loop)
    @test deliberation_gate(penalized).probabilities[2]<baseline.probabilities[2]
    @test run_deliberation!(penalized,()->error("detail must stay lazy")).gate=="commit"
    tie=DeliberationEpisode(rough,deliberation_fixture_prior(probability=1.,benefit=.5,effort=.5,delay=0.))
    @test deliberation_gate(tie).scores==[0.,0.]
    @test run_deliberation!(tie,()->error("tied review is not additional evidence")).gate=="commit"
end

@testset "no reroll, hidden detail lookup, fictitious H or repeated expense" begin
    fixture=first(deliberation_fixture_cases())
    action_loop=LW.BasicLoop("aid";seed=41)
    action_loop.H=9.
    action_loop.methods["give"]=LW.MethodNode(.2,2.,3)
    review_loop=LW.BasicLoop("review";seed=42)
    review_loop.methods["review"]=LW.MethodNode(.1,2.,0)
    originals=deliberation_bytes((action_loop,review_loop))
    episode=DeliberationEpisode(fixture.rough,fixture.prior;action_loop,review_loop)
    frozen=deliberation_bytes((episode.action_loop,episode.review_loop))
    rng_before=(copy(episode.action_loop.rng),copy(episode.review_loop.rng))
    detail_calls=Ref(0)
    observe=()->begin detail_calls[]+=1;fixture.revision end
    record=run_deliberation!(episode,observe)
    @test record.final_method=="hold"
    @test detail_calls[]==1
    @test deliberation_bytes((action_loop,review_loop))==originals
    @test deliberation_bytes((episode.action_loop,episode.review_loop))==frozen
    @test rand(copy(episode.action_loop.rng))==rand(rng_before[1])
    @test rand(copy(episode.review_loop.rng))==rand(rng_before[2])
    @test run_deliberation!(episode,()->error("never rerun"))===record
    @test episode.detail_calls==1 && episode.paid_cost==record.paid_review_cost
    restored=deserialize(IOBuffer(deliberation_bytes(episode)))
    @test run_deliberation!(restored,()->error("restored completed episode"))==record
    @test restored.detail_calls==1 && restored.paid_cost==record.paid_review_cost
    # External changes cannot silently revise this frozen decision.
    action_loop.methods["give"].H=100.
    review_loop.methods["review"].H=100.
    @test deliberation_bytes((episode.action_loop,episode.review_loop))==frozen
    # A detail callback is not called in the immediate branch even if it fails.
    immediate=DeliberationEpisode(fixture.rough,deliberation_fixture_prior(delay=2.))
    @test run_deliberation!(immediate,()->error("no pre-read" )).detail_calls==0
    @test immediate.paid_cost==0.
end

@testset "confirmations and ties preserve the tentative option" begin
    fixture=first(deliberation_fixture_cases())
    for revision in (nothing,(key="confirmed",choices=fixture.rough),
            (key="tie",choices=deliberation_fixture_choices(0.)))
        episode=DeliberationEpisode(fixture.rough,fixture.prior)
        record=run_deliberation!(episode,()->revision)
        @test record.tentative==record.final_method=="give"
        @test !record.changed
        @test record.detail_calls==1
        @test record.paid_review_cost≈.07
        @test run_deliberation!(episode,()->error("no repeated observation"))===record
    end
    # Costs common to all final choices are paid once, not used to bias hold.
    episode=DeliberationEpisode(deliberation_fixture_choices(.4),deliberation_fixture_prior(effort=.8))
    record=run_deliberation!(episode,()->(key="small_positive",choices=deliberation_fixture_choices(.1)))
    @test record.final_method=="give" && record.final_forecast_net<0
    @test record.refined_evaluation.values==[0.,.1]
    @test record.final_forecast_net≈.1-.82
end

@testset "forecast scope and failed callback contracts" begin
    fixture=first(deliberation_fixture_cases())
    @test_throws ArgumentError DeliberationEpisode((),fixture.prior)
    @test_throws ArgumentError DeliberationEpisode((fixture.rough[2],),fixture.prior)
    @test_throws ArgumentError DeliberationEpisode((fixture.rough...,fixture.rough[1]),fixture.prior)
    bad=DeliberationChoice("hold",deliberation_fixture_forecast(0.;owner="hidden_peer"))
    @test_throws ArgumentError DeliberationEpisode((bad,fixture.rough[2]),fixture.prior)
    other_time=DeliberationChoice("hold",deliberation_fixture_forecast(0.;observed_us=1))
    @test_throws ArgumentError DeliberationEpisode((other_time,fixture.rough[2]),fixture.prior)
    @test_throws ArgumentError deliberation_fixture_prior(probability=1.2)
    @test_throws ArgumentError deliberation_fixture_prior(delay=-1.)
    episode=DeliberationEpisode(fixture.rough,fixture.prior)
    @test_throws ArgumentError run_deliberation!(episode,()->(key="rough",choices=fixture.rough))
    @test episode.phase==:failed && episode.detail_calls==1 && episode.paid_cost≈.07
    @test_throws ArgumentError run_deliberation!(episode,()->error("no automatic retry"))
    @test episode.detail_calls==1 && episode.paid_cost≈.07
    changed_set=DeliberationEpisode(fixture.rough,fixture.prior)
    @test_throws ArgumentError run_deliberation!(changed_set,
        ()->(key="new",choices=(fixture.rough[1],)))
    failed_callback=DeliberationEpisode(fixture.rough,fixture.prior)
    @test_throws ErrorException run_deliberation!(failed_callback,()->error("sensor failed"))
    @test failed_callback.phase==:failed && failed_callback.paid_cost≈.07
    @test_throws ArgumentError run_deliberation!(failed_callback,()->nothing)
    @test failed_callback.detail_calls==1
end

write_deliberation_evidence(joinpath(@__DIR__,"evidence","deliberation-local-20261130.json"))
