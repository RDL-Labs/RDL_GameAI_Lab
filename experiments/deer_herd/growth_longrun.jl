# Same family, growth and 12-second passive observations as the three-year trial.
include("breeding.jl")

if abspath(PROGRAM_FILE)==@__FILE__
    1<=length(ARGS)<=4 || error("growth_longrun.jl new_output [total_days] [previous_output [saved_day]]")
    days=length(ARGS)>1 ? parse(Int,ARGS[2]) : 10Deer.ISLAND_YEAR.days
    resume=length(ARGS)>=3 ? ARGS[3] : nothing
    resume_day=length(ARGS)==4 ? parse(Int,ARGS[4]) : nothing
    run_breeding(ARGS[1];layout=:family,days,comparison=:growth,checkpoint=true,resume,resume_day)
end
