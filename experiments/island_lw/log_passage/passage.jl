# Isolated B5 counterfactual. No access to the stage, object labels, future
# track or collision checker. One previously observed obstruction, flat ground.
using JSON3, Statistics
const D=Dict{String,Any}
const B5_TIME_US=5_000_000 # standalone frame, overridden for multi-frame replay
check(ok,message)=ok || error(message)
include("../../../src/lw/decision/basic_loop.jl")
include("../../../src/lw/decision/relational_gradient.jl")

# Probe settings only. Length is in drawing units. A distance of 1 at usual
# walking pace costs 1 walk-equivalent and takes 1 second. Not human calories.
const TEST=(
    body_height=1.50, foot_half_length=.13, margin=.099, goal=4.25,
    seconds_price=.10, horizon=10., seed=20261009, repetitions=4096,
    # Assumed scales relative to stature, not cutoffs. Delay is extra seconds
    # per unit of the crossing at unit difficulty, including setup and landing.
    modes=(
        (key="step", up=.30, span=.65, energy=(1.5,3.),delay=1.),
        (key="jump", up=.50, span=1.10, energy=(3.,6.),delay=.6),
        (key="climb",up=.85, span=1.20, energy=(5.,10.),delay=3.),
    )
)

# Local analogue of villageEyeProbe.measure for the straight body corridor.
function frontal_gap(p,radius)
    x,z=p[3],p[5]
    abs(x)>radius || z<=0 ? Inf : max(0.,z-sqrt(max(0.,radius^2-x^2)))
end

function observe_barrier(pixels,radius,goal;with_pixels=false)
    isempty(pixels) && return nothing
    seed=argmin(p->frontal_gap(p,radius),pixels)
    front=frontal_gap(seed,radius)
    front<goal || return nothing
    # Adjacent image samples with no large depth discontinuity. The torso
    # radius sets the depth tolerance; a second, disconnected patch is not
    # folded into the obstacle merely because it is at a similar height.
    coord(p)=(Int(p[1]),Int(p[2]))
    unseen=Dict(coord(p)=>p for p in pixels)
    cluster=[pop!(unseen,coord(seed))]
    cursor=1
    while cursor<=length(cluster)
        p=cluster[cursor]
        u,v=coord(p)
        for uv in ((u-1,v),(u+1,v),(u,v-1),(u,v+1))
            q=get(unseen,uv,nothing)
            q===nothing && continue
            abs(q[5]-p[5])<=radius || continue
            push!(cluster,pop!(unseen,uv))
        end
        cursor+=1
    end
    # The far face is occluded. A rounded cross-section is a hypothesis:
    # reflect each observed front half in the travel direction. Use the
    # median over the central body strip, not the full lateral span.
    columns=Dict{Int,Vector{Float64}}()
    for p in cluster
        abs(p[3])<=radius || continue
        push!(get!(columns,Int(p[1]),Float64[]),p[5])
    end
    depths=[2*(maximum(z)-minimum(z)) for z in values(columns) if length(z)>1]
    isempty(depths) && return nothing # unknown thickness is not zero thickness
    depth=median(depths)
    depth>0 || return nothing
    left,right=extrema(p->p[3],cluster)
    near,crest=extrema(p->p[5],cluster)
    height=maximum(p->p[4],cluster)
    shape=(;left,right,near,far=crest+depth/2,height,depth,front,
           samples=length(cluster),columns=length(depths))
    with_pixels ? (;shape,cluster) : shape
end

function route_estimate(key,points,energy,seconds,success,span,multiplier,difficulty,transition=nothing;at_us=B5_TIME_US)
    distance=sum(hypot(b[1]-a[1],b[2]-a[2]) for (a,b) in zip(points,Iterators.drop(points,1)))
    change=transition===nothing ? nothing : transition(key,points)
    costs=change===nothing ? (energy=energy,time=TEST.seconds_price*seconds) :
        (energy=energy,time=TEST.seconds_price*seconds,transition=change.cost)
    # Whole segment to the same destination. If an attempt fails, the same
    # span is still outstanding. Price the missing progress at ordinary pace
    # as a lower bound; no free completion, injury penalty or prescribed retry.
    missing=span*(1+TEST.seconds_price)
    model=OutcomeForecast("B",at_us,TEST.horizon,:walk_equivalent,
        (OutcomeBranch(:passed,success),OutcomeBranch(:short,1-success;losses=(progress=missing,)));
        costs)
    value=outcome_value(model)
    route=(;key,points,distance,energy,seconds,success,span,multiplier,difficulty,
           progress_loss=value.loss,score=value.net)
    change===nothing ? route : (;route...,change,total_energy=energy+change.cost)
end

function over_estimate(mode,obstacle,stature,goal,energy_enabled,transition=nothing;at_us=B5_TIME_US)
    span=obstacle.depth+2*TEST.foot_half_length
    # Relative lift and required horizontal clearance both increase difficulty.
    # No special height interval selects a particular action.
    difficulty=hypot(obstacle.height/(stature*mode.up),span/(stature*mode.span))
    success=1/(1+difficulty^4)
    low,high=mode.energy
    multiplier=energy_enabled ? low+(high-low)*(1-success) : 1.
    # Ordinary walking before and after. Replace, never add a second walking
    # charge for the crossed part. This local model has no per-tick intensity cap.
    energy=goal+span*(multiplier-1)
    seconds=goal+span*mode.delay*difficulty
    route_estimate(mode.key,[(0.,0.),(0.,goal)],energy,seconds,success,span,multiplier,difficulty,transition;at_us)
end

function around_estimate(side,obstacle,radius,goal,transition=nothing;at_us=B5_TIME_US)
    # Corners of the observed footprint padded for this body's width and the
    # same lateral uncertainty used in B's previous walking probe.
    pad=radius+TEST.margin
    x=side=="left" ? obstacle.left-pad : obstacle.right+pad
    z1,z2=obstacle.near-pad,obstacle.far+pad
    0<z1<z2<goal || throw(ArgumentError("no room for this local detour"))
    points=[(0.,0.),(x,z1),(x,z2),(0.,goal)]
    distance=hypot(x,z1)+(z2-z1)+hypot(x,goal-z2)
    route_estimate(side,points,distance,distance,1.,0.,1.,0.,transition;at_us)
end

function passage_estimates(obstacle,radius;stature=TEST.body_height,goal=TEST.goal,
                           energy_enabled=true,transition=nothing,at_us=B5_TIME_US)
    stature>0 && obstacle.height>0 && obstacle.depth>0 || throw(ArgumentError("invalid dimensions"))
    estimates=[over_estimate(m,obstacle,stature,goal,energy_enabled,transition;at_us) for m in TEST.modes]
    append!(estimates,[around_estimate(side,obstacle,radius,goal,transition;at_us) for side in ("left","right")])
end

function passage_choices(loop,estimates,keys=[e.span>0 ? :over : :around for e in estimates])
    candidates=[D("method"=>e.key,"question"=>"walk_segment","priority"=>e.score) for e in estimates]
    # Compare the best prospect of crossing with the best prospect of walking
    # around. Three crossing variants must not buy a third vote against two.
    raw=method_distribution(loop,candidates)
    probs=relational_candidate_distribution(loop,candidates,keys)
    for (candidate,p,q) in zip(candidates,raw,probs)
        candidate["observation_log_prior"]=log(q/p)
    end
    (;candidates,probs,keys)
end

function compare_passage(obstacle,radius,label;stature=TEST.body_height,
                         goal=TEST.goal,energy_enabled=true,transition=nothing)
    obstacle===nothing && return nothing
    estimates=passage_estimates(obstacle,radius;stature,goal,energy_enabled,transition)
    loop=BasicLoop("walk_segment";probabilistic=true,seed=TEST.seed)
    (;candidates,probs,keys)=passage_choices(loop,estimates)
    @assert method_distribution(loop,candidates)≈probs
    counts=zeros(Int,length(candidates))
    for trial in 1:TEST.repetitions
        pick=choose_method!(loop,candidates,trial)
        counts[findfirst(e->e.key==pick["method"],estimates)]+=1
        # A choice is not a physical attempt or evidence of reaching home.
        resolve_method!(loop,trial,nothing,nothing;creditable=false)
    end
    @assert loop.trial===nothing && all(n->iszero(n.H)&&iszero(n.reward),values(loop.methods))
    options=[(;e...,probability=p,count=n) for (e,p,n) in zip(estimates,probs,counts)]
    cross=sum(p for (p,k) in zip(probs,keys) if k==:over)
    (;label,obstacle.height,ratio=obstacle.height/stature,energy_enabled,
     cross,detour=1-cross,options)
end

function run_passage(input)
    @assert input.scene.actor=="B" && input.scene.sec==5 && input.scene.trial=="return"
    @assert input.width==128 && input.height==64
    (;radius)=input
    (;goal,body_height)=TEST
    obstacle=observe_barrier(input.pixels,radius,goal)
    obstacle===nothing && error("insufficient evidence for crossing comparison")
    rows=[compare_passage(merge(obstacle,(height=obstacle.height*factor,)),radius,label)
          for (label,factor) in (("半分",.5),("観測値",1.),("1.5倍",1.5))]
    push!(rows,compare_passage(obstacle,radius,"追加消費なし";energy_enabled=false))
    (;rules=TEST,body_height,radius,goal,obstacle,rows)
end
