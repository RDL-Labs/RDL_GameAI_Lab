# A local counterfactual, not a new LW action. Reuse the normal forecast and selection loop.
using JSON3
const D=Dict{String,Any}
check(ok,message)=ok || error(message)
include("../../../src/lw/decision/basic_loop.jl")
include("../../../src/lw/decision/relational_gradient.jl")

# Test inputs only. No relationship, gait or contact history was recorded for B.
# Distances use the illustrated village, not metres. Utility is in walking-distance units.
const RULES=(
    bonds=(0.,.25,1.,4.), resistance=.02, fragility=1.,
    # Paw centres ±.137 and half-width .099 in residents.js. Sweep the span,
    # not the torso or simulated individual footprints. A stem has radius .032.
    foot_half=.137+.099, recalled_radius=.032, uncertainty=.099,
    # Bright, pale, low patch prototype on this daylight image (sRGB8).
    pale_min=(200,200,145),
    # One and three angular bins of the camera test respectively.
    goals=(0,6), bend=18,
    horizon=6., # seconds, enough for the longer 5.26-unit path at one unit/second
    seed=20261009, repetitions=4096
)
const METHODS=("left","straight","right")
const XY=NTuple{2,Float64}

function observed_patch(pixels)
    # Same patch, not a count of individuals. No projected stem or target identity.
    XY[(p[6],p[8]) for p in pixels if all(p[i+2]>=RULES.pale_min[i] for i in 1:3)]
end

distance(a,b)=hypot(a[1]-b[1],a[2]-b[2])
function segment_gap(p,a,b)
    dx=b[1]-a[1];dz=b[2]-a[2]
    span=dx^2+dz^2
    span==0 && return distance(p,a)
    t=clamp(((p[1]-a[1])*dx+(p[2]-a[2])*dz)/span,0.,1.)
    distance(p,(a[1]+t*dx,a[2]+t*dz))
end
path_gap(p,points)=minimum(segment_gap(p,a,b) for (a,b) in zip(points,Iterators.drop(points,1)))

function local_path(reach,goal,bend)
    # All three routes end at the same point, including the second half of the detour.
    # Use only the recorded span as the local goal. No future positions as observations.
    side=(cosd(goal),-sind(goal))
    finish=(reach*sind(goal),reach*cosd(goal))
    middle=(finish .+ (reach*tand(bend)).*side)./2
    points=((0.,0.),middle,finish)
    (;points,length=distance(points[1],middle)+distance(middle,finish))
end
const BENDS=(-RULES.bend,0,RULES.bend)
local_paths(reach,goal)=map(bend->local_path(reach,goal,bend),BENDS)

function contact_from_gap(gap;foot_half=RULES.foot_half,uncertainty=RULES.uncertainty)
    # Ordinary pace assumes a uniform error of ± one paw half-width.
    clearance=gap-foot_half-RULES.recalled_radius
    clamp(.5-clearance/(2*uncertainty),0.,1.)
end
function expected_contact(points,patch;kwargs...)
    isempty(patch) && return nothing
    # A patch can be damaged once; more pixels do not multiply its value.
    contact_from_gap(minimum(path_gap(p,points) for p in patch);kwargs...)
end

function forecast(path,contact,bond;resistance=RULES.resistance,fragility=RULES.fragility,
                  extra_time_cost=0.,horizon=RULES.horizon)
    contact===nothing && return nothing # lack of evidence is not a zero-cost clear path
    @assert 0<=contact<=1 && 0<=fragility<=1 && bond>=0 && resistance>=0
    # One branch cost for walking through; an independent loss for damaging the patch.
    # Arrival benefit is common. No additional reward, parent H or failure adjustment.
    estimate=OutcomeForecast("B",3_000_000,horizon,:walk_equivalent,
        (OutcomeBranch(:contact,contact;losses=(damage=bond*fragility,)),
         OutcomeBranch(:clear,1-contact));costs=(travel=path.length,drag=resistance*contact,
                                                delay=extra_time_cost))
    value=outcome_value(estimate)
    (drag=estimate.costs.drag,damage=value.loss,net=value.net)
end

function compare_paths(paths,patch,bond;resistance=RULES.resistance,fragility=RULES.fragility)
    isempty(patch) && return nothing
    estimates=map(path->forecast(path,expected_contact(path.points,patch),bond;resistance,fragility),paths)
    candidates=[D("method"=>name,"question"=>"walk_segment","priority"=>estimate.net)
        for (name,estimate) in zip(METHODS,estimates)]
    loop=BasicLoop("walk_segment";probabilistic=true,seed=RULES.seed)
    probabilities=method_distribution(loop,candidates)
    (;estimates,candidates,probabilities)
end

# World audit only. A different branch never inherits broken stems from another.
# A touching stem can be flattened, but does not block completion of this segment.
function verify_path(points,stems;foot_half=RULES.foot_half)
    [i for (i,stem) in enumerate(stems) if path_gap(stem,points)<=foot_half+stem[3]]
end

function replay_choices(candidates)
    # Replay the same draw stream for each condition. No memory or RNG from the recording.
    loop=BasicLoop("walk_segment";probabilistic=true,seed=RULES.seed)
    names=[c["method"] for c in candidates]
    counts=zeros(Int,length(candidates))
    for trial in 1:RULES.repetitions
        pick=choose_method!(loop,candidates,trial)
        counts[findfirst(==(pick["method"]),names)]+=1
        # No post-contact perception recorded; a local move cannot resolve the parent.
        resolve_method!(loop,trial,true,nothing;creditable=false)
    end
    @assert loop.trial===nothing && all(n->iszero(n.H)&&iszero(n.reward),values(loop.methods))
    counts
end

function scenario(patch,reach,angle,stems)
    routes=local_paths(reach,angle)
    predictions=[compare_paths(routes,patch,bond) for bond in RULES.bonds]
    paths=map(routes) do path
        contacts=verify_path(path.points,stems)
        (;path...,contact=expected_contact(path.points,patch),hit=length(contacts),contacts)
    end
    rows=map(collect(RULES.bonds),predictions) do bond,choice
        counts=replay_choices(choice.candidates)
        hit_rate=sum(p for (p,path) in zip(choice.probabilities,paths) if path.hit>0)
        (;bond,choice.probabilities,counts,hit_rate,choice.estimates)
    end
    (;angle,paths,rows)
end

function run_probe(input)
    @assert input.scene.actor=="B" && input.scene.trial=="return" && input.scene.sec==3
    @assert length(input.walk)==6 && all(abs(p[1])<1e-6 for p in input.walk)
    @assert !any(input.world.visitor)
    reach=input.walk[end][2]
    petals=observed_patch(input.pixels)
    @assert !isempty(petals)
    stems=input.world.stems
    scenarios=map(angle->scenario(petals,reach,angle,stems),RULES.goals)
    (;rules=RULES,stems,petals,scenarios)
end
