# Fresh normal LW run. The only added scene behavior is the explicit
# predictability adapter; current local illumination and camp torches stay ON.
# Usage: julia --project=. experiments/predictability/run.jl BASE_INPUT FRESH_OUTPUT [DAYS=10]
using JSON3, SHA, Dates, Test
length(ARGS) in (2,3) || error("BASE_INPUT FRESH_OUTPUT [DAYS=10]")
const predictability_run_input_path=abspath(ARGS[1])
const predictability_run_out=abspath(ARGS[2])
const predictability_run_days=length(ARGS)==3 ? parse(Int,ARGS[3]) : 10
const predictability_run_repo=normpath(joinpath(@__DIR__,"../.."))
ispath(predictability_run_out) && error("fresh output required")
0<predictability_run_days<=180 || error("supported day range is 1..180")
const predictability_run_original=JSON3.read(read(predictability_run_input_path,String),Dict{String,Any})
const predictability_run_input=deepcopy(predictability_run_original)
const predictability_run_roster=String.(predictability_run_input["scene"]["experimental_actor_ids"])
length(unique(predictability_run_roster))==length(predictability_run_roster)==4 || error("four unique actors required")
for key in ("positions","reserve","initial_inventory","initial_inventory_kinds","initial_personal_stock")
    length(predictability_run_input["scene"][key])==4 || error("actor input mismatch: $key")
end
get(get(predictability_run_input["scene"],"wildlife",Dict()),"enabled",false) && error("human-only input required")
get(predictability_run_input["scene"],"macronutrient_body",false) || error("current body model required")
predictability_run_input["config"]["days"]=predictability_run_days
predictability_run_input["scene"]["predictability_forecast"]=true
predictability_run_input["scene"]["predictability_diagnostics"]=true
predictability_run_input["scene"]["camp_torches"]=true
predictability_run_input["scene"]["local_lighting"]=true

function predictability_repository_head(repo)
    gitdir=joinpath(repo,".git")
    isfile(gitdir) && (gitdir=normpath(joinpath(repo,strip(replace(read(gitdir,String),"gitdir:"=>"")))))
    head=strip(read(joinpath(gitdir,"HEAD"),String))
    startswith(head,"ref: ") || return head
    reference=head[6:end];reference_path=joinpath(gitdir,reference)
    isfile(reference_path) && return strip(read(reference_path,String))
    for row in eachline(joinpath(gitdir,"packed-refs"))
        parts=split(row);length(parts)==2 && parts[2]==reference && return parts[1]
    end
    error("cannot resolve repository HEAD")
end
mkpath(predictability_run_out)
const predictability_run_source=joinpath(predictability_run_out,"source")
mkpath(joinpath(predictability_run_source,"integrations"))
cp(joinpath(predictability_run_repo,"src"),joinpath(predictability_run_source,"src"))
cp(joinpath(predictability_run_repo,"integrations/lightweight_julia"),joinpath(predictability_run_source,"integrations/lightweight_julia"))
write(joinpath(predictability_run_source,"src/data/lw_actor_ids.jl"),
    "# Frozen experimental roster.\nconst IDS="*repr(Tuple(predictability_run_roster))*"\n")
write(joinpath(predictability_run_out,"input.json"),JSON3.write(predictability_run_input))
cp(predictability_run_input_path,joinpath(predictability_run_out,"original_input.json"))
cp(@__FILE__,joinpath(predictability_run_out,"runner.jl"))
cp(joinpath(@__DIR__,"analyze.jl"),joinpath(predictability_run_out,"analyze.jl"))
const predictability_run_started=string(Dates.now(Dates.UTC))
const predictability_run_conditions=(
    source_head=predictability_repository_head(predictability_run_repo),started_utc=predictability_run_started,
    julia=string(VERSION),threads=Threads.nthreads(),requested_days=predictability_run_days,
    base_input=predictability_run_input_path,base_input_sha256=bytes2hex(sha256(read(predictability_run_input_path))),
    input_sha256=bytes2hex(sha256(read(joinpath(predictability_run_out,"input.json")))),
    actors=predictability_run_roster,config=predictability_run_input["config"],
    scene_changes=Dict(key=>(before=get(predictability_run_original["scene"],key,nothing),after=predictability_run_input["scene"][key])
        for key in ("predictability_forecast","predictability_diagnostics","camp_torches","local_lighting")),
    fixed_settings=Dict(key=>value for (key,value) in predictability_run_input["scene"] if startswith(key,"configured_") || key in
        ("post_return_idle","sleep_external_gate","collapse_cognition_gate","personal_houses","food_security_provision",
         "symbol_starter_vocabulary","symbol_requested_meeting","symbol_meeting","symbol_consensus_meeting")),
    scope="fresh four-human normal LW; no wildlife or API; existing first-day teaching, food, language, stores, houses and sleep settings retained",
    timing="native measurement includes compilation and daily checkpoints, excludes final result JSON writes; wrapper wall time includes final writes; daily performance reports its own bounds",
    observation="camp_activity uses runtime camp_inside radius; home_activity uses center radius 1.25; nighttime and predictability records stay separate")
write(joinpath(predictability_run_out,"conditions.json"),JSON3.write(predictability_run_conditions))
println(JSON3.write(predictability_run_conditions));flush(stdout)
include(joinpath(predictability_run_source,"integrations/lightweight_julia/native.jl"))
Tuple(predictability_run_roster)==IDS || error("frozen roster is not connected")
const predictability_run_timing=@timed native_main([joinpath(predictability_run_out,"run"),"--spec",
    joinpath(predictability_run_out,"input.json"),"--checkpoint-dir",joinpath(predictability_run_out,"checkpoints")])
const predictability_run_result=JSON3.read(read(joinpath(predictability_run_out,"run/result.json"),String))
const predictability_run_summary=JSON3.read(read(joinpath(predictability_run_out,"run/summary.json"),String))
@testset "normal LW predictability run completion and body ledger" begin
    @test length(predictability_run_result.daily)==predictability_run_days
    @test Int(predictability_run_result.ended_us)==predictability_run_days*predictability_run_input["clock"]["day_us"]
    @test Set(String.(keys(predictability_run_result.final_agents)))==Set(predictability_run_roster)
    for actor in predictability_run_roster
        physiology=predictability_run_result.digestion[Symbol(actor)]
        @test haskey(physiology,:macronutrients)
        @test abs(physiology.energy_residual)<1e-6
        @test physiology.macronutrients.ingested≈RDLBody.MEAL_ENERGY*physiology.eaten
        @test isfinite(physiology.macronutrients.energy)
    end
    @test all(haskey(day,:night_activity) for day in predictability_run_result.daily)
end
write(joinpath(predictability_run_out,"completed.json"),JSON3.write((
    completed=true,requested_days=predictability_run_days,completed_days=length(predictability_run_result.daily),
    started_utc=predictability_run_started,ended_utc=string(Dates.now(Dates.UTC)),
    wrapper_seconds=predictability_run_timing.time,wrapper_allocated_bytes=predictability_run_timing.bytes,
    wrapper_gc_seconds=predictability_run_timing.gctime,measurement=predictability_run_summary.measurement)))
include("analyze.jl")
PredictabilityRunAnalysis.analyze_run(predictability_run_out)
println("Completed predictability normal LW run and analysis: ",predictability_run_out);flush(stdout)
