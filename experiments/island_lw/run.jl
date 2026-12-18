using JSON3
# Match the ordinary four-person tests, without changing the default roster.
const trial_root=mktempdir(;prefix="island-lw-")
cp(normpath(joinpath(@__DIR__,"../../src")),joinpath(trial_root,"src"))
write(joinpath(trial_root,"src/data/lw_actor_ids.jl"),
    "const IDS=(\"npc_a\",\"npc_b\",\"npc_c\",\"npc_d\")\n")
include(joinpath(trial_root,"src/lw/LW.jl"))

function island_trial()
    output=abspath(ARGS[1])
    ispath(output) && error("choose a fresh output directory")
    days=length(ARGS)>1 ? parse(Int,ARGS[2]) : 1
    mkpath(output)
    config=(days=days,seed=20261007,learning="full",food="renewable",hazards="off",
        ground="patches",ground_perception="on",ground_continuity="on",ground_wear="on",
        continuous_descent="on",rho_profile="home-distance",running="on",general_landmarks="on",
        mb_simulation="on",mb_sleep="on",mb_chunks="on",general_sleep="review",
        food_body="on",body_purpose="on",digestion="ordinary",stores="personal")
    generated=@timed LW.island_settlement()
    trial_json=JSON3.write((scene=generated.value,clock=LW.native_clock(),config=config))
    write(joinpath(output,"input.json"),trial_json)
    input=JSON3.read(trial_json)
    println("island ",input.scene.landscape.origin," + local home ",input.scene.home,
        " sites=",length(input.scene.food)," people=",LW.IDS," config=",config)
    println("No course, forced daily delivery, wildlife or trade. Default sleep and collapse gates.")
    flush(stdout)
    trial=@timed LW.run_integrated(input;checkpoint_dir=joinpath(output,"states"))
    simulation,summary=trial.value
    evidence=(elapsed_s=trial.time,setup_s=generated.time,gc_s=trial.gctime,bytes=trial.bytes,
        days=length(simulation["daily"]),actions=simulation["counts"],food=summary["food"],
        by_kind=Dict(k=>summary["food_resources"][k] for k in ("initial","added","consumed","processed_inputs")),
        people=Dict(id=>(position=summary["agents"][id]["position"],
            distance=summary["agents"][id]["distance"],operations=summary["agents"][id]["operations"],
            max_radius=simulation["final_agents"][id]["max_radius_observer_only"]) for id in LW.IDS))
    write(joinpath(output,"evidence.json"),JSON3.write(evidence))
    println(JSON3.write(evidence))
end

island_trial()
