include("../simple_language/diary_lw_run.jl")
include("../../src/lw/LW.jl")
out=abspath(only(ARGS))
input=diary_run_read(joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json"))
input["scene"]["tree_visual_seed"]=input["config"]["seed"]
path=out*"-input.json"
ispath(path) && error("fresh input required")
write(path,JSON3.write(input))
spec=JSON3.read(read(path)).scene
resources=LW.scene_tree_resources(spec,spec.tree_visual_seed)
objects=LW.prepare_landmark_objects(spec.obstacles,resources)
@show length(resources.trees) count(o->o.tree_view!==nothing,objects)
@test count(o->o.tree_view!==nothing,objects)==93
diary_run_prepare(path,out,10)
