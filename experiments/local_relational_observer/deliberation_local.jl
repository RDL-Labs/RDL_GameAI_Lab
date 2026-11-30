using JSON3
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")
include("deliberation_model.jl")

# 暫定固定の対照条件。Values are subjective utility, NOT calories/seconds.
# A 60-second common evaluation horizon is a fixture; no world time advances.
# Review priors are supplied explicitly, not learned and not oracle results.
const DELIBERATION_LOCAL_RULES=(horizon_seconds=60.,effort=.05,delay_loss=.02,
    correction_probability=.7,preventable_loss=1.5,urgent_delay_loss=2.)

function deliberation_fixture_forecast(net;owner="local_actor",observed_us=0)
    LW.OutcomeForecast(owner,observed_us,DELIBERATION_LOCAL_RULES.horizon_seconds,:local_utility,
        (LW.OutcomeBranch(:forecast,1.;gains=(benefit=max(0.,net),),losses=(harm=max(0.,-net),)),))
end

deliberation_fixture_choices(action,hold=0.)=(
    DeliberationChoice("hold",deliberation_fixture_forecast(hold)),
    DeliberationChoice("give",deliberation_fixture_forecast(action)))

function deliberation_fixture_prior(;probability=DELIBERATION_LOCAL_RULES.correction_probability,
        benefit=DELIBERATION_LOCAL_RULES.preventable_loss,
        effort=DELIBERATION_LOCAL_RULES.effort,delay=DELIBERATION_LOCAL_RULES.delay_loss,
        misleading_loss=0.)
    LW.OutcomeForecast("local_actor",0,DELIBERATION_LOCAL_RULES.horizon_seconds,:local_utility,
        (LW.OutcomeBranch(:useful_revision,probability;gains=(avoided_loss=benefit,)),
         LW.OutcomeBranch(:no_helpful_revision,1-probability;losses=(misleading_revision=misleading_loss,)));
        costs=(thinking=effort,delay=delay))
end

function deliberation_fixture_cases()
    prior=deliberation_fixture_prior()
    rough=deliberation_fixture_choices(.4)
    [
        (name="own_shortage_recalled",rough=rough,prior=prior,
         revision=(key="recalled_own_next_meal",choices=deliberation_fixture_choices(-2.)),
         actual=(give=-2.,hold=0.)),
        (name="urgent_help",rough=rough,
         prior=deliberation_fixture_prior(delay=DELIBERATION_LOCAL_RULES.urgent_delay_loss),
         revision=(key="closer_check",choices=deliberation_fixture_choices(.6)),
         actual=(give=.4,hold=0.)),
        (name="familiar_low_information",rough=rough,
         prior=deliberation_fixture_prior(probability=.2,benefit=.02),
         revision=(key="familiar_check",choices=rough),actual=(give=.4,hold=0.)),
        (name="review_confirms_give",rough=rough,prior=prior,
         revision=(key="confirmed_surplus",choices=deliberation_fixture_choices(.6)),
         actual=(give=.6,hold=0.)),
        (name="review_has_no_observation",rough=rough,prior=prior,
         revision=nothing,actual=(give=.4,hold=0.)),
        (name="review_is_misleading",rough=rough,prior=prior,
         revision=(key="mistaken_shortage",choices=deliberation_fixture_choices(-2.)),
         actual=(give=.4,hold=0.)),
        (name="already_hold_without_review",rough=deliberation_fixture_choices(-1.),
         prior=deliberation_fixture_prior(benefit=0.),
         revision=(key="not_needed",choices=deliberation_fixture_choices(-1.)),
         actual=(give=-1.,hold=0.)),
    ]
end

function deliberation_local_results()
    map(deliberation_fixture_cases()) do fixture
        episode=DeliberationEpisode(fixture.rough,fixture.prior)
        # World outcome exists ONLY in the harness. Neither selection nor the
        # detail callback receives it. Detail is allowed to be mistaken.
        record=run_deliberation!(episode,()->fixture.revision)
        observed_net=getproperty(fixture.actual,Symbol(record.final_method))-record.paid_review_cost
        without_review=getproperty(fixture.actual,Symbol(record.tentative))
        (name=fixture.name,record=record,
         harness_outcome=(observed_net=observed_net,without_review=without_review,
            difference=observed_net-without_review))
    end
end

function write_deliberation_evidence(path)
    rows=deliberation_local_results()
    mkpath(dirname(path))
    open(path,"w") do io
        JSON3.pretty(io,(scope="controlled local forecasts, no normal LW connection",
            choice_mode="ranked composed score; softmax probabilities diagnostic only",
            horizon_seconds=DELIBERATION_LOCAL_RULES.horizon_seconds,cases=rows))
        println(io)
    end
    for row in rows
        record=row.record
        println(row.name,": ",record.tentative," -> ",record.gate," -> ",record.final_method,
            "; detail=",record.detail_calls,"; cost=",record.paid_review_cost,
            "; actual_delta=",round(row.harness_outcome.difference;digits=4))
    end
    rows
end

if abspath(PROGRAM_FILE)==@__FILE__
    target=isempty(ARGS) ? joinpath(@__DIR__,"evidence","deliberation-local-20261130.json") : abspath(ARGS[1])
    write_deliberation_evidence(target)
end
