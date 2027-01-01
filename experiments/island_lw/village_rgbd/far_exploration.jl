# A wider real district, same four-house camera, acorn lesson and steering.
# Only this entry point opts into the trial. Place recall is a passive probe.
const ACORN_DAY=true
include("run.jl")
include("gpu.jl")
include("acorn_day.jl")
const PairEyes=VillageEyes
const TradeD=LW.D
include("camp_place.jl")
include("camp_neighborhood.jl")
include("far_field.jl")

const FIELD_OWNERS=Dict{String,NamedTuple}()
const FIELD_HEADINGS=Dict{String,Float64}()
const FIELD_LOG=NamedTuple[]

function reset_places!(walk)
    empty!(FIELD_OWNERS)
    empty!(FIELD_HEADINGS)
    empty!(FIELD_LOG)
    for resident in walk.residents
        # The earlier doorway walk never perceived a flame. Do not carry a
        # heading, a location, or a simulated hearth from that experiment.
        @assert resident.flames==0 && isempty(resident.surfaces)
        FIELD_OWNERS[resident.actor]=place_owner((memory=nothing,neighborhood=place_layout(resident.neighborhood)))
    end
end

function walk_camera!(actor,now,images,obs,delta,heading)
    isdefined(Main,:tree_day_capture!) && tree_day_capture!(actor,now,images,heading)
    observer=FIELD_OWNERS[actor]
    before=get(FIELD_HEADINGS,actor,heading)
    FIELD_HEADINGS[actor]=heading
    sn,cs=sincosd(before)
    dx,dz=delta
    place_move!(observer,now,dx*cs-dz*sn,dx*sn+dz*cs,heading-before)
    seen=place_picture!(observer,PairEyes.camp(obs),images).record
    local_support=seen.area===nothing ? 0. : seen.area.familiarity*seen.area.certainty
    push!(FIELD_LOG,(;actor,sec=now÷1_000_000,seen.state,seen.distance,seen.flame,
                     local_support,relations=seen.area===nothing ? 0 : seen.area.relations))
end

function check_trial(input,geometry,walk,backend,seconds,out,label)
    reset_places!(walk)
    isdefined(Main,:reset_tree_day!) && reset_tree_day!()
    home=Tuple(input.scene.home)
    sites=filter(s->s.stock>0,input.scene.food)
    food_distance=minimum(site->field_radius((site.x,site.z),home),sites)
    println((;label,seconds,sites=length(sites),stock=sum(site->site.stock,sites),food_distance))
    flush(stdout)
    run=run_camera(input,geometry,true,seconds;backend)
    @assert length(FIELD_LOG)==run.stats.frames==length(VillageEyes.SAMPLES)
    @assert all(zip(FIELD_LOG,VillageEyes.SAMPLES)) do (row,sample)
        row.actor==sample.a && row.sec==sample.sec
    end
    isempty(label) && return
    sample=run.sample
    paths=Dict(id=>outing[].people[id].path for id in LW.IDS)
    @assert all(path->all(p->LW.district_cell(input.scene.landscape,p[2:3])>0,path),values(paths))
    for p in sample.people
        println((;p.actor,p.maximum_lw,picks=length(p.pickups),returns=count(t->t.arrival!==nothing,p.trips),
                 trips=length(p.trips),p.unloaded))
    end
    record=(;label,run.stats,paths,places=FIELD_LOG,sample.people,
        sample.trial,sample.resolved,sample.storage,sample.approaches,sample.acorn)
    if isdefined(Main,:tree_day_report)
        record=(;record...,landmarks=tree_day_report(),cognition=get(sample,:cognition,nothing))
    end
    write(joinpath(out,label*".json"),JSON3.write(record))
    flush(stdout)
end

function far_experiment(source,geometry_file,mesh_file,out;seconds=FIELD_SECONDS,cpu=false,outer_only=false,
                        tree_day=false)
    ispath(out) && error("Use a fresh experiment directory")
    base=JSON3.read(read(source))
    walk=JSON3.read(read(joinpath(@__DIR__,"walk-doors.json")))
    digest(file)=bytes2hex(open(sha256,file))
    @assert walk.source_sha==digest(source) && walk.mesh_sha==digest(mesh_file) &&
        walk.geometry_sha==digest(geometry_file) && walk.seed==VILLAGE_SEED
    @assert 0<seconds<=base.clock.day_us÷1_000_000
    @assert !base.scene.configured_camp_guide && !base.scene.configured_camp_landmark
    geometry=JSON3.read(read(geometry_file))
    mkpath(out)
    println((;seed=VILLAGE_SEED,actors=LW.IDS,seconds,side=FIELD_SIDE,start="doors",
        saved_walk="personal scene MB only, diagnostic",training="acorn demo+practice, A house",
        agent=isdefined(Main,:tree_day_report) ? "RGB-D + tree scenes" : "original RGB-D steering",
        deer=false,trade=false,home_observation=base.config.home_observation,
        limits=outer_only ? base.scene.landscape.extent : (0.,FIELD_MIN_FOOD),outer_only,camera=VillageEyes.PANEL))
    flush(stdout)
    scene=wide_district(base.scene)
    if tree_day
        @assert !outer_only && base.scene.mb_navigation_mode=="goal_cues" && base.config.general_landmarks=="on"
        scene=day_tree_forms(scene)
    end
    mesh_path=joinpath(out,"mesh.bin")
    field=field_mesh(scene,base.scene.landscape,geometry,mesh_file,mesh_path)
    VillageEyes.MESH[]=field.mesh
    masked=depleted_nearby(scene,base.scene.landscape;outer_only)
    LW.validate_district(masked,false,1,0)
    camp_radius=maximum(h->field_radius((h.x,h.z),Tuple(scene.home))+h.radius,
        LW.personal_houses(LW.island_village(merge(scene,(village_geometry=geometry,)),"four_houses"),LW.IDS))
    world=(;old_extent=base.scene.landscape.extent,scene.home,scene.landscape.extent,scene.landscape.cell,
        scene.landscape.n,scene.landscape.surface,camp_radius,geometry.layout,field.added,field.old_missing,
        obstacles=[(;o.x,o.z,o.radius,o.kind) for o in scene.obstacles if o.world_id!=0],
        sites=[(;f.x,f.z,f.appearance,f.stock,far=masked.food[i].stock) for (i,f) in enumerate(scene.food)],
        walk.source_sha,walk.mesh_sha,walk.geometry_sha,field_sha=digest(mesh_path),seconds,
        min_food=FIELD_MIN_FOOD,near=LW.CAMP_TRADE_NEAR,seed=VILLAGE_SEED,outer_only)
    write(joinpath(out,"world.json"),JSON3.write(world))
    println((;world.extent,world.camp_radius,field.added,field.old_missing,sites=length(scene.food)))
    flush(stdout)
    backend=cpu ? nothing : VillageGPU.Renderer(field.mesh)
    try
        println(cpu ? "CPU" : backend.device)
        cases=tree_day ? (("",masked),("far",masked)) :
            outer_only ? (("",scene),("outer",masked)) : (("",scene),("ordinary",scene),("far",masked))
        for (label,setting) in cases
            # The first, short trial compiles from fresh state. No learned
            # map, RNG, position, depletion, or experience crosses trials.
            check_trial((;scene=setting,base.clock,base.config),geometry,walk,backend,
                        isempty(label) ? min(seconds,VILLAGE_SECONDS) : seconds,out,label)
        end
    finally
        VillageEyes.BACKEND[]=nothing
        cpu || close(backend)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    args=filter(!startswith("--"),ARGS)
    far_experiment(args[1:4]...;seconds=length(args)>=5 ? parse(Int,args[5]) : FIELD_SECONDS,
        cpu="--cpu" in ARGS,outer_only="--outer-only" in ARGS)
end
