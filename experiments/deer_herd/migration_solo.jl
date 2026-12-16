# From the preceding test's pre-year-4 state, move the mother off scene.
# Keep both RNG slots and the entire pre-branch history, including grazing.
include("migration.jl")
function solo_test(out)
    reference=JSON3.read(read(joinpath(out,"transfer.json")))
    println("Same 720d training and 360d mother-only replay | temporary guide OFF after day 720",
        " | mother out of scene before year 4 | compare young recall ON and OFF")
    trial=pair_trial()
    year=Deer.ISLAND_YEAR.days
    training=trial_days!(trial,2year,devnull,:training)
    trial.migration.memory[2]=Deer.SeasonalMemory()
    following=trial_days!(trial,year,devnull,:mother_only)
    @assert JSON3.read(JSON3.write(following))==reference.following
    @assert all(trial.island_run.herd.alive)
    @assert trial.migration.guide===trial.migration.lesson===nothing
    trial.migration.memory[1]=Deer.SeasonalMemory()
    # Diagnostic exclusion only. No death event / starvation is simulated.
    herd=trial.island_run.herd
    herd.alive[1]=false
    control=deepcopy(trial)
    control.migration.use_memory=false
    solo=trial_days!(trial,year,devnull,:solo)
    silent=trial_days!(control,year,devnull,:silent_solo)
    @assert all(r->r.agents[1].seconds==0 && !r.agents[1].died,Iterators.flatten((solo,silent)))
    write(joinpath(out,"solo.json"),JSON3.write((settings=MIGRATION_TRIAL,absent=1,solo,silent)))
    println("Finished solo replay ",length.((training,following,solo,silent)))
end
if abspath(PROGRAM_FILE)==@__FILE__
    solo_test(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-migration") : only(ARGS))
end
