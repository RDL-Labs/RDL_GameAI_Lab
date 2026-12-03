using JSON3, Test
include("predictability_model.jl")
const PP=PredictabilityProbe

# Prescribed local evidence, not a forced behavior path in the LW world.
# Simulated seconds, subjective loss/food values. No overnight full-world run.
function make_mind(;rules=PP.PREDICTABILITY_RULES)
    mind=PP.Mind("A";rules)
    for (segment,origin,destination) in (("out","home","food"),("work","food","food"),("back","food","home"))
        for condition in (:day,:dark,:lit)
            key=segment*"_"*string(condition)
            PP.add_context!(mind,key;origin,destination,condition,nominal_seconds=600.,
                expected_loss=condition==:day ? .05 : .8)
        end
        for repetition in 1:12
            key=segment*"_day";id=key*"_practice_"*string(repetition)
            PP.start_trial!(mind,id,key;coping=.5)
            PP.observe!(mind,id,id*":result";owner="A",context_key=key,status=:achieved,
                seconds=600.,loss=.05,loss_observed=true)
        end
    end
    mind
end
legs(night="dark")=Tuple((day=segment*"_day",night=segment*"_"*night) for segment in ("out","work","back"))
plan(mind;night="dark",until_night_seconds=1200.,hold_loss=.2)=PP.departure_forecast(mind,legs(night);
    observed_us=1_000_000,until_night_seconds,horizon_seconds=2100.,food_gain=4.,hold_loss,coping=0.)
function brief(label,forecast)
    (label=label,seconds=forecast.seconds,cautious_seconds=forecast.cautious_seconds,
     night_seconds=forecast.night_seconds,fear=forecast.fear,H=forecast.H,
     expected_loss=forecast.comparison.action.loss,depart_probability=forecast.depart_probability,
     stay_probability=forecast.stay_probability)
end
function run_probe()
    mind=make_mind();rows=NamedTuple[]
    push!(rows,brief("familiar_daylight",plan(mind;until_night_seconds=3000.)))
    frozen_departure=plan(mind);saved_departure=deepcopy(frozen_departure)
    push!(rows,brief("unknown_dark_return",frozen_departure))
    push!(rows,brief("unknown_lit_return_before_experience",plan(mind;night="lit")))
    push!(rows,brief("late_departure",plan(mind;until_night_seconds=300.)))

    # Matched outcome: a directed return takes 1200 instead of 600 seconds,
    # owner-observed additional loss 2 instead of the .8 prior.
    no_gain=make_mind(;rules=merge(PP.PREDICTABILITY_RULES,(fear_learning_gain=0.,)))
    learning=NamedTuple[]
    for (label,subject) in (("fear_gain",mind),("baseline_gain",no_gain))
        trial=PP.start_trial!(subject,"dark_delay","back_dark";coping=0.)
        before=trial.frozen
        PP.observe!(subject,"dark_delay","observed_return";owner="A",context_key="back_dark",
            status=:achieved,seconds=1200.,loss=2.,loss_observed=true)
        after=PP.context_snapshot(subject,"back_dark")
        push!(learning,(label=label,before=before,after=after))
    end
    push!(rows,brief("dark_return_after_delay",plan(mind)))
    push!(rows,brief("same_route_with_food_urgency",plan(mind;hold_loss=8.)))
    @test frozen_departure==saved_departure
    @test mind.trials["dark_delay"].frozen.seconds==600.
    @test learning[1].after.seconds>learning[2].after.seconds>600.
    @test learning[1].after.H==learning[2].after.H

    # Illumination changes the context label supplied by the observation adapter;
    # it grants no safety bonus by itself. Learn six observed lit returns.
    safe_learning=NamedTuple[]
    for repetition in 1:6
        id="lit_safe_"*string(repetition)
        trial=PP.start_trial!(mind,id,"back_lit";coping=0.)
        PP.observe!(mind,id,id*":result";owner="A",context_key="back_lit",status=:achieved,
            seconds=600.,loss=.05,loss_observed=true)
        push!(safe_learning,(episode=repetition,frozen_fear=trial.frozen.fear,
            learning_rate=trial.frozen.learning_rate,after=PP.context_snapshot(mind,"back_lit")))
    end
    push!(rows,brief("lit_return_after_safe_experience",plan(mind;night="lit")))
    @test rows[2].seconds==rows[3].seconds && rows[2].depart_probability==rows[3].depart_probability
    @test rows[end].depart_probability>rows[3].depart_probability
    @test rows[end].fear<rows[3].fear
    @test rows[6].depart_probability>rows[5].depart_probability

    # Warmed local read-only estimate cost; not a day-level performance claim.
    plan(mind)
    benchmark=@timed for _ in 1:1000;plan(mind);end
    output=(scope="local prescribed observations; shared LW accounting/selection; not runtime-connected",
        rules=PP.PREDICTABILITY_RULES,conditions=(nominal_leg_seconds=600,legs=3,day_practice_episodes=12,
            horizon_seconds=2100,food_gain=4,normal_hold_loss=.2,urgent_hold_loss=8,
            bad_return_seconds=1200,bad_loss=2,safe_return_seconds=600,safe_loss=.05,safe_episodes=6),
        comparisons=rows,matched_learning=learning,safe_learning=safe_learning,
        forecasts=(before=frozen_departure,after_dark=plan(mind),after_lit=plan(mind;night="lit")),
        measurement=(calls=1000,seconds=benchmark.time,allocated_bytes=benchmark.bytes,gc_seconds=benchmark.gctime))
    output_path=isempty(ARGS) ? joinpath(@__DIR__,"evidence","predictability-local-20261203.json") : ARGS[1]
    mkpath(dirname(output_path));open(io->JSON3.pretty(io,output),output_path,"w")
    for row in rows
        println(row.label,": seconds=",round(row.seconds;digits=2)," cautious=",round(row.cautious_seconds;digits=2),
            " fear=",round(row.fear;digits=4)," H=",round(row.H;digits=3),
            " depart=",round(100row.depart_probability;digits=2),"%")
    end
    println("matched learning: ",[(row.label,row.after.seconds,row.before.learning_rate,row.after.H) for row in learning])
    println("warmed 1000 forecasts: ",round(benchmark.time;digits=6)," seconds, ",benchmark.bytes," bytes")
    println("saved ",output_path)
end
run_probe()
