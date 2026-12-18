include("breeding.jl")

if abspath(PROGRAM_FILE)==@__FILE__
    1<=length(ARGS)<=3 || error("river_trial.jl new_output [total_days [resume_directory]]")
    days=length(ARGS)>=2 ? parse(Int,ARGS[2]) : Deer.ISLAND_YEAR.days
    resume=length(ARGS)==3 ? ARGS[3] : nothing
    println("Initial positions only | ",JSON3.write(bank_founders()))
    run_breeding(ARGS[1];layout=:banks,days,comparison=:early_stag_forage,checkpoint=true,resume)
end
