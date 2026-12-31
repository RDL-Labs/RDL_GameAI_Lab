using JSON3, SHA
include("../peer_passage/trust_outings.jl")

const VILLAGE_OUTPUT=normpath(joinpath(@__DIR__,"../../../outputs/village-obstacles"))
const VILLAGE_SEED=20261009
const VILLAGE_MODE=:learned
const VILLAGE_SECONDS=600

# Passive diagnostics. Recast the original occluders at the SAME new poses,
# with the same light, stock and field of view. Neither view changes the RNG.
function geometry_observer(scene,records,legacy)
    original=LW.moving_world(scene).obstacles
    indices=Dict{Tuple{Int,String},Int}()
    function observe(sec,w,yaw,high,food,stock,moves,views,homes,ground,illumination,lighting,skyline)
        for actor in LW.IDS
            haskey(moves,actor) || continue
            p=w.positions[actor]
            heading=yaw[actor]
            move=moves[actor]
            probes=map(enumerate(LW.ANGLES)) do (i,angle)
                s,c=sincos(deg2rad(heading+angle))
                q=p.+(s,c)
                clear=move["energy"]["rows"][i]["clear"]
                @assert clear==LW.movement_clear(w,p,q,ground)
                old=LW.movement_clear(w,p,q,ground,original)
                (;angle,clear,old)
            end
            visible=LW.visible_food_sites(p,heading,food,stock,high,(),illumination,lighting,nothing)[1]
            prior_food=LW.visible_food_sites(p,heading,food,stock,original,(),illumination,lighting,nothing)[1]
            refs(rows)=[o["ref"] for o in rows]
            @assert refs(visible)==refs(move["visible"])
            prior_peers=LW.social_sight(w,actor,heading,sec*1_000_000;
                visual_obstacles=original,illumination,lighting)
            prior_home=LW.home_observation(w,actor,yaw,scene.home;visual_obstacles=original,
                range=skyline=="off" ? 60 : 6,illumination,lighting)
            indices[(sec,actor)]=length(records)+1
            push!(records,(;sec,actor,p,heading,probes,seen=refs(views[actor]["peers"]),
                before=refs(prior_peers["peers"]),food=refs(visible),prior_food=refs(prior_food),
                home=homes[actor]!==nothing,prior_home=prior_home!==nothing))
        end
    end
    function direct(sec,w,actor,heading,plan,ground)
        i=indices[(sec,actor)]
        p=w.positions[actor]
        angle=get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1])
        span=get(plan,"approach_span",BODY_ACTION.walk_distance)
        prior=p.+span.*sincosd(heading+angle)
        records[i]=merge(records[i],(;prior,prior_clear=LW.movement_clear(w,p,prior,ground)))
    end
    function step(sec,actor,p,q,clear,plan)
        i=indices[(sec,actor)]
        @assert p==records[i].p
        records[i]=merge(records[i],(;q,clear,method=get(plan,"method",nothing)))
    end
    (;view=observe,direct,step,legacy)
end

function run_village_obstacles(source)
    geometry_file=joinpath(VILLAGE_OUTPUT,"geometry.json")
    geometry=JSON3.read(read(geometry_file))
    geometry_sha=bytes2hex(open(sha256,geometry_file))
    source_sha=bytes2hex(open(sha256,source))
    @assert source_sha==gradient_reference.source_sha==SPACE_REFERENCE.source_sha
    base=JSON3.read(read(source))
    @assert all(iszero,base.scene.initial_inventory) && isempty(base.scene.low_obstacles)
    @assert Tuple(base.scene.home)==Tuple(gradient_reference.home)
    seed,mode,seconds=VILLAGE_SEED,VILLAGE_MODE,VILLAGE_SECONDS
    println((;seed,mode,seconds,source_sha,geometry_sha,actors=LW.IDS,doors=true,
        deer=false,trade=false,training=false,body_contact=true,pain=true,relative=true,
        method_H=true,runner=nothing,prior_passages=0,empty_hands=true,
        parts=length(geometry.obstacles),eye=LW.VILLAGE_EYE_HEIGHT))
    flush(stdout)
    for name in ("baseline","walls","connected")
        connected=name!="baseline"
        scene=connected ? merge(NamedTuple(base.scene),(village_geometry=geometry,)) : base.scene
        records=NamedTuple[]
        println("START ",name)
        flush(stdout)
        elapsed=@elapsed sample=trust_outing((;scene,base.clock,base.config),seed,mode,seconds;
            observe_geometry=geometry_observer(base.scene,records,name=="walls"))
        raw=(;source_sha,seed,mode,seconds,sample...)
        connected && (raw=merge(raw,(;geometry_sha)))
        write(joinpath(VILLAGE_OUTPUT,name*".json"),JSON3.write(raw)*"\n")
        write(joinpath(VILLAGE_OUTPUT,name*"-views.json"),JSON3.write(records)*"\n")
        println((;name,elapsed,frames=length(sample.trial),records=length(records),
            pickups=sum(p->length(p.pickups),sample.people),unloaded=sum(p->p.unloaded,sample.people)))
        flush(stdout)
    end
    write(joinpath(VILLAGE_OUTPUT,"parameters.json"),JSON3.write((;eye=LW.VILLAGE_EYE_HEIGHT,
        margin=LW.HUMAN_COLLISION_RADIUS,geometry_sha,source_sha))*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_village_obstacles(ARGS[1])
end
