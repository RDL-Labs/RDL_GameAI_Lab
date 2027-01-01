# Passively observe the first lap of LW's existing first-day home observation.
# The camera and the action diary write to separate records.
const WALK_ACTIONS=Dict{String,Dict{String,Int}}()
function walk_actions!(sec,plans)
    for (actor,plan) in plans
        actions=get!(Dict{String,Int},WALK_ACTIONS,actor)
        key=get(plan,"method","other")*"/"*plan["action"]
        actions[key]=get(actions,key,0)+1
    end
    if sec%240==0
        println("First-day walk, completed seconds ",sec)
        flush(stdout)
    end
end

include("run.jl")
const PairEyes=VillageEyes
const TradeD=LW.D
include("camp_place.jl")
include("camp_neighborhood.jl")

# Four 240 s legs in configured_observation_plan. This stops the recorder,
# not the day clock or any resident's current choice.
const WALK_SECONDS=4*240
const WALK_OWNERS=Dict{String,NamedTuple}()
const WALK_HEADINGS=Dict{String,Float64}()

function walk_learn!(learner,now,images,flame,right,forward,turn)
    learner.count[]+=1
    place_neighborhood!(learner.neighborhood,images,learner.count[],right,forward,turn)
    frame=place_learning_frame!(learner,now,flame,right,forward,turn)
    isnothing(frame) && return
    place_surfaces!(learner.groups,images,frame.rotation,frame.origin)
    learner.used[]+=1
end

function walk_camera!(actor,now,images,obs,delta,heading)
    learner=get!(WALK_OWNERS,actor) do
        (;place_learner()...,neighborhood=place_neighborhood(),groups=PlaceMoments(),count=Ref(0),used=Ref(0))
    end
    # Camera adapter only. Convert the actual displacement between views
    # to an egocentric receipt before the observer processes it.
    before=get(WALK_HEADINGS,actor,heading)
    sn,cs=sincosd(before)
    dx,dz=delta
    walk_learn!(learner,now,images,PairEyes.camp(obs),dx*cs-dz*sn,dx*sn+dz*cs,mod(heading-before+180,360)-180)
    WALK_HEADINGS[actor]=heading
end

function walk_record(actor)
    learner=WALK_OWNERS[actor]
    patches=place_patches(learner.groups)
    surfaces=[(rgb=rgb,right=real(p),forward=imag(p),height=h) for (rgb,(p,h)) in sort!(collect(patches);by=first)]
    actual=filter(r->r.a==actor,PairEyes.SAMPLES)
    @assert learner.count[]==length(actual)
    @assert count(r->r.flame,actual)==learner.motion["anchors"]
    @assert learner.used[]==count(r->!isnothing(learner.first_us[]) && r.sec*1_000_000>=learner.first_us[],actual)
    @assert (learner.used[]>0 || isempty(surfaces))
    neighborhood=place_cell_rows(learner.neighborhood)
    # Restrict the labelled experience to the first-day walk. Do not admit
    # an excursion just because it occurred during the same day.
    @assert sum(n for (k,n) in WALK_ACTIONS[actor] if startswith(k,"configured_observation/"))==learner.count[]
    (;actor,views=learner.count[],flames=learner.motion["anchors"],first_us=learner.first_us[],
      associated=learner.used[],actions=WALK_ACTIONS[actor],surfaces,neighborhood)
end

function walk_day(input,geometry_file,mesh_file,out)
    source_sha=bytes2hex(open(sha256,input))
    geometry_sha=bytes2hex(open(sha256,geometry_file))
    mesh_sha=bytes2hex(open(sha256,mesh_file))
    @assert split(read(mesh_file*".geometry",String))==[geometry_sha,mesh_sha]
    geometry=JSON3.read(read(geometry_file))
    PairEyes.MESH[]=RGBDCamera.load_mesh(mesh_file)
    mkpath(out)
    for start in ("input","doors")
        empty!(WALK_OWNERS);empty!(WALK_HEADINGS);empty!(WALK_ACTIONS)
        base=JSON3.read(read(input))
        # 暫定固定。取引前の観測を得るため、この局所実行だけ元入力の
        # home_observation=off を on にする。既存の初日研修が各自の出発点・
        # 姿勢・身体状態から移動と見回しを指定。選択数と観測結果は walk-*.json。
        # 生活中の自発的な散策を記録できれば、この上書きを外す。
        config=merge(NamedTuple(base.config),(home_observation="on",))
        @assert !base.scene.configured_camp_guide && !base.scene.configured_camp_landmark
        println((;start,actors=LW.IDS,seconds=WALK_SECONDS,seed=VILLAGE_SEED,config.home_observation,
            camera="ordinary RGB-D, CPU, current rho",previsit=false,teleport=false,guide=false,
            landmarks=false,house_lesson="A only, not recorded",trade=false,deer=false,
            neighborhood="all first-day walk images, relative to first view",reach=PairEyes.PANEL.far,optics=PLACE_OPTICS))
        flush(stdout)
        run_camera((;base.scene,base.clock,config),geometry,true,WALK_SECONDS;start)
        residents=map(walk_record,LW.IDS)
        for resident in residents
            println((;start,resident.actor,resident.views,resident.flames,resident.first_us,
                     resident.associated,colors=length(resident.surfaces),cells=length(resident.neighborhood),resident.actions))
        end
        write(joinpath(out,"walk-"*start*".json"),JSON3.write((;start,source_sha,geometry_sha,mesh_sha,
            seed=VILLAGE_SEED,seconds=WALK_SECONDS,residents)))
        flush(stdout)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    walk_day(ARGS...)
end
