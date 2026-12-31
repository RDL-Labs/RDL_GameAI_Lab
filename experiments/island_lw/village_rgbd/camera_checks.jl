using Test
include("camera.jl")
const C=RGBDCamera

@testset "Axial depth from the current pose without labels" begin
    @test C.ray(.5,.5;down=0.)==(0.,0.,1.)
    @test C.ray(1.,.5;hfov=90.,down=0.)[1]≈1.
    @test C.ray(.5,0.;hfov=90.,down=0.)[2]≈.5
    mktemp() do path,io
        # Two-sided vertical wall at z=3. Enough extra triangles beyond it
        # to exercise both branches of the spatial index.
        for z in 3:16
            write(io,htol.(reinterpret(UInt32,Float32[-2,0,z, 2,0,z, 2,4,z, 0xaa8866,
                                                       -2,0,z, 2,4,z, -2,4,z, 0xaa8866])))
        end
        flush(io)
        mesh=C.load_mesh(path)
        @test length(mesh.nodes)>1
        render(yaw,balls=();position=(0.,0.),kwargs...)=C.capture(mesh,position,yaw,balls;down=0.,kwargs...)
        front=render(0.)
        @test keys(front)==(:rgb,:depth)
        @test size(front.rgb)==size(front.depth)==(48,96)
        @test front.rgb[24,48]==0xaa8866
        @test front.depth[24,48]≈3.
        @test render(0.;position=(0.,1.)).depth[24,48]≈2.
        @test render(180.;position=(0.,3.5)).depth[24,48]≈.5
        @test all(iszero,render(0.;far=1.).depth)
        back=render(180.)
        @test back.rgb[1,1]==C.SKY_COLOR && back.depth[1,1]==0.
        @test back.rgb[end,1]==C.GROUND_COLOR
        @test isapprox(back.depth[end,1]*C.ray(.5,47.5/48;down=0.)[2],-.64;atol=1e-6)
        blue=0x002288ff
        hidden=C.Ball(0,.64,4,.3,blue)
        @test render(0.,[hidden])==front
        east=C.Ball(1,.64,0,.3,blue)
        @test render(0.,[east])==front
        side=render(90.,[east])
        @test side.rgb[24,48]==blue
        for idx in findall(==(blue),side.rgb)
            row,col=Tuple(idx)
            right,up,axial=C.ray((col-.5)/96,(row-.5)/48;down=0.).*side.depth[idx]
            @test isapprox(hypot(right,up,axial-1),.3;atol=1e-5)
        end
        # The same moving body now crosses the line of sight to the wall.
        near=C.Ball(0,.64,2,.3,blue)
        @test render(0.,[near,hidden])==render(0.,[hidden,near])
        @test render(0.,[near,hidden]).rgb[24,48]==blue
        @test_throws ErrorException render(0.;width=1)
    end
end

if !isempty(ARGS)
    @time mesh=C.load_mesh(ARGS[1])
    println("faces=",length(mesh.faces)," nodes=",length(mesh.nodes))
    function sweep(mesh,steps)
        checksum=0.
        for step in 1:steps
            image=C.capture(mesh,(-6.3,9.7),step*13.,C.Ball[])
            checksum+=sum(image.depth)
        end
        checksum
    end
    sweep(mesh,1)
    @time println("sweep depth sum ",sweep(mesh,48))
end
