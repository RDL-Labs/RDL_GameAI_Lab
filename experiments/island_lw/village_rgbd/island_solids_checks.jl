# CPU-only regression for the island supplement and a recorded west-edge view.
using Test
include("godot_island_mesh.jl")
include("camera.jl")
include("vision.jl")

@testset "Missing island solids, not a second collision layer" begin
    trunk=(;world_id=2178892,x=-61.,z=5.,radius=.43,height=7.539941009296934,
        solid=true,kind=WorldFeatures.TREE)
    rock=merge(trunk,(;world_id=2,x=12.,kind=WorldFeatures.ROCK,height=.5))
    copies=[merge(trunk,(;world_id=3,x=0.)),merge(trunk,(;world_id=4,x=1.)),
        merge(trunk,(;world_id=0,x=2.)),merge(trunk,(;world_id=5,x=3.,solid=false))]
    scene=(;obstacles=[trunk,rock,copies...],food=[(;x=1.,z=5.,appearance="brown_capped_ovoid")])
    geometry=(;obstacles=[(;kind="tree",x=0.,z=5.)])
    @test missing_field_solids(scene,geometry;dynamic_trunks=true)==[trunk,rock]
    @test missing_field_solids(scene,geometry)==[trunk,rock,copies[2]]
    mktempdir() do dir
        source=joinpath(dir,"input.json")
        layout=joinpath(dir,"geometry.json")
        template=joinpath(dir,"village.bin")
        dest=joinpath(dir,"mesh.bin")
        write(source,JSON3.write((;scene)))
        write(layout,JSON3.write(geometry))
        write(template,Float32[0,0,0,1,0,0,0,1,0,0x955631])
        digest(path)=bytes2hex(open(sha256,path))
        stamp=digest(layout)*" "*digest(template)
        write(template*".geometry",stamp)
        village_island_mesh(source,layout,template,dest)
        @test stamp==digest(layout)*" "*digest(template)
        @test strip(read(dest*".geometry",String))==digest(layout)*" "*digest(dest)
        @test read(dest)[1:filesize(template)]==read(template)
        @test filesize(dest)-filesize(template)==(4+3)*FIELD_FACETS*10*sizeof(Float32)
        @test_throws AssertionError village_island_mesh(source,layout,template,dest)

        # D, day 3 at 10,570 s. Only the projected surface may block a step.
        point=(-61.635519090424395,5.158682628736585)
        yaw=36.06523423976887
        for (path,expected_clear) in ((template,true),(dest,false))
            mesh=RGBDCamera.load_mesh(path)
            for width in VillageEyes.WIDTHS
                images=ntuple(2) do side
                    angle=yaw+(side==1 ? -VillageEyes.PANEL.yaw : VillageEyes.PANEL.yaw)
                    VillageEyes.panel_image(nothing,mesh,side,point,angle,width,RGBDCamera.Ball[])
                end
                @test (VillageEyes.decode(images).clearance[3]>1)==expected_clear
            end
        end
    end
end
