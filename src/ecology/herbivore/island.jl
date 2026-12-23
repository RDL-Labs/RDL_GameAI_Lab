# Optional static LW terrain. The sea is a different physical surface from
# the swimmable river. No steering, goal or danger signal is added here.
const OCEAN=UInt8(6)
const ISLAND_COAST=(
    # Fraction of the shorter half-extent. Leave a continuous ocean border.
    inner=.58,outer=.96,samples=4096,
    # Frequency around the island, relative amplitude, phase (radians).
    waves=((2,1.,.6),(3,.84,2.1),(5,.53,-.7),(7,.36,.9),(11,.26,1.7),
           (17,.16,.2),(29,.11,2.4),(47,.078,-.5),(79,.053,1.2),
           (131,.036,.4),(223,.024,-2.1),(359,.014,1.3)))

function mark_ocean!(w)
    coast=ISLAND_COAST
    half=min(w.xmax-w.xmin,w.zmax-w.zmin)/2
    cx,cz=(w.xmin+w.xmax)/2,(w.zmin+w.zmax)/2
    inner,outer=half*coast.inner,half*coast.outer
    radii=[sum(amp*sinpi(2freq*i/coast.samples+phase/pi) for (freq,amp,phase) in coast.waves)
           for i in 0:coast.samples-1]
    lo,hi=extrema(radii)
    radii .= inner .+ (radii .- lo).*((outer-inner)/(hi-lo))
    push!(radii,first(radii))
    for k in eachindex(w.material)
        x,z=center(w,k)
        dx,dz=x-cx,z-cz
        r2=dx^2+dz^2
        r2<=inner^2 && continue
        if r2<outer^2
            u=mod(atan(dz,dx)/(2pi),1.)*coast.samples
            j=min(floor(Int,u),coast.samples-1)
            radius=radii[j+1]+(u-j)*(radii[j+2]-radii[j+1])
            r2<=radius^2 && continue
        end
        w.material[k]=OCEAN
    end
    # All island edges must be sea. Rectangular maps never contain OCEAN.
    @assert first(w.material)==OCEAN
    filter!(w.obstacles) do o
        ocean_clear(w,(o.x,o.z),(o.x,o.z),o.radius)
    end
end

# The first cell is always open sea on an island. This cheap negative test
# leaves the World layout and existing rectangular checkpoints unchanged.
island_world(w)=w isa World && first(w.material)==OCEAN

# Clip a segment to a cell expanded by the body's clearance. Endpoints alone
# would allow a diagonal step across the corner of a bay.
function ocean_interval(origin,delta,lo,hi)
    if iszero(delta)
        return lo<=origin<=hi ? (0.,1.) : (1.,0.)
    end
    minmax((lo-origin)/delta,(hi-origin)/delta)
end
function ocean_clear(w,p,q,margin)
    island_world(w) || return true
    ocean_grid_clear(w,p,q,margin)
end

# Also used by LW's clipped coastal districts, whose first cell can be land.
function ocean_grid_clear(w,p,q,margin)
    xlo,xhi=minmax(p[1],q[1])
    zlo,zhi=minmax(p[2],q[2])
    stride=w.cellsize
    ix0=max(1,ceil(Int,(xlo-margin-w.xmin)/stride))
    iz0=max(1,ceil(Int,(zlo-margin-w.zmin)/stride))
    ix1=min(w.nx,1+floor(Int,(xhi+margin-w.xmin)/stride))
    iz1=min(w.nz,1+floor(Int,(zhi+margin-w.zmin)/stride))
    for iz in iz0:iz1, ix in ix0:ix1
        w.material[ix+(iz-1)*w.nx]==OCEAN || continue
        x=w.xmin+(ix-1)*stride
        z=w.zmin+(iz-1)*stride
        xstart,xend=ocean_interval(p[1],q[1]-p[1],x-margin,x+stride+margin)
        zstart,zend=ocean_interval(p[2],q[2]-p[2],z-margin,z+stride+margin)
        max(0.,xstart,zstart)<=min(1.,xend,zend) && return false
    end
    true
end
