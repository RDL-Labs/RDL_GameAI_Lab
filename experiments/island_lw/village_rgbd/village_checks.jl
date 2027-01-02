# Exercise the integrated hooks without a Godot process or an OpenCL device.
using Test
include("village.jl")

struct VillageTestLens end
function acorn_floor_photo(::VillageTestLens,position,yaw,parts,down)
    grove_foveated_photo(down) do width,hfov
        GroveCam.capture(GROVE_MESH,position,yaw,parts;width,hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    end
end

@testset "One ordinary berry fixation survives the combined acorn and food approach" begin
    @test FOOD_PURSUIT && FOOD_NECK_STEERING
    a=first(LW.IDS)
    plant=GroveEye.plant_parts((x=0.,z=1.,appearance="red_berry_cluster"))
    GroveEye.reset!(true,VillageTestLens())
    acorn_reset!()
    ACORN_APPROACH[]=true
    GroveEye.PLANTS[]=[plant]
    positions=Dict(b=>(b==a ? (0.,0.) : (12.,12.)) for b in LW.IDS)
    tracks=GroveEye.TRACKS[a]=GroveEye.Tracks()
    function front(yaw)
        parts=GroveEye.visible_parts([plant],[1],positions,a)
        images=ntuple(i->grove_photo(GROVE_MESH,parts,positions[a],yaw+(i==1 ? -45. : 45.)).image,2)
        GroveEye.edibles!(tracks,GroveEye.decode(images),(0.,0.),yaw)
    end
    ref=only(front(0.).visible)["ref"]
    eye=ACORN_EYES[a]=LW.D("camera"=>(yaw=0.,),"delta"=>(0.,0.))
    ACORN_STATS[a]=LW.D()
    food_fixate!(eye,tracks,12,4,ref)
    arrival=LW.D("mode"=>"approach","entries"=>4,"target"=>ref)
    memory=LW.D("goal_arrival"=>LW.D("food"=>arrival))
    GroveEye.CURRENT[a]=front(150.)
    @test isempty(GroveEye.CURRENT[a].visible)
    acorn_focus!([a],Dict(a=>memory),positions,Dict(a=>150.),[1],13GROVE_SECOND)
    @test only(GroveEye.CURRENT[a].visible)["ref"]==ref
    @test only(ACORN_STATS[a]["rechecks"]).hit
    @test !haskey(eye,"fixation")
    @test !acorn_refocus!(a,eye,memory,positions,150.,[1],13GROVE_SECOND)
    @test length(ACORN_STATS[a]["rechecks"])==1
    GroveEye.reset!(false)
    ACORN_APPROACH[]=false
end

@testset "Warmup cannot supply memories or side images to the next village" begin
    reset_tree_day!()
    reset_village_stride!()
    actor=first(LW.IDS)
    walk_camera!(actor,0,nothing,nothing,(0.,0.),0.)
    VILLAGE_STRIDE[].views[actor]=(;ground=nothing)
    VILLAGE_STRIDE[].looks+=1
    reset_tree_day!()
    reset_village_stride!()
    @test isempty(TREE_EXPOSURES) && tree_day_report().actors[actor][:captures]==0
    @test VILLAGE_STRIDE[].enabled && isempty(VILLAGE_STRIDE[].views)
    @test village_stride_report().looks==0
end
