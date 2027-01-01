include("camera.jl")
include("vision.jl")
include("acorn_sight.jl")
include("tree_sight.jl")

# Repeat a single-tree plot so that neither coordinates nor neighbours
# distinguish individuals. The gallery and both probes only share shape.
const TREE_PLOT=(count=24, start_seed=404, check_seed=1404, down=-8., bearings=(-6.,6.),
    distance=4., backstep=.3, distant=8., oak="brown_capped_ovoid")
const TREE_FLAT=GroveCam.Mesh(GroveCam.Face[],GroveCam.Node[])
tree_site(i,first_seed=TREE_PLOT.start_seed)=(x=0.,z=0.,appearance=TREE_PLOT.oak,
    tree_seed=UInt64(first_seed+i-1))
tree_set(first_seed=TREE_PLOT.start_seed)=[GroveEye.plant_parts(tree_site(i,first_seed))
    for i in 1:TREE_PLOT.count]

function tree_photo(parts,width,distance,bearing)
    hfov=GroveEye.PANEL.hfov
    down=TREE_PLOT.down
    image=GroveCam.capture(TREE_FLAT,(-distance).*sincosd(bearing),bearing,parts;
        width,hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    (;image,down,hfov)
end
