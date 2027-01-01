# Short-horizon planning in the observer's horizontal (right,forward) frame.
# No scene, object identities, collision oracle or goal coordinates from LW.
const ApproachPoint=NTuple{2,Float64}
approach_length(p)=hypot(p...)
approach_dot(p,q)=p[1]*q[1]+p[2]*q[2]

# Clearance of a whole swept segment. A close surface behind the start
# does not forbid a step away from it.
function approach_gap(points,a,v,d2)
    gap2=Inf
    for p in points
        delta=p.-a
        along=approach_dot(delta,v)
        along<=0 && continue
        offset=delta.-min(along/d2,1.).*v
        gap2=min(gap2,approach_dot(offset,offset))
    end
    sqrt(gap2)
end

function approach_edge(surface,a,b,radius,span,effort,rules)
    v=b.-a
    d2=approach_dot(v,v)
    d2>0 || return nothing
    gap=approach_gap(surface.low,a,v,d2)
    gap>=radius || return nothing
    # Charge for little margin, foliage/overhangs and missing floor evidence.
    # Unknown space is traversable in imagination, never certified as free.
    tight=max(0.,2-gap/radius)^2
    overhead=approach_gap(surface.upper,a,v,d2)<radius
    middle=a.+v./2
    seen=any(p->approach_dot(p.-middle,p.-middle)<=radius^2,surface.floor)
    distance=sqrt(d2)
    ticks=max(1,ceil(Int,(distance-8eps(distance))/span))
    risk=distance*(tight+rules.upper*overhead+rules.unknown*!seen)
    cost=distance+risk+rules.work*span*effort*ticks
    (;distance,ticks,risk,cost,gap)
end

# Link cross-sections of the apparent corridor. Each node keeps the cheapest
# complete prefix, so a lateral step can win even with less immediate progress.
# A point goal (door) needs a complete chain. For an interaction area,
# also expose feasible prefixes so their terminal positions can compete.
function approach_chain(surface,goal,radius,span,effort,H,rules;prefixes=nothing)
    distance=approach_length(goal)
    distance<=rules.tolerance*radius && return (;points=ApproachPoint[],cost=0.,ticks=0,risk=0.)
    spacing=max(2radius,span)
    layers=ceil(Int,distance/spacing)
    if prefixes!==nothing
        # Sample within long running strides too, at body-scale resolution.
        layers=max(layers,ceil(Int,distance/(2radius)))
    end
    if layers==1 && approach_edge(surface,(0.,0.),goal,radius,span,effort,rules)===nothing
        layers=2
    end
    width=ceil(Int,spacing*(1+clamp(H,0.,1.))/radius)
    lateral=(goal[2],-goal[1])./distance
    start=(;point=(0.,0.),cost=0.,ticks=0,risk=0.,points=ApproachPoint[])
    previous=[start]
    for layer in 1:layers
        next=empty(previous)
        centre=goal.*(layer/layers)
        for i in (layer==layers ? (0:0) : (-width:width))
            point=centre.+(i*radius).*lateral
            choice=relational_best(previous) do node
                edge=approach_edge(surface,node.point,point,radius,span,effort,rules)
                edge===nothing && return nothing
                merge(relational_transition(0.,-node.cost;cost=edge.cost),(;edge))
            end
            choice===nothing && continue
            prior,edge=choice.candidate,choice.field.edge
            push!(next,(;point,cost=-choice.field.expected,ticks=prior.ticks+edge.ticks,
                risk=prior.risk+edge.risk,points=push!(copy(prior.points),point)))
        end
        isempty(next) && return nothing
        prefixes===nothing || append!(prefixes,next)
        previous=next
    end
    only(previous)
end
