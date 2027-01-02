# The four-house village, with no subject, time or outcome forced for comparison.
const ACORN_DAY=true
const ACORN_DETOUR_TRIAL=true
const VILLAGE_LIGHTING=true
include("stride_hooks.jl")
include("tree_day_hooks.jl")
include("house_stores.jl")
withenv("LW_VILLAGE_TRACK_FOOD"=>"1","LW_VILLAGE_NECK_STEERING"=>"1") do
    include("acorn_day.jl")
end
include("godot_gathering.jl")
include("field_trees.jl")
const PairEyes=VillageEyes
const TradeD=LW.D
include("camp_place.jl")
include("camp_neighborhood.jl")
include("tree_day.jl")
include("village_light.jl")

function walk_camera!(actor,now,images,obs,delta,heading)
    tree_day_capture!(actor,now,images,heading)
    if isdefined(Main,:home_picture!)
        check=isdefined(Main,:day_check_visibility) && day_check_visibility(now)
        home_picture!(actor,now,obs,delta,heading;panel_width=check ? size(images[1].depth,2) : nothing)
    end
end

function with_village_trial(run,source,out)
    with_gathering_cameras(source,out) do base,geometry,backend,common
        @assert base.scene.mb_navigation_mode=="goal_cues" && base.config.general_landmarks=="on" && base.config.mb_simulation=="on"
        GROUND_WIDTH[]=GROVE_FOVEA.width
        ACORN_APPROACH[]=ACORN_LOOK_AROUND[]=GroveEye.ACORN_CONTACT[]=true
        ACORN_DETOUR[]=FOOD_DETOUR[]=true
        ACORN_GOAL_REPLAY[]=false
        scene=day_tree_forms(NamedTuple(base.scene))
        world=geometry_with_stems(geometry,scene.food)
        conditions=(;common...,search_patch_goal=true,food_detour=true,acorn_detour=true,
            acorn_contact=true,reach_approach=true,goal_replay=false,look_around=true,
            fovea=GROVE_FOVEA,look_cost=GROVE_LOOK_COST,foot_width=GROUND_WIDTH[],
            foods=GroveEye.APP,local_range=GroveEye.SURFACE_RANGE,reach_lw=LW.FOOD_PICKUP_REACH,
            fixed_pickup="near_food_work: observed food in reach, pending comparison and execution",
            tree_seed=FIELD_TREE_SEED,tree_landmarks=true,stride_field=true,
            lighting="LW sun + ambient + hearth + camp torches",sun=LW.sun_state(base.clock,0).position,
            added_stems=length(world.obstacles)-length(geometry.obstacles),warmup_seconds=common.seconds)
        trunks=Dict((t.x,t.z)=>t for t in world.obstacles if get(t,:forage,false))
        scenery(out,merge(scene,(food=LW.village_food_sites(scene.food,trunks),)))
        run((;scene,base.clock,base.config),world,backend,conditions)
    end
end

function run_village(source,out)
    with_village_trial(source,out) do base,world,backend,common
        println(common)
        flush(stdout)
        for warm in (true,false)
            reset_tree_day!()
            reset_village_stride!()
            println(warm ? "Warming up" : "Measuring")
            flush(stdout)
            record=store_trial(base,world,backend,common,common.start,common.seconds)
            landmarks=tree_day_report()
            stride=village_stride_report()
            @assert sum(a[:captures] for a in values(landmarks.actors))==record.stats.frames
            @assert length(record.trial)==length(record.resolved)==common.seconds
            warm && continue
            write(joinpath(out,"village.json"),JSON3.write((;record...,landmarks,stride)))
            gaze=map(eachindex(LW.IDS)) do i
                frames=(t.gaze[i] for t in record.trial if t.gaze[i]!==nothing)
                (;actor=LW.IDS[i],pursuit=count(g->hasproperty(g,:pursuit),frames),
                    steered=count(g->hasproperty(g,:steering) && g.steering.applied,frames),
                    rechecked=count(g->hasproperty(g,:recheck),frames))
            end
            report=(;conditions=common,nut_metrics(record)...,record.goal_counts,stride,gaze,trees=landmarks.actors)
            write(joinpath(out,"summary.json"),JSON3.write(report))
            println(report.residents)
            println(stride)
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("Expected source and output directory")
    run_village(ARGS...)
end
