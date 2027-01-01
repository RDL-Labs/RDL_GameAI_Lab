# Optional, Windows-only OpenCL path for the local daylight experiment.
# Runtime handles live outside LW and all saved world/actor state.
module VillageGPU
using Main.RGBDCamera, Main.VillageEyes
const Cam=RGBDCamera
const Eyes=VillageEyes
# Reuse the project's GPU-only discovery and driver string queries.
include("../../../src/ecology/herbivore/neighbor_opencl.jl")
using .RabbitNeighborOpenCL: CL, check, devices, info
const Handle=Ptr{Cvoid}
const BUILD="-cl-std=CL1.2 -cl-fp32-correctly-rounded-divide-sqrt"
const MAX_PANELS=8
const READ_ONLY=UInt64(4)
const WRITE_ONLY=UInt64(2)
const COPY_HOST_PTR=UInt64(32)
npixels(width)=width*(width÷2)
const FOOT_OFFSET=sum(npixels,Eyes.WIDTHS) # zero-based ray index after both ordinary widths

mutable struct Renderer
    device::String
    driver::String
    context::Handle
    queue::Handle
    program::Handle
    kernel::Handle
    buffers::Vector{Handle}
    mesh::Cam.Mesh
    views::Matrix{Float32}
    pixels::Vector{UInt32}
    offsets::Dict{Int,Int}
    max_foot_width::Int
    foot_projection::Union{Nothing,Tuple{Int,Float64,Float64,NTuple{2,Int}}}
    dispatches::Int
    panels::Int
    verify::Bool
    checked::Int
end

function Base.close(r::Renderer)
    for b in r.buffers
        ccall((:clReleaseMemObject,CL),Int32,(Handle,),b)
    end
    empty!(r.buffers)
    r.kernel==C_NULL || ccall((:clReleaseKernel,CL),Int32,(Handle,),r.kernel)
    r.program==C_NULL || ccall((:clReleaseProgram,CL),Int32,(Handle,),r.program)
    r.queue==C_NULL || ccall((:clReleaseCommandQueue,CL),Int32,(Handle,),r.queue)
    r.context==C_NULL || ccall((:clReleaseContext,CL),Int32,(Handle,),r.context)
    r.kernel=r.program=r.queue=r.context=C_NULL
    nothing
end

function compile!(r,d)
    source=read(joinpath(@__DIR__,"trace.cl"),String)
    err=Ref{Int32}(0)
    r.program=GC.@preserve source ccall((:clCreateProgramWithSource,CL),Handle,
        (Handle,UInt32,Ref{Ptr{UInt8}},Ptr{Csize_t},Ref{Int32}),r.context,1,Ref(pointer(source)),C_NULL,err)
    check(err[])
    status=ccall((:clBuildProgram,CL),Int32,(Handle,UInt32,Ref{Handle},Cstring,Handle,Handle),
        r.program,1,Ref(d),BUILD,C_NULL,C_NULL)
    if status!=0
        n=Ref{Csize_t}(0)
        check(ccall((:clGetProgramBuildInfo,CL),Int32,(Handle,Handle,UInt32,Csize_t,Handle,Ref{Csize_t}),
            r.program,d,0x1183,0,C_NULL,n))
        log=zeros(UInt8,n[])
        check(ccall((:clGetProgramBuildInfo,CL),Int32,(Handle,Handle,UInt32,Csize_t,Handle,Ptr{Csize_t}),
            r.program,d,0x1183,length(log),log,C_NULL))
        error("OpenCL build status $status: "*String(log))
    end
    r.kernel=ccall((:clCreateKernel,CL),Handle,(Handle,Cstring,Ref{Int32}),r.program,"render_static",err)
    check(err[])
end

# CPU optics computed in the same precision/order as Cam.capture.
function panel_rays(w,down,hfov,offset=(0,0))
    extent=tand(hfov/2)
    sd,cd=Float32.(sincosd(down))
    [begin
        x,y,z=Float32.(Cam.pixel_ray(col,row,w,extent,sd,cd,offset))
        ground=y<0 ? -Float32(Eyes.EYE)/y : Inf32
        t=Cam.OPTICS.near<=ground<Eyes.PANEL.far ? ground : Float32(Eyes.PANEL.far)
        (x,y,z,t)
    end for row in 1:w÷2,col in 1:w]
end

function rays!(offsets,max_foot_width)
    rays=NTuple{4,Float32}[]
    for w in Eyes.WIDTHS
        offsets[w]=length(rays)
        append!(rays,vec(panel_rays(w,Eyes.PANEL.down,Eyes.PANEL.hfov)))
    end
    # Reserve a separate slot. Only foot_image! computes and uploads its optics.
    append!(rays,fill((0f0,0f0,0f0,0f0),npixels(max_foot_width)))
    rays
end

function bind!(r,data,flags)
    err=Ref{Int32}(0)
    # OpenCL disallows zero-sized buffers. The empty-mesh test launches
    # with has_nodes=0 and never dereferences its dummy geometry storage.
    isempty(data) && (flags &= ~COPY_HOST_PTR)
    upload=!iszero(flags & COPY_HOST_PTR)
    b=GC.@preserve data ccall((:clCreateBuffer,CL),Handle,(Handle,UInt64,Csize_t,Handle,Ref{Int32}),
        r.context,flags,max(4,sizeof(data)),upload ? pointer(data) : C_NULL,err)
    check(err[])
    push!(r.buffers,b)
    check(ccall((:clSetKernelArg,CL),Int32,(Handle,UInt32,Csize_t,Ref{Handle}),
        r.kernel,length(r.buffers)-1,sizeof(Handle),Ref(b)))
end

function Renderer(mesh;verify=false,max_foot_width::Int=maximum(Eyes.WIDTHS))
    # The kernel receives the pixel count through an exact Float32 integer.
    iseven(max_foot_width) && maximum(Eyes.WIDTHS)<=max_foot_width<=sqrt(2maxintfloat(Float32)) ||
        error("Invalid GPU foot buffer width")
    capacity=max(MAX_PANELS*npixels(maximum(Eyes.WIDTHS)),npixels(max_foot_width))
    @assert sizeof(Cam.Node)==36 && sizeof(Cam.Face)==40 && Cam.SPLIT_LIMIT==32
    @assert Eyes.PANEL.far==48 && Cam.OPTICS.near==.025f0
    @assert Cam.GROUND_COLOR==0x0088ae52 && Cam.SKY_COLOR==0x0043bfd1
    d=devices()
    fp=Ref{UInt64}(0)
    check(ccall((:clGetDeviceInfo,CL),Int32,(Handle,UInt32,Csize_t,Ref{UInt64},Ptr{Csize_t}),
        d,0x101b,sizeof(UInt64),fp,C_NULL))
    fp[] & 128 != 0 || error("This GPU lacks correctly rounded Float32 division")
    r=Renderer(info(d,0x102b),info(d,0x102d),C_NULL,C_NULL,C_NULL,C_NULL,Handle[],mesh,
        zeros(Float32,8,MAX_PANELS),zeros(UInt32,2capacity),
        Dict{Int,Int}(),max_foot_width,nothing,0,0,verify,0)
    err=Ref{Int32}(0)
    try
        r.context=ccall((:clCreateContext,CL),Handle,(Handle,UInt32,Ref{Handle},Handle,Handle,Ref{Int32}),
            C_NULL,1,Ref(d),C_NULL,C_NULL,err)
        check(err[])
        r.queue=ccall((:clCreateCommandQueue,CL),Handle,(Handle,Handle,UInt64,Ref{Int32}),r.context,d,0,err)
        check(err[])
        compile!(r,d)
        for data in (mesh.faces,mesh.nodes,rays!(r.offsets,max_foot_width))
            bind!(r,data,READ_ONLY | COPY_HOST_PTR)
        end
        bind!(r,r.views,READ_ONLY)
        bind!(r,r.pixels,WRITE_ONLY)
        check(ccall((:clSetKernelArg,CL),Int32,(Handle,UInt32,Csize_t,Ref{Int32}),
            r.kernel,5,sizeof(Int32),Ref(Int32(!isempty(mesh.nodes)))))
        r
    catch
        close(r)
        rethrow()
    end
end

# A single dispatch for all active residents, including mixed resolutions.
# Only panel metadata goes up. Packed RGB/depth for live pixels comes back.
function Eyes.prepare!(r::Renderer,ids,people,yaw,widths)
    r.kernel!=C_NULL || error("Closed GPU renderer")
    n=2length(ids)
    n<=MAX_PANELS || error("Too many panels for the four-resident trial")
    r.panels=n
    n==0 && return
    pixel_count=0
    largest=0
    for (i,a) in enumerate(ids)
        p=people[a]
        width=get(widths,a,first(Eyes.WIDTHS))
        panel_pixels=npixels(width)
        largest=max(largest,panel_pixels)
        for side in 1:2
            sy,cy=Float32.(sincosd(yaw[a]+(side==1 ? -Eyes.PANEL.yaw : Eyes.PANEL.yaw)))
            r.views[:,2i-2+side].=(p[1],Eyes.EYE,p[2],sy,cy,panel_pixels,r.offsets[width],pixel_count)
            pixel_count+=panel_pixels
        end
    end
    dispatch!(r,n,largest,pixel_count)
    r.dispatches+=1
    nothing
end

function dispatch!(r,n,largest,pixel_count)
    check(ccall((:clEnqueueWriteBuffer,CL),Int32,(Handle,Handle,UInt32,Csize_t,Csize_t,Handle,UInt32,Handle,Handle),
        r.queue,r.buffers[4],1,0,8n*sizeof(Float32),r.views,0,C_NULL,C_NULL))
    grid=Ref((Csize_t(largest),Csize_t(n)))
    check(ccall((:clEnqueueNDRangeKernel,CL),Int32,(Handle,Handle,UInt32,Handle,Ref{NTuple{2,Csize_t}},Handle,UInt32,Handle,Handle),
        r.queue,r.kernel,2,C_NULL,grid,C_NULL,0,C_NULL,C_NULL))
    check(ccall((:clEnqueueReadBuffer,CL),Int32,(Handle,Handle,UInt32,Csize_t,Csize_t,Handle,UInt32,Handle,Handle),
        r.queue,r.buffers[5],1,0,2pixel_count*sizeof(UInt32),r.pixels,0,C_NULL,C_NULL))
    nothing
end

function Eyes.panel_image(r::Renderer,mesh,index,p,heading,width,parts)
    mesh===r.mesh && 1<=index<=r.panels && r.views[6,index]==npixels(width) || error("Mismatched GPU view")
    finish_image!(r,index,p,heading,width,parts,Eyes.PANEL.down,Eyes.PANEL.hfov)
end

# One supplemental exposure after consuming the ordinary batch. The window
# offset is in pixels (+right, +down), independent of the device buffer offset.
# The default pitch in degrees matches GROVE_OPTICS.down in acorn_sight.jl.
# Reuse the same mesh and scratch buffers. Only prepare! counts as a batch.
function foot_image!(r::Renderer,position,yaw_deg,balls;
        width=last(Eyes.WIDTHS),down=52.,hfov=Eyes.PANEL.hfov,offset::NTuple{2,Int}=(0,0))
    r.kernel!=C_NULL || error("Closed GPU renderer")
    width isa Integer && iseven(width) && 2<=width<=r.max_foot_width &&
        isfinite(down) && 0<hfov<180 || error("Invalid GPU foot projection")
    width,down,hfov=Int(width),Float64(down),Float64(hfov)
    projection=(width,down,hfov,offset)
    if projection!=r.foot_projection
        rays=panel_rays(projection...)
        check(ccall((:clEnqueueWriteBuffer,CL),Int32,(Handle,Handle,UInt32,Csize_t,Csize_t,Handle,UInt32,Handle,Handle),
            r.queue,r.buffers[3],1,FOOT_OFFSET*sizeof(eltype(rays)),sizeof(rays),rays,0,C_NULL,C_NULL))
        r.foot_projection=projection
    end
    sy,cy=Float32.(sincosd(yaw_deg))
    pixel_count=npixels(width)
    r.panels=0 # the previous batch is no longer readable
    r.views[:,1].=(position[1],Eyes.EYE,position[2],sy,cy,pixel_count,FOOT_OFFSET,0)
    dispatch!(r,1,pixel_count,pixel_count)
    finish_image!(r,1,position,yaw_deg,width,balls,down,hfov,offset)
end

function finish_image!(r,index,p,heading,width,parts,down,hfov,offset=(0,0))
    origin=(Float32(p[1]),Float32(Eyes.EYE),Float32(p[2]))
    sy,cy=Float32.(sincosd(heading))
    sd,cd=Float32.(sincosd(down))
    rgb=Matrix{UInt32}(undef,width÷2,width)
    depth=Matrix{Float32}(undef,width÷2,width)
    buffer_offset=Int(r.views[8,index])
    @inbounds for i in eachindex(depth)
        rgb[i]=r.pixels[2(buffer_offset+i)-1]
        depth[i]=reinterpret(Float32,r.pixels[2(buffer_offset+i)])
    end
    image=Cam.finish!(rgb,depth,origin,sy,cy,sd,cd,tand(hfov/2),Float32(Eyes.PANEL.far),parts,offset)
    if r.verify
        # Optional exact shadow rendering is excluded from timing trials.
        cpu=Cam.capture(r.mesh,p,heading,parts;width,hfov,down,eye=Eyes.EYE,far=Eyes.PANEL.far,offset)
        for field in (:rgb,:depth)
            x,y=getproperty(cpu,field),getproperty(image,field)
            if !isequal(x,y)
                at=findfirst(k->!isequal(x[k],y[k]),eachindex(x))
                error("GPU mismatch $field panel=$index pixel=$at cpu=$(x[at]) gpu=$(y[at]) p=$p heading=$heading")
            end
        end
        r.checked+=length(depth)
    end
    image
end
end
