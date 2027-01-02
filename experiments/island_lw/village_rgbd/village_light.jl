# 3DEN. World clock, light sources, and obstruction tests stop here.
# No light coordinates, world bearings or object identities go into the IN.
module VillageLight
using JSON3
import Main: LW, VillageGodot, RGBDCamera as Cam, VillageEyes as Eyes

const CONFIG=JSON3.read(read(joinpath(@__DIR__,"../../../godot/four-houses/lighting.json")))
const FIRE_COLORS=(0x00ff7819,0x00ffad13,0x00ffdc47,0x00fff5a1)
const SHAPE_ONLY=0x00505763
const WARM=(1.,.68,.33)
const POST=0x00573826

# Direction from a surface towards the sun in LW (+x east, +z north).
rgb8(s)=parse(UInt32,s;base=16)
channels(c)=ntuple(i->Float64((c>>(8*(3-i)))&255)/255,3)
# A game calendar tied to world days, not to a resident's age or session.
# Each night keeps a single moon phase. No ephemeris, weather or activity rule.
const LUNATION=Int(CONFIG.moon.period_days)
const DETAIL_RANGE=12. # Same unaided colour boundary as VillageEyes.decode.
moon_age(day)=mod(day-1,LUNATION)
moon_fraction(day)=(1-cospi(2moon_age(day)/LUNATION))/2

function sky_tint(dark,bright,fraction)
    rgb=UInt32(0)
    for shift in (16,8,0)
        a=Int((dark>>shift)&255)
        b=Int((bright>>shift)&255)
        rgb=(rgb<<8)|round(UInt32,a+(b-a)*fraction)
    end
    rgb
end

function daylight(phase,day=1)
    p=CONFIG.phases[phase]
    sn,cs=sincosd(p.azimuth)
    up,flat=sincosd(p.elevation)
    dark=phase==:below_horizon
    m=CONFIG.moon
    fraction=dark ? moon_fraction(day) : 0.
    sky=dark ? sky_tint(rgb8(m.new_sky),rgb8(p.sky),fraction) : rgb8(p.sky)
    ambient_level=dark ? m.new_ambient+(p.ambient-m.new_ambient)*fraction : p.ambient
    # The old unlit human range is now the upper limit under a full moon.
    full=LW.AmbientVision.range_factor(:human,0.)
    unaided=dark ? m.new_range+(full-m.new_range)*fraction : 1.
    (;phase,dark,sky,fraction,unaided,age=dark ? moon_age(day) : 0,
        direction=(sn*flat,up,cs*flat),
        ambient=channels(rgb8(p.ambient_color)).*ambient_level,
        sunlight=channels(rgb8(p.sun_color)).*p.sun)
end

# The replay has a snapshot of the default layout. In a running world,
# generate the visible non-solid fixtures from LW's actual torch placement.
function torch_parts(torches,lit)
    parts=Cam.Ball[]
    for t in torches
        # Only the burner and the flame have an optical footprint in this
        # approximation. Decorative shafts in the replay are non-solid:
        # a chain of ball depths would create a spurious wall in the doorway.
        push!(parts,Cam.Ball(t.x,t.height-.09,t.z,t.radius,POST))
        if lit
            push!(parts,Cam.Ball(t.x,t.height,t.z,t.radius,Eyes.TORCH_FLAME))
            push!(parts,Cam.Ball(t.x,t.height+t.radius,t.z,.58t.radius,Eyes.TORCH_FLAME))
        end
    end
    parts
end

# A ray to any point of a unit square is within half the diagonal of
# the ray to its centre (linearly interpolate the endpoint displacement).
# Cull only impossible shadows, preserving the order and exact LW test.
# Index the small light discs, never the extent of the world.
function light_tiles(field::LW.LocalLightingField)
    tiles=Dict{Tuple{Int,Int},typeof(field)}()
    margin=sqrt(.5)+1e-6
    for (i,e) in enumerate(field.emitters)
        x,z=e.position
        r=sqrt(e.radius_squared)
        for u in floor(Int,x-r):floor(Int,x+r), v in floor(Int,z-r):floor(Int,z+r)
            centre=(u+.5,v+.5)
            hypot(centre[1]-x,centre[2]-z)>r+margin && continue
            tile=get!(tiles,(u,v)) do
                LW.LocalLightingField(similar(field.emitters,0),field.occluders,similar(field.by_light,0))
            end
            push!(tile.emitters,e)
            push!(tile.by_light,filter(field.by_light[i]) do o
                LW.RDLMigrationProbe.segment_hit(e.position,centre,o.circle,margin)
            end)
        end
    end
    tiles
end
light_tiles(::Nothing)=nothing

function sync!(camera,clock,world_us,field,torches,home;mode=:all)
    mode in (:all,:hearth,:off) || throw(ArgumentError("lighting mode"))
    sun=LW.sun_state(clock,world_us)
    phase=sun.position
    state=camera.lighting
    if state!==nothing && state.original===field && state.sky.phase==phase && state.mode==mode
        if phase==:below_horizon && state.sky.age!=moon_age(sun.day)
            # A resumed run can jump directly from one night to another.
            camera.lighting=merge(state,(sky=daylight(phase,sun.day),))
            return camera.lighting
        end
        return state
    end
    centre=(Float64(home[1]),Float64(home[2]))
    # The two controlled comparisons remove lights but keep every occluder.
    active=if mode==:off || field===nothing
        nothing
    elseif mode==:hearth
        LW.LocalLightingField(filter(e->e.position==centre,field.emitters),field.occluders)
    else
        field
    end
    camera.lighting=(;original=field,tiles=light_tiles(active),centre,mode,sky=daylight(phase,sun.day),
        parts=torch_parts(torches,mode==:all))
end

function Eyes.light_parts!(camera::VillageGodot.Renderer,parts)
    state=camera.lighting
    state===nothing || append!(parts,state.parts)
    parts
end

# Approximate a surface normal from two adjacent depth differences. On a
# silhouette use diffuse ambient instead of bridging the depth discontinuity.
@inline function incidence(z,zn,ze,ray,step,sd,cd,sun)
    dz=zn-z
    dx=ze-z
    (abs(dx)>.15z || abs(dz)>.15z) && return 0.
    # Camera coordinates, positive y up. Down one row is -step in y.
    u=ray[1]
    v=ray[2]*cd+ray[3]*sd
    nx=dx*zn
    ny=-dz*ze
    nz=-step*ze*zn-nx*u-ny*v
    max(0.,(nx*sun[1]+ny*sun[2]+nz*sun[3])/sqrt(nx*nx+ny*ny+nz*nz))
end

@inline function shaded(c,gain)
    # Inexpensive gamma ~2 conversion for the displayed sRGB exposure.
    rgb=UInt32(0)
    for channel in 1:3
        n=Int((c>>(8*(3-channel)))&255)
        value=clamp(round(Int,n*sqrt(gain[channel])),0,255)
        rgb=(rgb<<8)|UInt32(value)
    end
    rgb
end

function expose(state,image,p,heading,down,hfov,offset)
    (;sky,tiles,mode,centre)=state
    (;rgb,depth)=image
    rows,width=size(depth)
    light_rgb=similar(rgb)
    sy,cy=sincosd(heading)
    sd,cd=sincosd(down)
    extent=tand(hfov/2)
    sx,up,sz=sky.direction
    f=sx*sy+sz*cy
    sun=(sx*cy-sz*sy,up*cd+f*sd,f*cd-up*sd)
    # Never read a previously darkened neighbour to infer a surface normal.
    @inbounds for col in 1:width, row in 1:rows
        t=Float64(depth[row,col])
        if !(t>0)
            light_rgb[row,col]=sky.sky
            rgb[row,col]=0
            continue
        end
        ray=Cam.pixel_ray(col,row,width,extent,sd,cd,offset)
        x,z=(ray[1]*cy+ray[3]*sy)*t,(ray[3]*cy-ray[1]*sy)*t
        wx,wz=p[1]+x,p[2]+z
        d2=x*x+z*z
        c=rgb[row,col]
        hearth=c in FIRE_COLORS && abs(wx-centre[1])<.6 && abs(wz-centre[2])<.6
        if hearth && mode==:off
            # Static flame triangles remain in the comparison mesh. Do
            # not invent a distant background measurement behind them.
            rgb[row,col]=0
            depth[row,col]=0
            light_rgb[row,col]=sky.sky
            continue
        end
        if hearth || c==Eyes.TORCH_FLAME
            # Only actual depth-tested flame pixels are self luminous.
            light_rgb[row,col]=c
            continue
        end
        # LW uses the brightest unobstructed local light, not their sum.
        local_light=if sky.phase==:high || tiles===nothing
            0.
        else
            tile=get(tiles,(floor(Int,wx),floor(Int,wz)),nothing)
            LW.local_illumination(tile,(wx,wz),0.)
        end
        if sky.dark
            # Moonlight sets the background. Nearby fire can restore full detail.
            reach=sky.unaided+(1-sky.unaided)*local_light
            if d2>(Eyes.PANEL.far*reach)^2
                depth[row,col]=0
                rgb[row,col]=0
                light_rgb[row,col]=sky.sky
                continue
            end
            # Far silhouettes have depth but no usable colour for identifying
            # a face, food, ground material or bark. The detailed channels
            # use the same 12 LW daylight range as Eyes.decode.
            if d2>(DETAIL_RANGE*reach)^2
                rgb[row,col]=SHAPE_ONLY
                c=SHAPE_ONLY
            end
        end
        cosine=sky.dark ? 0. : incidence(t,depth[min(row+1,rows),col],
            depth[row,min(col+1,width)],ray,2extent/width,sd,cd,sun)
        gain=sky.ambient .+ sky.sunlight.*cosine .+ WARM.*local_light
        light_rgb[row,col]=shaded(c,gain)
    end
    # The recognizer uses colour-constant RGB of resolved pixels only.
    # Keep the visible, shaded exposure separately for the observer.
    (;rgb,depth,light_rgb,sky.dark)
end

function Eyes.expose!(camera::VillageGodot.Renderer,image,p,heading,down,hfov,offset)
    state=camera.lighting
    state===nothing ? image : expose(state,image,p,heading,down,hfov,offset)
end
end
