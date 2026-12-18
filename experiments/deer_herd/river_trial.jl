include("breeding.jl")

if abspath(PROGRAM_FILE)==@__FILE__
    winter=!isempty(ARGS) && first(ARGS) in ("--winter-memory","--winter-arrival")
    args=winter ? ARGS[2:end] : ARGS
    1<=length(args)<=4 || error("river_trial.jl [--winter-memory|--winter-arrival] new_output [total_days [resume_directory [day]]]")
    days=length(args)>=2 ? parse(Int,args[2]) : Deer.ISLAND_YEAR.days
    resume=length(args)>=3 ? args[3] : nothing
    resume_day=length(args)==4 ? parse(Int,args[4]) : nothing
    layout=!winter ? :banks : first(ARGS)=="--winter-arrival" ? :winter_arrival : :winter_banks
    println("Initial positions only | ",JSON3.write(bank_founders()))
    run_breeding(args[1];layout,days,comparison=:early_stag_forage,checkpoint=true,resume,resume_day)
end
