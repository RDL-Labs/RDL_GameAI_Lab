# Opt-in, on a real OpenCL GPU. No driver dependency for checks.jl.
using Test
include("camera.jl")
include("vision.jl")
include("gpu.jl")
const Eyes=VillageEyes

function gpu_checks(mesh)
    r=VillageGPU.Renderer(mesh;verify=true)
    println((;r.device,r.driver,triangles=length(mesh.faces)))
    start=[(-6.282839470905338,9.695787924061964),(-5.375735931288071,.6242640687119287),
        (6.269727250191763,9.31926736774858),(6.201916476073664,1.8345337100997783)]
    # Alternate poses, fields of view, resolutions and active actor order.
    positions=[start,[(0.,6.),(1.,2.),(-12.,1.8),(3.,27.8)]]
    expected=0
    try
        Eyes.prepare!(r,Int[],start,zeros(4),Dict())
        @test r.dispatches==0
        @test_throws ErrorException Eyes.prepare!(r,1:5,start,zeros(4),Dict())
        for round in 1:12
            ids=round%3==0 ? [4,2] : [1,2,3,4]
            people=positions[mod1(round,2)]
            yaw=round==1 ? zeros(4) : [31.5round,135.,.11round,-45.]
            widths=Dict(a=>Eyes.WIDTHS[mod1(a+round,2)] for a in ids)
            Eyes.prepare!(r,ids,people,yaw,widths)
            for (j,a) in enumerate(ids),side in 1:2
                p=people[a]
                parts=RGBDCamera.Ball[RGBDCamera.Ball(p[1]+.3,.5,p[2]+.6,.17,0x784531)]
                heading=yaw[a]+(side==1 ? -45 : 45)
                image=Eyes.panel_image(r,mesh,2j-2+side,p,heading,widths[a],parts)
                @test size(image.depth)==(widths[a]÷2,widths[a])
                @test all(isfinite,image.depth)
                expected+=length(image.depth)
            end
        end
        @test r.checked==expected
        @test r.dispatches==12
        println((;r.checked,r.dispatches))
    finally
        close(r)
    end
    close(r)
    @test_throws ErrorException Eyes.prepare!(r,Int[],start,zeros(4),Dict())
end

@testset "CPU/OpenCL RGB and depth parity" begin
    gpu_checks(RGBDCamera.load_mesh(only(ARGS)))
    gpu_checks(RGBDCamera.Mesh(RGBDCamera.Face[],RGBDCamera.Node[]))
end
