# Opt-in, on a real OpenCL GPU. No driver dependency for checks.jl.
using Test
include("camera.jl")
include("vision.jl")
include("gpu.jl")
include("acorn_sight.jl")
const Eyes=VillageEyes

# verify=true compares every dispatch to the CPU, including dynamic parts.
# Compare also to the matching pixels of the full, unshifted projection.
function check_foot_crops!(r,full,position,heading,balls)
    height,width=size(full.depth) .÷ 2
    dx,dy=width÷2,height÷2
    offsets=((-dx,-dy),(dx,-dy),(dx,dy),(-dx,dy),(7,-3),(-dx,-dy),(0,0))
    for offset in offsets
        patch=VillageGPU.foot_image!(r,position,heading,balls;width,hfov=GROVE_FOVEA.hfov,offset)
        rows=(dy+offset[2]) .+ (1:height)
        cols=(dx+offset[1]) .+ (1:width)
        @test isequal(patch.rgb,full.rgb[rows,cols])
        @test isequal(patch.depth,full.depth[rows,cols])
    end
    length(offsets)*width*height
end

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
            # Consume all ordinary panels first. Verify a fresh single exposure
            # against the lesson's CPU camera, including the fruit and its cap.
            observer=first(ids)
            position=people[observer]
            heading=yaw[observer]
            x,z=position .+ .48 .* sincosd(heading)
            balls=RGBDCamera.Ball[RGBDCamera.Ball(x,.08,z,.087,0xd38230),
                                 RGBDCamera.Ball(x,.14,z,.063,0x6e3926)]
            foot=VillageGPU.foot_image!(r,position,heading,balls)
            reference=grove_photo(mesh,balls,position,heading;focus=true)
            @test isequal(foot,reference.image)
            @test size(foot.depth)==(64,128)
            if isempty(mesh.nodes)
                @test 0xd38230 in foot.rgb && 0x6e3926 in foot.rgb
            end
            expected+=length(foot.depth)
            if round==1
                expected+=check_foot_crops!(r,foot,position,heading,balls)
                # Swap optics, then recover the default rays on the next batch.
                alternate=VillageGPU.foot_image!(r,position,heading,balls;width=64,down=40.,hfov=95.)
                @test size(alternate.depth)==(32,64)
                expected+=length(alternate.depth)
                @test_throws ErrorException VillageGPU.foot_image!(r,position,heading,balls;width=256)
            end
            @test r.dispatches==round
            @test_throws ErrorException Eyes.panel_image(r,mesh,1,position,heading,128,balls)
        end
        @test r.checked==expected
        @test r.dispatches==12
        println((;r.checked,r.dispatches))
    finally
        close(r)
    end
    close(r)
    @test_throws ErrorException Eyes.prepare!(r,Int[],start,zeros(4),Dict())
    @test_throws ErrorException VillageGPU.foot_image!(r,first(start),0.,RGBDCamera.Ball[])
end

@testset "CPU/OpenCL RGB and depth parity" begin
    mesh=RGBDCamera.load_mesh(only(ARGS))
    gpu_checks(mesh)
    gpu_checks(RGBDCamera.Mesh(RGBDCamera.Face[],RGBDCamera.Node[]))
    # A large supplemental exposure may exceed all eight ordinary panels
    # together. Compare every pixel and switch back to the smaller lens.
    r=VillageGPU.Renderer(mesh;verify=true,max_foot_width=NUT_TRIAL.detail)
    try
        pose=(-17.845741920474165,1.2830517573289923)
        yaw=-103.46539147512208
        Eyes.ACORN_SCALE[]=NUT_TRIAL.scale
        nuts=Eyes.plant_parts((;appearance="brown_capped_ovoid",x=-19.,z=-1.)).crop
        detail=VillageGPU.foot_image!(r,pose,yaw,nuts;width=NUT_TRIAL.detail)
        standard=VillageGPU.foot_image!(r,pose,yaw,nuts;width=NUT_TRIAL.standard)
        @test size(detail.depth)==(NUT_TRIAL.detail÷2,NUT_TRIAL.detail)
        @test size(standard.depth)==(NUT_TRIAL.standard÷2,NUT_TRIAL.standard)
        @test r.checked==sum(VillageGPU.npixels,(NUT_TRIAL.detail,NUT_TRIAL.standard))
        # Match the actual two independent dispatches, including switching
        # projection and overwriting the scratch buffers between exposures.
        photo=grove_foveated_photo(GROVE_OPTICS.down) do width,hfov
            VillageGPU.foot_image!(r,pose,yaw,nuts;width,hfov,down=GROVE_OPTICS.down)
        end
        @test size(photo.image.depth)==(GROVE_FOVEA.width÷2,GROVE_FOVEA.width)
        @test r.checked==sum(VillageGPU.npixels,(NUT_TRIAL.detail,NUT_TRIAL.standard,
            GROVE_FOVEA.width,GROVE_FOVEA.surround))
        prior_checked=r.checked
        crop_pixels=check_foot_crops!(r,detail,pose,yaw,nuts)
        @test r.checked==prior_checked+crop_pixels
        @test_throws ErrorException VillageGPU.foot_image!(r,pose,yaw,nuts;width=NUT_TRIAL.detail+2)
    finally
        Eyes.ACORN_SCALE[]=1.
        close(r)
    end
end
