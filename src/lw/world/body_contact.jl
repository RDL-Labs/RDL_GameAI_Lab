# Opt-in four-house experiment. Each proposal is a planar velocity over one
# LW second. Resolve a common clock, never a sequence of already moved peers.
module BodyContact
dot2(a,b)=a[1]*b[1]+a[2]*b[2]
const STILL=(0.,0.)

# Earliest inward crossing of the diameter, including tunnelling between
# separate endpoints. Tangent, resting contact and separation exert no load.
function crossing(p,v,duration,diameter,tol)
    gap=hypot(p...)-diameter
    gap >= -tol || throw(ArgumentError("overlapping bodies at start of segment"))
    closing=-dot2(p,v)
    closing>tol*diameter || return Inf
    vv=dot2(v,v)
    c=max(0.,gap)*(gap+2diameter)
    disc=closing^2-vv*c
    disc>eps(max(closing^2,vv*c)) || return Inf
    t=c/(closing+sqrt(disc))
    t<=duration+tol ? min(t,duration) : Inf
end

# Only the inward component is lost. A stationary body is never displaced.
# At a second blocking surface the remaining slide is conservatively clipped.
function solve(points,velocities,diameter;clear=(i,p,q)->true)
    n=length(points)
    n==length(velocities) && diameter>0 || throw(ArgumentError("body contact inputs"))
    p=Tuple{Float64,Float64}[x for x in points]
    v=Tuple{Float64,Float64}[x for x in velocities]
    # Bound round-off in position differences, even far from the origin.
    tol=64eps(max(diameter,maximum(x->hypot(x...),p;init=1.)))
    sliding=falses(n)
    impacts=NamedTuple[]
    times=[0.]
    paths=[[point] for point in p]
    travel=zeros(n)
    while last(times)<1
        remaining=1-last(times)
        next=Inf
        hits=Tuple{Int,Int}[]
        for i in 1:n-1, j in i+1:n
            t=crossing(p[j].-p[i],v[j].-v[i],remaining,diameter,tol)
            isfinite(t) || continue
            if t<next-tol
                empty!(hits)
            end
            next=min(t,next)
            t<=next+tol && push!(hits,(i,j))
        end
        dt=min(next,remaining)
        if dt>0
            push!(times,dt==remaining ? 1. : last(times)+dt)
            for i in 1:n
                p[i]=p[i].+dt.*v[i]
                push!(paths[i],p[i])
                travel[i]+=dt*hypot(v[i]...)
            end
        end
        isempty(hits) && break
        # All simultaneous contacts see the same incoming velocities.
        correction=copy(v)
        clipped=falses(n)
        for (i,j) in hits
            offset=p[j].-p[i]
            normal=offset./hypot(offset...)
            speed=dot2(v[i].-v[j],normal)
            push!(impacts,(;i,j,at=last(times),normal,speed))
            for (k,axis) in ((i,normal),(j,.-normal))
                inward=dot2(v[k],axis)
                inward>0 || continue
                slide=v[k].-inward.*axis
                target=p[k].+(1-last(times)).*slide
                correction[k]=sliding[k] || clipped[k] || !clear(k,p[k],target) ? STILL : slide
                clipped[k]=true
            end
        end
        sliding .|= clipped
        v=correction
    end
    (;times,paths,travel,impacts)
end
end
