# Standalone opt-in. Keep the ordinary Godot cameras and the existing route
# comparison. Only the elected look at the ground gets an OpenCL exposure.
const ACORN_DAY=true
const ACORN_DETOUR_TRIAL="--detour" in ARGS || "--food-detour" in ARGS
include("house_stores.jl")
withenv("LW_VILLAGE_TRACK_FOOD"=>"0","LW_VILLAGE_NECK_STEERING"=>"0") do
    include("acorn_day.jl")
end

include("godot_gathering.jl")

function compare_nuts(source,out;fovea=false,look_around=false,reach=false,approach=false,detour=false,food_detour=false,audit=nothing,frontier_goal=false)
    fovea+look_around+reach+approach+detour+food_detour<=1 || error("Choose one comparison")
    frontier_goal && (!food_detour || audit!==nothing) && error("Frontier goal requires timed food detour")
    detour=detour || food_detour
    detour && !ACORN_DETOUR_TRIAL && error("Start with --detour or --food-detour to load the detour driver")
    reach=reach || approach || detour
    with_gathering_cameras(source,out) do base,geometry,backend,conditions
        order=food_detour ? ("nuts-warm","all-warm","nuts-1","all-1","all-2","nuts-2") :
            detour ? ("direct","detour") : approach ? ("natural","goal","follow") :
            reach ? ("shift-warm","fruit-warm","shift","fruit") :
            look_around ? ("center-warm","shift-warm","center-1","shift-1","shift-2","center-2") :
            fovea ? ("detail-warm","center-warm","detail-1","center-1","center-2","detail-2") :
            ("detail-warm","standard","detail")
        (fovea || look_around || reach) && (conditions=(;conditions...,fovea=GROVE_FOVEA,order))
        (look_around || reach) && (conditions=(;conditions...,look_cost=GROVE_LOOK_COST))
        reach && (conditions=(;conditions...,look_around=true,reach_lw=LW.FOOD_PICKUP_REACH,
            fixed_pickup="near_food_work: selected food only; shift=site, other=observed nut"))
        approach && (conditions=(;conditions...,probe=ACORN_GOAL_CASE,
            arms="natural: observed parent; goal: test food parent; follow: test food parent + reach and gaze",
            fixed_goal="goal and follow only: while the observed nut remains in view, until pickup"))
        detour && (conditions=(;conditions...,goal_replay=false,reach_approach=true,
            arms="direct: existing return; detour: compare an observed pickup under the same parent"))
        food_detour && (conditions=(;conditions...,
            arms="nuts: return detours to observed nuts; all: all observed hand-gathered foods",
            foods=GroveEye.APP,local_range=GroveEye.SURFACE_RANGE,
            fixed_pickup="near_food_work: observed nut or patch in reach, pending comparison and execution",
            warmup_seconds=VILLAGE_SECONDS))
        if frontier_goal
            order=("before-warm","after-warm","before-1","after-1","after-2","before-2")
            conditions=(;conditions...,order,food_detour=true,
                arms="All foods, four residents. Before: ordinary search. After: hold the selected unknown patch.")
        elseif audit!==nothing
            @assert food_detour
            order=("nuts-1","all-1")
            conditions=(;conditions...,order,warmup_seconds=0,trace_resident=audit.resident)
        end
        println(conditions)
        flush(stdout)
        scenery(out,base.scene)
        metrics=NamedTuple[]
        for label in order
            GroveEye.ACORN_CONTACT[]=detour || approach || startswith(label,"fruit")
            ACORN_APPROACH[]=detour || (approach && label!="goal")
            ACORN_DETOUR[]=food_detour || (detour && label=="detour")
            FOOD_DETOUR[]=food_detour && (frontier_goal || startswith(label,"all-"))
            ACORN_GOAL_REPLAY[]=approach && label!="natural"
            ACORN_LOOK_AROUND[]=reach || startswith(label,"shift")
            GROUND_WIDTH[]=reach || look_around || startswith(label,"center") ? GROVE_FOVEA.width :
                label=="standard" ? NUT_TRIAL.standard : NUT_TRIAL.detail
            cfg=(;conditions...,foot_width=GROUND_WIDTH[])
            look_around && (cfg=(;cfg...,look_around=ACORN_LOOK_AROUND[]))
            reach && (cfg=(;cfg...,acorn_contact=GroveEye.ACORN_CONTACT[]))
            detour && (cfg=(;cfg...,acorn_detour=ACORN_DETOUR[]))
            food_detour && (cfg=(;cfg...,food_detour=FOOD_DETOUR[]))
            frontier_goal && (cfg=(;cfg...,search_patch_goal=startswith(label,"after-")))
            approach && (cfg=(;cfg...,reach_approach=ACORN_APPROACH[],goal_replay=ACORN_GOAL_REPLAY[]))
            println("Starting ",label)
            flush(stdout)
            record=store_trial(base,geometry,backend,cfg,conditions.start,VILLAGE_SECONDS)
            endswith(label,"-warm") && continue
            write(joinpath(out,label*".json"),JSON3.write(record))
            audit===nothing || audit.save(out,label)
            row=(;label,nut_metrics(record)...)
            frontier_goal && (row=(;row...,search_patch_goal=cfg.search_patch_goal,record.goal_counts))
            push!(metrics,row)
            println(row)
            flush(stdout)
        end
        name=frontier_goal ? "frontier-goal" : food_detour ? "food-detour" : detour ? "acorn-detour" : approach ? "acorn-approach" : reach ? "acorn-reach" : look_around ? "acorn-look-around" : fovea ? "acorn-fovea" : "acorn-rho"
        write(joinpath(out,name*".json"),JSON3.write((;conditions,metrics)))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    frontier_goal=length(ARGS)==4 && ARGS[3:4]==["--food-detour","--frontier-goal"]
    @assert frontier_goal || length(ARGS)==2 || (length(ARGS)==3 && ARGS[3] in ("--fovea","--look-around","--reach","--approach","--detour","--food-detour"))
    mode=length(ARGS)>=3 ? ARGS[3] : ""
    compare_nuts(ARGS[1],ARGS[2];fovea=mode=="--fovea",look_around=mode=="--look-around",reach=mode=="--reach",
        approach=mode=="--approach",detour=mode=="--detour",food_detour=mode=="--food-detour",frontier_goal)
end
