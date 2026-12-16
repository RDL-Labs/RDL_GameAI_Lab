# Counterfactual replay. The original animals and bond remain. Remove only
# one animal's seasonal place associations at the beginning of each year.
include("migration.jl")

function transfer_test(out)
    reference=JSON3.read(read(joinpath(out,"migration.json")))
    println("Same training as migration.jl | mother + young | temporary guide 1, 0.5, OFF",
        " | erase child places at day 720 | erase mother places at day 1080",
        " | replay fourth year with neither as control")
    trial=pair_trial()
    year=Deer.ISLAND_YEAR.days
    open(joinpath(out,"transfer-days.jsonl"),"w") do stream
        training=trial_days!(trial,2year,stream,:training)
        @assert JSON3.read(JSON3.write(training))==reference.training
        @assert all(trial.island_run.herd.alive)
        @assert trial.migration.guide===trial.migration.lesson===nothing
        @assert all(m->isempty(m.current),trial.migration.memory)
        trial.migration.memory[2]=Deer.SeasonalMemory()
        following=trial_days!(trial,year,stream,:mother_only)
        @assert all(a->a.agents[2].remembered===nothing,following)
        @assert all(trial.island_run.herd.alive)
        @assert all(m->isempty(m.current),trial.migration.memory)
        trial.migration.memory[1]=Deer.SeasonalMemory()
        control=deepcopy(trial)
        control.migration.use_memory=false
        carrying=trial_days!(trial,year,stream,:young_only)
        @assert all(a->a.agents[1].remembered===nothing,carrying)
        silent=trial_days!(control,year,stream,:silent)
        report=(settings=MIGRATION_TRIAL,following,carrying,silent)
        write(joinpath(out,"transfer.json"),JSON3.write(report))
        println("Finished transfer replay ",length.((following,carrying,silent)))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    transfer_test(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-migration") : only(ARGS))
end
