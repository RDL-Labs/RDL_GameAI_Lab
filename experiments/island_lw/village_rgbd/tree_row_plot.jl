using Test, JSON3
include("../../../src/lw/LW.jl")
include("tree_plot.jl")
include("tree_landmarks.jl")

# Comparison plot, not a daily controller. Only the audit knows the planted
# order. Use the same daylight exposure for all trees and both resolutions.
const GROVE_ROW=(angles=(-28.,0.,28.), yaw=(-6.,6.), hearth=(-1.6,.45,2.8,.26,0xff7819),
    actor=first(LW.IDS), now=1_000_000)
const GROVE_OPEN=LW.D("energy"=>LW.D("rows"=>[
    LW.D("ref"=>string(i-1),"cost"=>1.) for i in eachindex(LW.ANGLES)]))

function row_picture(parts,width,yaw)
    hfov=GroveEye.PANEL.hfov
    down=TREE_PLOT.down
    image=GroveCam.capture(TREE_FLAT,(0.,0.),yaw,parts;width,hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    (;image,down,hfov)
end

function home_example(i;fire=true)
    memory=LW.mb_map_state(GROVE_ROW.actor)
    memory["navigation_mode"]="goal_cues"
    plant=GroveEye.plant_parts(merge(tree_site(i),(z=TREE_PLOT.distance,)))
    fire && push!(plant.bare,GroveCam.Ball(GROVE_ROW.hearth...))
    photo=row_picture(plant.bare,last(GroveEye.WIDTHS),0.)
    remember_landmark!(memory,photo,0)
    (;memory,photo)
end

function tree_row_parts(order;same_side=false)
    parts=GroveCam.Ball[]
    for (index,angle) in zip(order,GROVE_ROW.angles)
        iszero(index) && continue # empty planting position in the removal control
        x,z=(TREE_PLOT.distance+TREE_PLOT.backstep).*sincosd(angle)
        if same_side
            # Rotate each specimen in place so the viewer sees the side
            # recorded near the fire, even at the left and right of the row.
            sn,cs=sincosd(angle)
            for b in GroveEye.plant_parts(tree_site(index)).bare
                push!(parts,GroveCam.Ball(x+cs*b.x+sn*b.z,b.y,z+cs*b.z-sn*b.x,b.radius,b.color))
            end
        else
            append!(parts,GroveEye.plant_parts(merge(tree_site(index),(;x,z))).bare)
        end
    end
    parts
end

function projection(memory,attention,goal="home";move=GROVE_OPEN)
    copy_map=deepcopy(memory)
    rows=landmark_options!(copy_map,goal,attention,move,GROVE_ROW.now)
    @test copy_map["observations"]==memory["observations"]+1
    [r for r in rows if haskey(r,"mb_goal_cue")]
end

function trial(memory,parts,yaw;goal="home",cost=LANDMARK_LOOK.cost,move=GROVE_OPEN)
    log=Int[]
    function expose(width)
        push!(log,width)
        row_picture(parts,width,yaw)
    end
    decision=attend_landmarks(expose,memory,goal,move,GROVE_ROW.now;cost)
    plans=projection(memory,decision,goal;move)
    @test log==(decision.inspected ? collect(GroveEye.WIDTHS) : [first(GroveEye.WIDTHS)])
    (;decision,plans,log)
end

# The always-fine and coarse-only controls run independently. No control
# image exists while the adaptive observer decides whether to focus.
function fixed_view(memory,parts,yaw,width)
    refs=recall_landmarks(memory,"home")
    current=grove_landmarks(row_picture(parts,width,yaw))
    after=[landmark_comparison(r,current) for r in refs]
    projection(memory,(;actor=memory["actor"],goal="home",now=GROVE_ROW.now,refs,current,after))
end

function score_row(rows,target,yaw)
    isempty(rows) && return :defer
    angle=only(rows)["steering_angle"]+yaw
    # Used only after projection, never as a cue or an input to attention.
    abs(angle-GROVE_ROW.angles[target])<minimum(diff(collect(GROVE_ROW.angles)))/2 ? :correct : :wrong
end
