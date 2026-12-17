# Same family, growth and 12-second passive observations as the three-year trial.
include("breeding.jl")

if abspath(PROGRAM_FILE)==@__FILE__
    early_stag=!isempty(ARGS) && first(ARGS)=="--early-stag-forage"
    autumn=early_stag || (!isempty(ARGS) && first(ARGS)=="--autumn-forage")
    with_body=autumn || (!isempty(ARGS) && first(ARGS)=="--seasonal-macro")
    seasonal=with_body || (!isempty(ARGS) && first(ARGS)=="--seasonal-drive")
    args=seasonal ? ARGS[2:end] : ARGS
    1<=length(args)<=4 || error("growth_longrun.jl [--seasonal-drive|--seasonal-macro|--autumn-forage|--early-stag-forage] new_output [total_days] [previous_output [saved_day]]")
    days=length(args)>1 ? parse(Int,args[2]) : 10Deer.ISLAND_YEAR.days
    resume=length(args)>=3 ? args[3] : nothing
    resume_day=length(args)==4 ? parse(Int,args[4]) : nothing
    comparison=early_stag ? :early_stag_forage : autumn ? :autumn_forage :
        with_body ? :seasonal_macro : seasonal ? :seasonal_growth : :growth
    run_breeding(args[1];layout=:family,days,comparison,checkpoint=true,resume,resume_day)
end
