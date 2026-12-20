# Offline diagnostics, separate from the timed runs. Use only trusted saves.
include("life_probe_copy.jl")
load_life_probe("configured_camp_landmark && configured_camp_landmark_observe!",
    """Main.compare_landmark_frame(tick_time.local_us, current_landmarks, landmark_objects,
        w.positions[a], yaw[a], phase=="night", visual_illumination, local_lighting,
        general_landmarks, get(rho_baselines,a,"coarse"), landmarks[a], camp_view, shared_shapes[a])""")
include("life_view_checks.jl")

const frames=NamedTuple[]

function compare_landmark_frame(us,objects,camp_objects,position,yaw,night,illumination,
                                lighting,all_colors,rho,view,camp,shapes)
    us<WARM_SECONDS*1_000_000 && return
    # In this fixture the two views use the identical scene. Bypass the
    # circle filter for a reference, retaining even the most distant shapes.
    @assert objects===camp_objects
    full=[(i,LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius))
        for (i,o) in enumerate(objects) if o.height>=1]
    @test isequal(view,LW.landmark_fan(objects,position,yaw,view["source"];
        night,illumination,lighting,all_colors,rho,shapes=full))
    @test isequal(camp,LW.configured_camp_landmark_view(camp_objects,position,yaw;
        night,lighting,shapes=full))
    push!(frames,(objects=length(objects),tall=length(full),nearby=length(shapes),
        features=length(view["features"]),lights=length(view["lights"]),fire=camp!==nothing))
end

function check_landmark_replay(dir)
    replay_views(dir,frames)
    rays=length(-90:15:90)
    total(key)=sum(f->f[key],frames)
    println(JSON3.write((;views=length(frames),objects=total(:objects),tall=total(:tall),
        nearby=total(:nearby),rays_before=rays*total(:objects),rays_after=rays*total(:nearby),
        features=total(:features),lights=total(:lights),fire=total(:fire))))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_landmark_checks.jl CONTINUATION_DIR BENCHMARK_DIR")
    @testset "Day 393 / recorded actions, physical state and loop RNGs" check_view_runs(ARGS[2])
    @testset "Day 393 / circle vs full landmark observations" check_landmark_replay(ARGS[1])
end
