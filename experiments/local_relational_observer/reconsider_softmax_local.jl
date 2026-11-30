# Controlled selection fixtures, not normal-LW nutrient forecasts or life results.
using JSON3
include("../../src/lw/LW.jl")

function reconsider_softmax_local(output)
    cases=(
        (name="unchanged",before=.4,after=.4,draw=.1),
        (name="rounding_only",before=.4,after=nextfloat(.4),draw=.1),
        (name="loss_recalled_hold",before=.4,after=-.6,draw=.2),
        (name="loss_recalled_still_give",before=.4,after=-.6,draw=.9),
        (name="gain_recalled",before=.4,after=1.4,draw=.8))
    records=Any[]
    for scenario in cases
        loop=LW.BasicLoop("aid-local-softmax";probabilistic=true,seed=29)
        row(method,score)=LW.D("method"=>method,"priority"=>score,"question"=>"food_delivered")
        rough=[row("hold",0.),row("give",scenario.before)]
        refined=[row("hold",0.),row("give",scenario.after)]
        draws=Ref(0)
        selected=LW.reconsider_method_choice!(loop,rough,refined,rough[2];
            draw=()->(draws[]+=1;scenario.draw))
        push!(records,LW.D("case"=>scenario.name,"tentative"=>"give",
            "rough_scores"=>[c["priority"] for c in rough],
            "refined_scores"=>[c["priority"] for c in refined],
            "methods"=>[c["method"] for c in refined],
            "evaluation_changed"=>selected.evaluation_changed,"resampled"=>selected.resampled,
            "draws"=>draws[],"draw"=>selected.draw,"probabilities"=>selected.probabilities,
            "selected_probability"=>selected.selected_probability,"final"=>selected.selected["method"],
            "H"=>loop.H,"trial"=>loop.trial,"sequence"=>loop.sequence))
    end
    report=LW.D("model"=>"controlled_refinement_softmax",
        "scope"=>"Local selection fixtures. Scores and draws are supplied for comparison; no world or hidden peer state is read.",
        "base_commit"=>"4d94531","rounding"=>LW.RECONSIDERATION_SCORE_ROUNDING,"cases"=>records)
    mkpath(dirname(abspath(output)))
    open(output,"w") do io;JSON3.pretty(io,report);println(io);end
    println(JSON3.write(report))
end

if abspath(PROGRAM_FILE)==@__FILE__
    output=isempty(ARGS) ? joinpath(@__DIR__,"evidence","reconsider-softmax-20261130.json") : only(ARGS)
    reconsider_softmax_local(output)
end
