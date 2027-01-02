# Local village experiment. World coordinates, inventory, and world
# identifiers stop at the renderer. Nothing here prescribes an action.
module VillageEyes
using Main.RGBDCamera
const Cam=RGBDCamera
const D=Dict{String,Any}
const EYE=.64
# The camera sees the doorstep and the lintel. Only surfaces between
# step-over height and head height obstruct a level stride.
const STEP_OVER=.17
const SURFACE_RANGE=4.8 # LW, same near field as ground samples
const HEAD=.70
const PANEL=(yaw=45.,hfov=110.,down=17.,far=48.)
const WIDTHS=(64,128)
const GRASS=Cam.GROUND_COLOR
const WORN=0x00948e4e
const BARE=0x00ab8049
const WATER=0x003a9ecc
const TORCH_FLAME=0x00ffbe51
const SHIRTS=(0x003970a3,0x00478453,0x00d35339,0x0087539c)
const Ball=Cam.Ball
const STEM_COLOR=0x00754632
const LEAF_COLOR=0x005e8231
# Local visual scale only. Keep the six landing positions, stock and reach
# unchanged. Both spheres are scaled about the ground, including their heights.
const ACORN_SCALE=Ref(1.0)
const ACORN_SHAPE=(body_y=.08,body_radius=.087,cap_y=.14,cap_radius=.063)
include("tree_shape.jl")

# Model the stock as visible objects on the ground, on a shrub or on a tree.
# The foliage and bare trunk persist after picking. No count channel or label.
function plant_parts(f)
    x,z=Float64(f.x),Float64(f.z)
    bare=Ball[];crop=Ball[]
    if f.appearance=="ridged_shell"
        for (u,v) in ((-.10,.08),(.07,.02),(.02,-.13))
            push!(crop,Ball(x+u,.055,z+v,.108,0xffe1d6))
        end
    elseif f.appearance=="red_berry_cluster"
        push!(bare,Ball(x,.24,z,.365,0x387d37))
        for i in 0:5
            u,v=.39 .* sincosd(60i)
            push!(crop,Ball(x+u,.4,z+v,.094,isodd(i) ? 0xe92133 : 0xc2163d))
        end
        push!(crop,Ball(x,.59,z,.09,0xe92133))
    else
        oak=f.appearance=="brown_capped_ovoid"
        radius=oak ? .225 : .136
        if hasproperty(f,:tree_seed)
            shaped_tree!(bare,f,x,z,radius)
        else
            for y in .12:.16:1.32
                push!(bare,Ball(x,y,z,radius,STEM_COLOR))
            end
            push!(bare,Ball(x,1.64,z,.82,LEAF_COLOR))
        end
        for i in 0:5
            u,v=.78 .* sincosd(60i)
            if oak
                scale=ACORN_SCALE[]
                push!(crop,Ball(x+u,ACORN_SHAPE.body_y*scale,z+v,ACORN_SHAPE.body_radius*scale,0xd38230),
                    Ball(x+u,ACORN_SHAPE.cap_y*scale,z+v,ACORN_SHAPE.cap_radius*scale,0x6e3926))
            elseif hasproperty(f,:tree_seed)
                push!(crop,crown_fruit(bare,60i))
            else
                push!(crop,Ball(x+u,1.34,z+v,.102,0xed3424))
            end
        end
    end
    (;bare,crop)
end

# Tint the visible ground from the world's surface texture before reading
# the sensor. No terrain, dry-land function or world pose goes to decode.
function terrain!(image,p,heading,rays,dry,wear)
    sn,cs=sincosd(heading)
    colors=Dict{Tuple{Int,Int},UInt32}()
    @inbounds for i in eachindex(image.depth)
        image.rgb[i]==GRASS || continue
        r,_,f,_,_=rays[i]
        z=image.depth[i]
        x0=p[1]+z*(r*cs+f*sn)
        z0=p[2]+z*(f*cs-r*sn)
        k=(floor(Int,x0),floor(Int,z0))
        color=get(colors,k,0x00000000)
        if iszero(color)
            n=Main.LW.surface_wear(wear,k)
            color=!dry((k[1]+.5,k[2]+.5)) ? WATER : n>=10 ? BARE : n>0 ? WORN : GRASS
            colors[k]=color
        end
        image.rgb[i]=color
    end
end

# Per-pixel rays in the actor frame, dropping the duplicated inner strip.
function projection(width,turn)
    s,c=sincosd(turn)
    [begin
        x,y,z=Cam.ray((col-.5)/width,(row-.5)/(width÷2);hfov=PANEL.hfov,down=PANEL.down)
        right=x*c+z*s
        forward=z*c-x*s
        (right,y,forward,atand(right,forward),atand(y,hypot(right,forward)))
    end for row in 1:width÷2,col in 1:width]
end
const OPTICS=Dict(n=>map(t->projection(n,t),(-PANEL.yaw,PANEL.yaw)) for n in WIDTHS)

function panel_image(::Nothing,mesh,index,p,heading,width,parts)
    Cam.capture(mesh,p,heading,parts;width,hfov=PANEL.hfov,down=PANEL.down,eye=EYE,far=PANEL.far)
end

# Historical comparison cameras still expose the original material colours.
light_parts!(backend,parts)=parts
expose!(backend,image,p,heading,down,hfov,offset)=image

function visible_parts(plants,stock,people,a)
    parts=Ball[]
    for i in eachindex(plants)
        plant=plants[i]
        append!(parts,plant.bare)
        stock[i]>0 && append!(parts,plant.crop)
    end
    for (i,actor) in enumerate(Main.LW.IDS)
        actor==a && continue
        x,z=people[actor]
        push!(parts,Ball(x,.17,z,.158,0x654635),Ball(x,.38,z,.202,SHIRTS[i]),
            Ball(x,.635,z,.208,0xf1c38f))
    end
    light_parts!(BACKEND[],parts)
end

function render(mesh,plants,stock,people,a,p,yaw,width,dry,wear,backend=nothing,index=1)
    parts=visible_parts(plants,stock,people,a)
    ntuple(2) do side
        heading=yaw+(side==1 ? -PANEL.yaw : PANEL.yaw)
        image=panel_image(backend,mesh,2index-2+side,p,heading,width,parts)
        terrain!(image,p,yaw,OPTICS[width][side],dry,wear)
        expose!(backend,image,p,heading,PANEL.down,PANEL.hfov,(0,0))
    end
end

# Temporary visual prototypes, from the village material colours. Ranges
# rather than labels: another equally coloured object can be misrecognized.
const APP=("red_berry_cluster","brown_capped_ovoid","red_round_fruit","ridged_shell")
# Provisional size cues in LW units, independent of individual sites. The
# nearest skin of a patch is visible before its centre is within arm's reach.
const PATCH_RADIUS=(.49,.87,.89,.24)
@inline function rgbdiff(x,y)
    dr=Int(x>>16)-Int(y>>16)
    dg=Int((x>>8)&255)-Int((y>>8)&255)
    db=Int(x&255)-Int(y&255)
    dr*dr+dg*dg+db*db
end
@inline function appearance(c,h)
    h<.82 && (rgbdiff(c,0xe92133)<27^2 || rgbdiff(c,0xc2163d)<24^2) && return 1
    h<.24 && rgbdiff(c,0xd38230)<19^2 && return 2
    h>1 && rgbdiff(c,0xed3424)<22^2 && return 3
    h<.22 && rgbdiff(c,0xffe1d6)<19^2 && return 4
    .12<h<.81 && (rgbdiff(c,0xff7819)<19^2 || rgbdiff(c,0xffad13)<18^2 ||
        rgbdiff(c,0xffdc47)<16^2) && return 5
    if .16<h<.59
        for j in eachindex(SHIRTS)
            rgbdiff(c,SHIRTS[j])<16^2 && return 5+j
        end
    end
    0
end
function hue(c)
    r,g,b=Int(c>>16),Int((c>>8)&255),Int(c&255)
    max(r,g,b)-min(r,g,b)<38 ? "gray" : b>r && b>g ? "blue" :
        g>r ? "green" : r>2g ? "red" : "brown"
end

mutable struct Cluster
    kind::Int
    r::Float64
    f::Float64
    n::Int
    nearest::Float64
end
function accumulate!(rows,k,r,f)
    # Aggregate small, nearby fragments on the same visible plant.
    span=(.92,1.72,1.72,.46,.80,.45,.45,.45,.45)[k]
    for c in rows
        if k==c.kind && hypot(c.r-r,c.f-f)<span
            c.n+=1
            c.r+=(r-c.r)/c.n
            c.f+=(f-c.f)/c.n
            c.nearest=min(c.nearest,hypot(r,f))
            return
        end
    end
    push!(rows,Cluster(k,r,f,1,hypot(r,f)))
end

# Estimate the support point, using the angular centre and a conservative
# range from the nearest pixel plus the apparent kind's typical extent.
# No access to the plant's pose or to the world's pickup radius.
function estimate_patch!(c)
    c.kind<=length(PATCH_RADIUS) || return
    d=hypot(c.r,c.f)
    d>0 || return
    scale=(c.nearest+PATCH_RADIUS[c.kind])/d
    c.r*=scale
    c.f*=scale
end

# Only the local approach trial requests a floor layer. Keep projected
# samples in the owner's right/forward frame, with no instance identifiers.
function approach_surface()
    (;floor=NTuple{2,Float64}[],low=NTuple{2,Float64}[],upper=NTuple{2,Float64}[])
end

function decode(images;surface_probe=nothing)
    width=size(images[1].depth,2)
    dark=get(first(images),:dark,false)
    beacons=Cluster[]
    clusters=Cluster[]
    rays=fill(Inf,73)
    sampled=falses(73)
    fan=fill(Inf,13,3)
    colors=zeros(UInt32,13,3)
    surface=fill(Inf,5,3)
    soil=zeros(UInt32,5,3)
    clearance=fill(Inf,5)
    low=zeros(5)
    # One fused point cloud from the two overlapping exposures. Distance
    # is reconstructed from axial depth, not from scene object centres.
    @inbounds for side in 1:2
        image=images[side]
        lenses=OPTICS[width][side]
        for i in eachindex(image.depth)
            t=image.depth[i]
            t>0 || continue
            x,y,z,ang,el=lenses[i]
            (side==1 ? -90<=ang<0 : 0<=ang<=90) || continue
            r=x*t;f=z*t;h=EYE+y*t
            d=hypot(r,f)
            c=image.rgb[i]
            bin=round(Int,ang/2.5)+37
            # A patch of visible ground just in front of us cannot establish
            # that a whole dark corridor is clear.
            sampled[bin]|=!dark || d>=12.
            if h>1. && c==TORCH_FLAME
                accumulate!(beacons,5,r,f)
                continue
            end
            ground=abs(h)<.005 && c in (GRASS,BARE,WORN,WATER)
            if surface_probe!==nothing && d<=SURFACE_RANGE
                if ground
                    push!(c==WATER ? surface_probe.low : surface_probe.floor,(r,f))
                elseif STEP_OVER<h<HEAD && appearance(c,h)==0
                    # A canopy alone is weaker evidence of a ground obstacle.
                    push!(h<=EYE/2 ? surface_probe.low : surface_probe.upper,(r,f))
                end
            end
            if ground
                if d<=SURFACE_RANGE
                    j=round(Int,ang/45)+3
                    for (k,dist) in enumerate((1,2,4))
                        gap=hypot(d-dist,dist*deg2rad(ang-45*(j-3)))
                        if gap<.23dist && gap<surface[j,k]
                            surface[j,k]=gap
                            soil[j,k]=c
                        end
                    end
                end
                c!=WATER && continue
            end
            kind=d<=12 ? appearance(c,h) : 0
            kind>0 && accumulate!(clusters,kind,r,f)
            kind>5 && continue
            if h>.10 && d<=48 && abs(ang-15round(ang/15))<=6
                j=round(Int,ang/15)+7
                k=round(Int,el/15)+1
                if 1<=k<=3 && abs(el-15*(k-1))<=4 && d<fan[j,k]
                    fan[j,k]=d;colors[j,k]=c
                end
            end
            # Only observed surfaces can restrict a stride. Other residents
            # are handled separately by contact steering. A low crop need
            # not be a solid barrier. No invisible clearance query here.
            if .49<=h<=HEAD && d<=12 && kind==0
                rays[bin]=min(rays[bin],d)
            end
            if d<1.75 && (ground || (STEP_OVER<h<HEAD && kind==0))
                for j in 1:5
                    a=45*(j-3)
                    along=f*cosd(a)+r*sind(a)
                    across=r*cosd(a)-f*sind(a)
                    along>0 && abs(across)<.2 || continue
                    clearance[j]=min(clearance[j],along-sqrt(.04-across^2))
                    if along<1 && STEP_OVER<h<.49
                        low[j]=max(low[j],h)
                    end
                end
            end
        end
    end
    foreach(estimate_patch!,clusters)
    obs=(;clusters,rays,sampled,fan,colors,soil,clearance,low)
    hasproperty(first(images),:dark) ? (;obs...,dark,beacons) : obs
end
include("channels.jl")
include("sensor.jl")
end
