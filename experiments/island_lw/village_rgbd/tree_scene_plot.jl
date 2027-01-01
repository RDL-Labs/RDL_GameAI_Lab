include("tree_row_plot.jl")
include("camp_place.jl")
include("camp_neighborhood.jl")
include("tree_scene.jl")

# Fixed local daylight plot. A compact rock and a small gabled facade at
# the sides of the previous plot. Never pass this geometry to the reader.
const SCENE_ROCK=GroveCam.Ball(-5.8,.5,6.7,.54,0x898686)
const SCENE_HOUSE=let
    x,z=5.5,6.45
    a,b,c,d,e=(x-.78,0.,z),(x+.78,0.,z),(x+.78,1.5,z),(x-.78,1.5,z),(x,2.35,z)
    face(p,q,r,rgb)=GroveCam.Face(p,q.-p,r.-p,rgb)
    faces=[face(a,b,c,0xf5d49e),face(a,c,d,0xf5d49e),face(d,c,e,0xb05243)]
    GroveCam.Mesh(faces,[GroveCam.Node(a,(c[1],e[2],z),1,length(faces),0)])
end

function scene_picture(parts,width,yaw;eye_at=(0.,0.),mesh=SCENE_HOUSE)
    hfov=GroveEye.PANEL.hfov
    down=TREE_PLOT.down
    image=GroveCam.capture(mesh,eye_at,yaw,parts;width,hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    (;image,down,hfov)
end

function scene_lesson(order,slot)
    # Stand 4 LW in front of the attended tree, as in home_example.
    x,z=(TREE_PLOT.distance+TREE_PLOT.backstep).*sincosd(GROVE_ROW.angles[slot])
    eye_at=(x,z-TREE_PLOT.distance)
    dx,h,dz,r,c=GROVE_ROW.hearth
    parts=push!(tree_row_parts(order),SCENE_ROCK,GroveCam.Ball(x+dx,h,eye_at[2]+dz,r,c))
    photo=scene_picture(parts,last(GroveEye.WIDTHS),0.;eye_at)
    memory=LW.mb_map_state(GROVE_ROW.actor)
    memory["navigation_mode"]="goal_cues"
    remember_tree_scene!(memory,photo,0)
    (;photo,memory)
end

function scene_trial(memory,parts,yaw;compare=scene_comparison,kwargs...)
    log=Int[]
    function expose(width)
        push!(log,width)
        scene_picture(parts,width,yaw)
    end
    attention=attend_landmarks(expose,memory,"home",GROVE_OPEN,GROVE_ROW.now;
        read_view=tree_scene,compare,kwargs...)
    plans=projection(memory,attention)
    @test log==(attention.inspected ? collect(GroveEye.WIDTHS) : [first(GroveEye.WIDTHS)])
    (;attention,plans)
end
