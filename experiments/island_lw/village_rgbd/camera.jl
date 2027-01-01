# Daylight, pinhole RGB-D sensor for the local four-house trial. Static
# two-sided triangles, a flat ground plane and changing spherical parts share
# one depth test. Only sRGB and metric axial depth cross the sensor boundary.
module RGBDCamera

const GROUND_COLOR=0x0088ae52
const SKY_COLOR=0x0043bfd1
const OPTICS=(width=96,hfov=100.,down=10.,eye=.64,near=.025f0,far=30.)
const LEAF_FACES=6
const SPLIT_LIMIT=32
const Vec3=NTuple{3,Float32}

struct Ball
    x::Float32
    y::Float32
    z::Float32
    radius::Float32
    color::UInt32
end

struct Face
    a::Vec3
    b::Vec3
    c::Vec3
    color::UInt32
end

struct Node
    lo::Vec3
    hi::Vec3
    left::Int32
    right::Int32
    axis::Int32 # 0 for a leaf, left:right then indexes its triangles
end

struct Mesh
    faces::Vector{Face}
    nodes::Vector{Node}
end

@inline centroid(f,axis)=(f.a[axis]+f.b[axis]+f.c[axis])/3f0

# Partition in place along the longest box dimension. Bound skewed trees
# (e.g., identical centroids) by halving the rest once the limit is reached.
function partition_faces!(nodes,faces,first_id,last_id,level)
    lo=(Inf32,Inf32,Inf32)
    hi=(-Inf32,-Inf32,-Inf32)
    @inbounds for i in first_id:last_id
        f=faces[i]
        lo=min.(lo,f.a,f.b,f.c)
        hi=max.(hi,f.a,f.b,f.c)
    end
    push!(nodes,Node(lo,hi,first_id,last_id,0))
    id=length(nodes)
    last_id-first_id<LEAF_FACES && return id
    span=hi.-lo
    axis=argmax(span)
    threshold=(hi[axis]+lo[axis])*.5f0
    mid=first_id
    if level<SPLIT_LIMIT
        @inbounds for i in first_id:last_id
            if centroid(faces[i],axis)<threshold
                faces[mid],faces[i]=faces[i],faces[mid]
                mid+=1
            end
        end
    end
    if mid==first_id || mid>last_id
        mid=(first_id+last_id+1)÷2
    end
    left=partition_faces!(nodes,faces,first_id,mid-1,level+1)
    right=partition_faces!(nodes,faces,mid,last_id,level+1)
    nodes[id]=Node(lo,hi,left,right,axis)
    id
end

function load_mesh(path)
    # Ten little-endian Float32 words: 3 xyz vertices in absolute LW
    # coordinates, then 24-bit sRGB as a numeric float, no object labels.
    bytes=filesize(path)
    bytes%40==0 && bytes÷40<typemax(Int32)÷2 || error("Invalid RGB-D mesh size")
    rows=Matrix{Float32}(undef,10,bytes÷40)
    read!(path,rows)
    if !isone(ltoh(UInt32(1)))
        words=reinterpret(UInt32,rows)
        words.=ltoh.(words)
    end
    all(isfinite,rows) || error("Nonfinite RGB-D mesh sample")
    faces=Vector{Face}(undef,size(rows,2))
    @inbounds for i in eachindex(faces)
        color=UInt32(rows[10,i])
        color<=0xffffff || error("Invalid sRGB sample")
        faces[i]=Face((rows[1,i],rows[2,i],rows[3,i]),(rows[4,i],rows[5,i],rows[6,i]),
                      (rows[7,i],rows[8,i],rows[9,i]),color)
    end
    nodes=Node[]
    if !isempty(faces)
        sizehint!(nodes,length(faces)÷2)
        partition_faces!(nodes,faces,1,length(faces),0)
        # Convert vertices to edges after building the boxes.
        @inbounds for i in eachindex(faces)
            f=faces[i]
            faces[i]=Face(f.a,f.b.-f.a,f.c.-f.a,f.color)
        end
    end
    Mesh(faces,nodes)
end

# Same projection as eye-probe.js. Pixel centre coordinates are normalised
# left to right, top to bottom. Multiply by measured depth to get local LW.
@inline function pixel_ray(u,v,extent,sn,cs)
    lateral=(2u-1)*extent
    vertical=(.5-v)*extent
    (lateral,vertical*cs-sn,vertical*sn+cs)
end
# Move the sampled window in pixels (+right, +down) on the same focal plane.
# The optical axis and the basis for axial depth stay fixed.
@inline function pixel_ray(col,row,width,extent,sn,cs,offset)
    pixel_ray((col+offset[1]-.5)/width,(row+offset[2]-.5)/(width÷2),extent,sn,cs)
end
function ray(u,v;hfov=OPTICS.hfov,down=OPTICS.down)
    pixel_ray(u,v,tand(hfov/2),sincosd(down)...)
end

# All inputs are finite. The slab tests do not distinguish signed zeros.
@inline smaller(a,b)=ifelse(a<b,a,b)
@inline larger(a,b)=ifelse(a>b,a,b)
@inline function plane_interval(a,b,origin,dinv)
    if dinv==0
        return a<=origin<=b ? (-Inf32,Inf32) : (Inf32,-Inf32)
    end
    t1=(a-origin)*dinv
    t2=(b-origin)*dinv
    smaller(t1,t2),larger(t1,t2)
end

# Reuse the stack and visit the closer half first. The ray has axial
# component 1 in the tilted camera frame, so t is the desired depth.
function trace(mesh,stack,origin,d,nearest,color)
    ox,oy,oz=origin
    dx,dy,dz=d
    # A parallel ray stays inside a slab if it starts on its face.
    ix=dx==0 ? 0f0 : inv(dx)
    iy=dy==0 ? 0f0 : inv(dy)
    iz=dz==0 ? 0f0 : inv(dz)
    top=1
    @inbounds stack[top]=1
    @inbounds while top>0
        n=mesh.nodes[stack[top]]
        top-=1
        l,h=n.lo,n.hi
        x1,x2=plane_interval(l[1],h[1],ox,ix)
        y1,y2=plane_interval(l[2],h[2],oy,iy)
        z1,z2=plane_interval(l[3],h[3],oz,iz)
        enter=larger(larger(OPTICS.near,x1),larger(y1,z1))
        exit=smaller(smaller(nearest,x2),smaller(y2,z2))
        enter>exit && continue
        if n.axis!=0
            top+=2
            stack[top],stack[top-1]=d[n.axis]>=0 ? (n.left,n.right) : (n.right,n.left)
            continue
        end
        for j in n.left:n.right
            f=mesh.faces[j]
            bx,by,bz=f.b
            cx,cy,cz=f.c
            px,py,pz=dy*cz-dz*cy,dz*cx-dx*cz,dx*cy-dy*cx
            determinant=bx*px+by*py+bz*pz
            determinant==0 && continue
            scale=inv(determinant)
            sx,sy,sz=ox-f.a[1],oy-f.a[2],oz-f.a[3]
            u=(sx*px+sy*py+sz*pz)*scale
            0<=u<=1 || continue
            qx,qy,qz=sy*bz-sz*by,sz*bx-sx*bz,sx*by-sy*bx
            v=(dx*qx+dy*qy+dz*qz)*scale
            v>=0 && v+u<=1 || continue
            t=(cx*qx+cy*qy+cz*qz)*scale
            if OPTICS.near<=t<nearest
                color=f.color
                nearest=t
            end
        end
    end
    nearest,color
end

# Conservative screen bounds of the box enclosing a sphere. Its exact near
# surface is tested per ray even if another sphere or a wall overlaps it.
function screen_bounds(c,axial,r,half_size,focal,shift)
    a,b=axial-r,axial+r
    lo=(c-r)/((c-r)<0 ? a : b)
    hi=(c+r)/((c+r)<0 ? b : a)
    max(1,floor(Int,half_size+lo*focal)-shift):min(2half_size,ceil(Int,half_size+hi*focal+1)-shift)
end

function draw_ball!(rgb,depth,ball,origin,sy,cy,sd,cd,focal,offset)
    h,w=size(depth)
    x,y,z=ball.x-origin[1],ball.y-origin[2],ball.z-origin[3]
    r=ball.radius
    side=x*cy-z*sy
    forward=x*sy+z*cy
    vertical=y*cd+forward*sd
    axial=forward*cd-y*sd
    axial+r<OPTICS.near && return
    if axial-r>OPTICS.near
        cols=screen_bounds(side,axial,r,w÷2,focal,offset[1])
        rows=screen_bounds(-vertical,axial,r,h÷2,focal,offset[2])
    else
        cols=1:w
        rows=1:h
    end
    c=side*side+vertical*vertical+axial*axial-r*r
    @inbounds for col in cols,row in rows
        u=(col+offset[1]-.5f0-w÷2)/focal
        v=(h÷2+.5f0-(row+offset[2]))/focal
        a=1f0+u*u+v*v
        b=u*side+v*vertical+axial
        disc=b*b-a*c
        disc<0 && continue
        t=(b-sqrt(disc))/a
        t<OPTICS.near && (t=(b+sqrt(disc))/a)
        if OPTICS.near<=t<depth[row,col]
            depth[row,col]=t
            rgb[row,col]=ball.color
        end
    end
end

function capture(mesh,position,yaw_deg,balls; width=OPTICS.width,hfov=OPTICS.hfov,
        down=OPTICS.down,eye=OPTICS.eye,far=OPTICS.far,offset::NTuple{2,Int}=(0,0))
    iseven(width) && width>=2 && 0<hfov<180 && far>OPTICS.near || error("Invalid RGB-D projection")
    height=width÷2
    origin=(Float32(position[1]),Float32(eye),Float32(position[2]))
    rgb=Matrix{UInt32}(undef,height,width)
    depth=Matrix{Float32}(undef,height,width)
    stack=Vector{Int32}(undef,SPLIT_LIMIT+32)
    sy,cy=Float32.(sincosd(yaw_deg))
    sd,cd=Float32.(sincosd(down))
    extent=tand(hfov/2)
    far_plane=Float32(far)
    @inbounds for col in 1:width,row in 1:height
        right,up,forward=Float32.(pixel_ray(col,row,width,extent,sd,cd,offset))
        direction=(cy*right+sy*forward,up,cy*forward-sy*right)
        ground=up<0 ? -origin[2]/up : Inf32
        t,color=OPTICS.near<=ground<far_plane ? (ground,GROUND_COLOR) : (far_plane,SKY_COLOR)
        if !isempty(mesh.nodes)
            t,color=trace(mesh,stack,origin,direction,t,color)
        end
        rgb[row,col]=color
        depth[row,col]=t
    end
    finish!(rgb,depth,origin,sy,cy,sd,cd,extent,far_plane,balls,offset)
end

# Same depth test and drawing order for dynamic objects on either backend.
function finish!(rgb,depth,origin,sy,cy,sd,cd,extent,far_plane,balls,offset=(0,0))
    focal=Float32(size(depth,2)/(2extent))
    for ball in balls
        draw_ball!(rgb,depth,ball,origin,sy,cy,sd,cd,focal,offset)
    end
    @inbounds for i in eachindex(depth)
        depth[i]==far_plane && (depth[i]=0)
    end
    (;rgb,depth)
end

end
