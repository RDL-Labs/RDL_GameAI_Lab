# Isolated observation cost, not a simulation-day speed or behaviour comparison.
# Usage: julia --project=. local_lighting_observation_benchmark.jl INPUT OUTPUT [REPETITIONS]
using JSON3, SHA
include("../../src/lw/LW.jl")

function lighting_observation_batch!(context,lighting,ambient,repetitions)
    obstacle_hits=0;ground_cells=0;shapes=0;sky_features=0;beacons=0
    now=ambient==1. ? 0 : context.night_us
    source="ob:$now:$(context.actor)"
    for _ in 1:repetitions, frame in context.frames
        context.world.positions[context.actor]=frame.position
        context.headings[context.actor]=frame.yaw
        obstacles=LW.lateral_obstacles(context.obstacles,frame.position,frame.yaw,source;illumination=ambient,lighting)
        ground=LW.ground_appearance(context.world,context.actor,context.headings,context.wear,now;
            dry=context.dry,illumination=ambient,lighting)
        landmarks=LW.landmark_fan(context.landmark_objects,frame.position,frame.yaw,source;
            night=ambient==0.,all_colors=true,illumination=ambient,lighting)
        skyline=LW.skyline_fan(context.skyline_objects,frame.position,frame.yaw,source;
            subrays=true,illumination=ambient,lighting)
        obstacle_hits+=length(obstacles["items"])
        ground_cells+=count(row->row["status"]=="sampled",ground["cells"])
        shapes+=length(landmarks["features"])
        sky_features+=length(skyline["features"])
        beacons+=length(landmarks["lights"])
    end
    (obstacle_hits=obstacle_hits,ground_cells=ground_cells,shape_features=shapes,
        sky_features=sky_features,beacons=beacons)
end

function lighting_benchmark_context(input)
    scene=input.scene
    owners=get(scene,:experimental_actor_ids,LW.IDS)
    houses=LW.personal_houses(scene,owners)
    torch_objects=LW.camp_torches(scene,houses)
    visual_objects=vcat(collect(scene.obstacles),collect(get(scene,:visual_landmarks,Any[])),
        LW.food_facility_visuals(LW.food_facilities(scene)),LW.personal_house_visuals(houses),torch_objects)
    lighting=LW.prepare_local_lighting(visual_objects;settings=get(scene,:local_lighting_settings,(;)))
    lighting===nothing && error("benchmark input needs a light source")
    world=LW.world(true);actor=first(LW.IDS)
    world.obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in scene.obstacles]
    low_setting=get(input.config,:low_obstacles,false)
    if low_setting===true || low_setting=="on"
        append!(world.obstacles,[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in get(scene,:low_obstacles,Any[])])
    end
    day_us=Int(input.clock.day_us)
    wear=LW.GroundWear(day_us)
    LW.place_roads!(wear,get(scene,:artificial_roads,Any[]))
    frames=isempty(houses) ? [(owner="camp",position=Tuple(Float64.(scene.home)),yaw=yaw) for yaw in (0.,90.)] :
        [(owner=String(h.owner),position=Tuple(Float64.(h.rest_position)),yaw=yaw) for h in houses for yaw in (0.,90.)]
    land=get(scene,:landscape,nothing)
    dry=point->land===nothing || LW.landscape_material(land,point)!="water"
    context=(world=world,actor=actor,headings=Dict(actor=>0.),wear=wear,dry=dry,frames=frames,
        obstacles=scene.obstacles,landmark_objects=LW.prepare_landmark_objects(visual_objects),
        skyline_objects=LW.prepare_skyline_objects(visual_objects),night_us=Int(input.clock.phase_boundaries_us[3]))
    (context=context,lighting=lighting,objects=length(visual_objects),houses=length(houses),torches=length(torch_objects))
end

function lighting_observation_benchmark(input_path,output_path;repetitions=20)
    ispath(output_path) && error("fresh benchmark output required")
    1<=repetitions<=1000 || error("repetitions outside 1..1000")
    input_bytes=read(input_path)
    input=JSON3.read(String(copy(input_bytes)))
    prepared=lighting_benchmark_context(input)
    context=prepared.context;lighting=prepared.lighting
    # Compile each ON/OFF and day/night path before measuring. Static geometry
    # preparation, input parsing and output writing remain outside the samples.
    for ambient in (1.,0.), active_field in (nothing,lighting)
        lighting_observation_batch!(context,active_field,ambient,2)
    end
    measurements=Any[]
    for round_index in 1:3
        # Reverse both daylight order and ON/OFF order on the middle round.
        phases=isodd(round_index) ? (("day",1.),("night",0.)) : (("night",0.),("day",1.))
        modes=isodd(round_index) ? (("off",nothing),("on",lighting)) : (("on",lighting),("off",nothing))
        for (phase,ambient) in phases, (mode,active_field) in modes
            GC.gc()
            measured=@timed lighting_observation_batch!(context,active_field,ambient,repetitions)
            push!(measurements,(round=round_index,phase=phase,mode=mode,seconds=measured.time,
                allocated_bytes=measured.bytes,gc_seconds=measured.gctime,
                frame_count=length(context.frames)*repetitions,checksum=measured.value))
        end
    end
    summaries=Any[]
    for phase in ("day","night"), mode in ("off","on")
        rows=filter(row->row.phase==phase && row.mode==mode,measurements)
        seconds=sort([row.seconds for row in rows])
        allocations=sort([row.allocated_bytes for row in rows])
        push!(summaries,(phase=phase,mode=mode,median_seconds=seconds[2],min_seconds=first(seconds),
            max_seconds=last(seconds),median_allocated_bytes=allocations[2],
            frame_count=length(context.frames)*repetitions,
            milliseconds_per_frame=1000seconds[2]/(length(context.frames)*repetitions)))
    end
    report=(scope="Fixed home-position observation batch; not full LW runtime or behaviour comparison",
        julia_version=string(VERSION),threads=Threads.nthreads(),input=abspath(input_path),input_sha256=bytes2hex(sha256(input_bytes)),
        repetitions=repetitions,warmup_repetitions=2,rounds=3,gc_before_each_sample=true,
        includes=["lateral_obstacles","ground_appearance","landmark_fan","skyline_fan(subrays=true)"],
        excludes=["input/field preparation","candidate selection","memory/learning","body/world updates","serialization"],
        ground_state="Fresh wear with authored roads; no checkpoint wear history",
        world_objects=prepared.objects,light_sources=length(lighting.emitters),light_occluders=length(lighting.occluders),
        houses=prepared.houses,added_torches=prepared.torches,frames=context.frames,
        measurements=measurements,summaries=summaries)
    open(io->JSON3.pretty(io,report),output_path,"w")
    println(JSON3.write((output=abspath(output_path),summaries=summaries)))
    report
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (2,3) || error("usage: local_lighting_observation_benchmark.jl INPUT OUTPUT [REPETITIONS]")
    lighting_observation_benchmark(ARGS[1],ARGS[2];repetitions=length(ARGS)==3 ? parse(Int,ARGS[3]) : 20)
end
