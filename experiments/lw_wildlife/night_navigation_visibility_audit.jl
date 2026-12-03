# Read-only sensory/candidate diagnostic, not an assertion that the observed
# bypass should remain. Does not run a day, choose actions, or modify live saves.
using JSON3
include("../../src/lw/LW.jl")

function night_navigation_visibility_audit()
    world=LW.world(true);empty!(world.obstacles)
    actor=first(LW.IDS);world.positions[actor]=(0.,0.)
    headings=Dict(id=>0. for id in LW.IDS)
    now=11_520_000_000;source="ob:$now:$actor"
    wear=LW.GroundWear(17_280_000_000)
    object(x,z;light=0.)=(x=Float64(x),z=Float64(z),radius=.5,height=2.,color="red",light_source=light)
    scenes=[("single_rock_at_8",[object(0,8)]),
        ("gap_between_rocks_at_8",[object(-4,8cosd(30)),object(4,8cosd(30))]),
        ("emitter_at_20",[object(0,20;light=1.)])]
    rows=Any[]
    for (name,objects) in scenes, illumination in (1.,0.)
        landmarks=LW.landmark_fan(objects,(0.,0.),0.,source;all_colors=true,night=illumination==0.,illumination)
        skyline=LW.skyline_fan(objects,(0.,0.),0.,source;subrays=true,illumination)
        ground=LW.ground_appearance(world,actor,headings,wear,now;illumination)
        # Match the actual day.jl call, including the shared ambient light.
        obstacles=LW.lateral_obstacles(objects,(0.,0.),0.,source;illumination)
        structures=LW.rho_map(ground,obstacles,"coarse";boxes=true)
        movement=LW.movement_observation(world,actor,headings,NamedTuple[],Int[];illumination)
        pool=LW.observed_cues(landmarks,skyline,structures,movement,nothing,source;level=2)
        candidates=LW.cue_candidates!(LW.cue_stats(),pool,movement,2.,1.)
        openings=LW.rho_opening_candidates(structures,movement)
        push!(rows,(scene=name,illumination=illumination,
            shape_features=length(landmarks["features"]),skyline_features=length(skyline["features"]),
            lights=length(landmarks["lights"]),ground_sampled=count(c->c["status"]=="sampled",ground["cells"]),
            obstacle_hits=obstacles["items"],obstacle_samples=obstacles["samples"],
            obstacle_coverage=obstacles["coverage"],obstacle_sampled_range=obstacles["sampled_range"],
            obstacle_outside_observation=obstacles["outside_observation"],structure_kinds=[g["kind"] for g in structures["groups"]],
            cues=pool.items,candidate_actions=[(method=c["method"],action=c["action"]) for c in candidates],
            openings=openings))
    end
    clock=(day_us=17_280_000_000,phase_boundaries_us=(60_000_000,8_640_000_000,11_520_000_000,17_280_000_000))
    (scope="Local sensory/candidate audit of current code; no simulation-day rerun",
     ambient_vision=LW.AmbientVision.RULE,rows=rows,
     night_orientation=LW.sky_sample(actor,source,now,0.,clock))
end

report=night_navigation_visibility_audit()
if !isempty(ARGS)
    isfile(ARGS[1]) && error("fresh evidence file required")
    open(io->JSON3.pretty(io,report),ARGS[1],"w")
end
println(JSON3.write((rows=[(scene=r.scene,light=r.illumination,shape=r.shape_features,sky=r.skyline_features,
    lights=r.lights,ground=r.ground_sampled,obstacle_hits=length(r.obstacle_hits),
    candidates=r.candidate_actions,openings=length(r.openings)) for r in report.rows],
    night_orientation=report.night_orientation)))
