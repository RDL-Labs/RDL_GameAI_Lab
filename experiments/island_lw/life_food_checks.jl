# Untimed replay: capture exactly the inputs of the day 393 food observation,
# before any fishing or social annotations. Run only with trusted saves.
include("life_probe_copy.jl")
load_life_probe("fishing_enabled && foreach(a->fishing_observation!",
    """Main.check_food_frame(tick_time.local_us, thinking_ids, w.positions, yaw, food, stock,
        high, daily_delivery_enabled, mb_maps, visual_illumination, local_lighting, food_points, moves)""")
include("life_view_checks.jl")

# Frozen f6118829 full scan, isolated here as a reference for this experiment.
function full_food(origin,heading,food,stock,visual_obstacles,known_food_sites,illumination,lighting,_)
    s,c=sincos(deg2rad(heading));visible=Any[];empty_sites=Int[]
    ambient_food_range=12*LW.AmbientVision.range_factor(:human,illumination)
    for (j,f) in enumerate(food)
        fishing=get(f,:acquisition,"pickup")=="fishing"
        dx,dz=f.x-origin[1],f.z-origin[2];forward,right=dx*s+dz*c,dx*c-dz*s
        distance=hypot(forward,right)
        food_visual_range=lighting===nothing || distance<=ambient_food_range ? ambient_food_range :
            LW.local_visual_range(lighting,(f.x,f.z),illumination,12.)
        # Confirm absence only within both the close inspection radius and the
        # current visual range. An unseen known site is unknown, not empty.
        if !fishing && stock[j]==0 && j-1 in known_food_sites && distance<=min(1.25,food_visual_range) && forward>=0 && !any(o->LW.segment_hit(origin,(Float64(f.x),Float64(f.z)),o,0.),visual_obstacles)
            push!(empty_sites,j-1)
        end
        if (fishing || stock[j]>0) && distance<=food_visual_range && forward>=0 && !any(o->LW.segment_hit(origin,(Float64(f.x),Float64(f.z)),o,0.),visual_obstacles)
            push!(visible,LW.D("ref"=>j-1,"forward"=>forward,"right"=>right,"distance"=>distance,
                "appearance"=>hasproperty(f,:appearance) ? f.appearance : "brown_capped_ovoid","condition"=>get(f,:condition,0)))
            fishing && (last(visible)["acquisition"]="fishing")
        end
    end
    coverage=length(visible)>5 ? "partial" : "complete"
    sort!(visible,by=v->(v["distance"],v["ref"]));resize!(visible,min(5,length(visible)))
    visible,empty_sites,coverage
end

const food_frames=Tuple[]
function check_food_frame(us,ids,positions,yaw,food,stock,high,daily,maps,light,lighting,points,moves)
    us<WARM_SECONDS*1_000_000 && return
    @assert points!==nothing && points==LW.prepare_food_points(food)
    for a in ids
        known=daily ? copy(maps[a]["daily_plan"]["known_sites"]) : ()
        args=(positions[a],yaw[a],copy(food),copy(stock),high,known,light,lighting,points)
        m=moves[a]
        expected=full_food(args...)
        @test isequal(expected,(m["visible"],m["empty_food_sites"],m["food_coverage"]))
        @test isequal(expected,LW.visible_food_sites(args...))
        push!(food_frames,args)
    end
end

function time_food(observe,frames)
    sum(length(first(observe(args...))) for args in frames)
end

function check_food_replay(dir)
    replay_views(dir,food_frames)
    frames=food_frames
    sites=sum(length(args[3]) for args in frames)
    nearby=sum(frames) do args
        origin,_,_,_,_,_,light,lighting,points=args
        radius=LW.FOOD_VISUAL_RANGE*(lighting===nothing ? LW.AmbientVision.range_factor(:human,light) : 1.)
        count(p->hypot(p[1]-origin[1],p[2]-origin[2])<=radius,points)
    end
    println(JSON3.write((;views=length(frames),sites,nearby)))
    # The original tick timings are separate. Measure just the two food loops
    # on the captured frames, without simulation, file I/O or validation.
    n=time_food(full_food,frames)
    @test n==time_food(LW.visible_food_sites,frames)
    for observe in (full_food,LW.visible_food_sites,LW.visible_food_sites,full_food)
        GC.gc()
        t=@timed time_food(observe,frames)
        @test t.value==n
        println(JSON3.write((;circle=observe!==full_food,visible=n,t.time,t.bytes,t.gctime)))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_food_checks.jl CONTINUATION_DIR BENCHMARK_DIR")
    @testset "Day 393 / recorded actions, physical state and loop RNGs" check_view_runs(ARGS[2])
    @testset "Day 393 / visible food, coverage and empty sites" check_food_replay(ARGS[1])
end
