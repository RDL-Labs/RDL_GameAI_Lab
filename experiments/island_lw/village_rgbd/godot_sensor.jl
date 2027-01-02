module VillageGodot
using Sockets, JSON3, SHA
import Main.VillageEyes as Eyes
import Main.RGBDCamera as Cam
import Main.VillageGPU as GPU

# Geometry is read by Godot, and is never an observation channel. The palette
# carries distinct RGB values, not shapes, instance identities or classes.
mutable struct Renderer
    socket::TCPSocket
    mesh::Cam.Mesh
    palette::Vector{UInt32}
    planes::Dict{Int,Matrix{Float32}}
    offsets::Vector{Int}
    poses::Matrix{Float32}
    reply::Vector{UInt8}
    dispatches::Int
    info::NamedTuple
    lighting::Any
end

function Renderer(mesh,folder)
    info=JSON3.read(read(joinpath(folder,"endpoint.json")))
    @assert info.mesh_sha==bytes2hex(open(sha256,joinpath(folder,"mesh.bin")))
    palette=UInt32.(collect(info.palette))
    @assert first(palette)==0 && 1<length(palette)<=256
    @assert Set(palette[2:end])==Set(face.color for face in mesh.faces)
    planes=Dict(w=>map(last,GPU.panel_rays(w,Eyes.PANEL.down,Eyes.PANEL.hfov)) for w in Eyes.WIDTHS)
    socket=connect(ip"127.0.0.1",Int(info.port))
    Sockets.nagle(socket,false)
    Renderer(socket,mesh,palette,planes,Int[],zeros(Float32,4,GPU.MAX_PANELS),UInt8[],0,
        (;info.engine,info.device,info.mesh_sha,colors=length(palette)-1),nothing)
end

function Base.close(r::Renderer)
    isopen(r.socket) || return
    try
        write(r.socket,Int32(0))
    finally
        close(r.socket)
    end
end

function Eyes.prepare!(r::Renderer,ids,people,yaw,widths)
    empty!(r.offsets)
    panels=2length(ids)
    panels==0 && return
    panels<=GPU.MAX_PANELS || error("Only four simultaneous pairs of eyes are supported")
    offset=0
    for a in ids
        w=get(widths,a,first(Eyes.WIDTHS))
        w in Eyes.WIDTHS || error("Unknown panel width")
        x,z=people[a]
        for side in (-Eyes.PANEL.yaw,Eyes.PANEL.yaw)
            push!(r.offsets,offset)
            r.poses[:,length(r.offsets)].=(x,z,yaw[a]+side,w)
            offset+=4GPU.npixels(w)
        end
    end
    # Send one little-endian request. A read blocks until all matching panels
    # arrive, so a later pose cannot silently consume an earlier observation.
    write(r.socket,Int32(panels))
    write(r.socket,@view r.poses[:,1:panels])
    read!(r.socket,resize!(r.reply,offset))
    r.dispatches+=1
    nothing
end

function Eyes.panel_image(r::Renderer,mesh,index,p,heading,width,parts)
    @assert mesh===r.mesh && 1<=index<=length(r.offsets)
    @assert r.poses[:,index]==Float32[p[1],p[2],heading,width]
    offset=r.offsets[index]
    ground=r.planes[width]
    rgb=similar(ground,UInt32)
    depth=similar(ground)
    far=Float32(Eyes.PANEL.far)
    # Godot returns rows, Julia stores columns. Zero is clear; test the same
    # analytic ground as OpenCL before performing the common dynamic pass.
    for row in axes(depth,1),col in axes(depth,2)
        code=Int(r.reply[offset+1])
        z=ground[row,col]
        color=z<far ? Cam.GROUND_COLOR : Cam.SKY_COLOR
        if code!=0
            d=256Int(r.reply[offset+2])+Int(r.reply[offset+3])
            t=far*(Float32(d)/65535f0)^2
            if t<z
                z=t
                color=r.palette[code+1]
            end
        end
        depth[row,col]=z
        rgb[row,col]=color
        offset+=4
    end
    sy,cy=Float32.(sincosd(heading))
    sd,cd=Float32.(sincosd(Eyes.PANEL.down))
    origin=(Float32(p[1]),Float32(Eyes.EYE),Float32(p[2]))
    Cam.finish!(rgb,depth,origin,sy,cy,sd,cd,tand(Eyes.PANEL.hfov/2),far,parts)
end
end
