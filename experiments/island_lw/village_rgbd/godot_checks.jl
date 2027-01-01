using JSON3, Test
include("camera.jl")
include("vision.jl")
include("gpu.jl")
include("godot_sensor.jl")

function check_panels(dir)
    mesh=RGBDCamera.load_mesh(joinpath(dir,"mesh.bin"))
    renderer=VillageGodot.Renderer(mesh,dir)
    try
        println(renderer.info)
        positions=[(-6.282839470905338,9.695787924061964),(-5.375735931288071,.6242640687119287),
                   (6.269727250191763,9.31926736774858),(6.201916476073664,1.8345337100997783)]
        yaw=[0.,-30.,92.,180.]
        widths=Dict(1=>64,2=>128,3=>64,4=>128)
        VillageEyes.prepare!(renderer,Int[],positions,yaw,widths)
        @test renderer.dispatches==0
        for ids in ([1,2,3,4],[4,1],[1,2,3,4])
            VillageEyes.prepare!(renderer,ids,positions,yaw,widths)
            for (j,a) in enumerate(ids),side in 1:2
                p=positions[a]
                heading=yaw[a]+(side==1 ? -45 : 45)
                parts=RGBDCamera.Ball[]
                camera(r)=VillageEyes.panel_image(r,mesh,2j-2+side,p,heading,widths[a],parts)
                ref=camera(nothing)
                img=camera(renderer)
                err=abs.(ref.depth.-img.depth)
                n=length(err)
                println((;a,side,n,rgb=count(ref.rgb.!=img.rgb),depth=count(err.>.002),avg=sum(err)/n))
                @test all(isfinite,img.depth)
                @test count(ref.rgb.!=img.rgb) < .02n
                @test count(err.>.002) < .02n
            end
        end
        @test renderer.dispatches==3
    finally
        close(renderer)
    end
end
@testset "Static village projection, switched order and mixed widths" begin
    check_panels(only(ARGS))
end
