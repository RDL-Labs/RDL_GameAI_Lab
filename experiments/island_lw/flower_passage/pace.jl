# Counterfactual gait variants of the same walk, confined to the B3 probe.
include("probe.jl")

# Test assumptions. One drawing unit per second at normal pace, as in probe.jl.
# The original walking cost already includes ordinary travel time. Charge only
# additional seconds. No gait, precision gain or time preference was recorded.
const PACE=(
    bonds=(0.,.25,.5,.75,1.,4.), speed_ratio=.5, paw_half=.099,
    gap_ratio=.5, error_ratio=.5, time_cost=.1, horizon=7.,
    time_controls=(.05,.25)
)
const GAITS=(:ordinary,:slow)

# In local_paths the bend is halfway along the goal axis, even on a detour.
# Clip with the same progress limits for all paths and retain the bend.
function subpath(points,lo,hi)
    a,m,b=points
    at(t)=t<=.5 ? a .+ (2t).*(m .- a) : b .+ (2-2t).*(m .- b)
    lo<.5<hi ? XY[at(lo),m,at(hi)] : XY[at(lo),at(hi)]
end

function gait_band(patch,reach,angle;gap_ratio=PACE.gap_ratio,error_ratio=PACE.error_ratio)
    isempty(patch) && return nothing
    # Pad the observed band with the full reach of ordinary contact. This
    # bounds where slowing can help without consulting any stem positions.
    near,far=extrema(p[1]*sind(angle)+p[2]*cosd(angle) for p in patch)
    pad=RULES.foot_half+RULES.recalled_radius+RULES.uncertainty
    lo,hi=max(0.,(near-pad)/reach),min(1.,(far+pad)/reach)
    lo<hi || return nothing
    # Only the gap between paws contracts. Neither paw gets smaller.
    foot_half=2*PACE.paw_half+(RULES.foot_half-2*PACE.paw_half)*gap_ratio
    uncertainty=RULES.uncertainty*error_ratio
    (;lo,hi,foot_half,uncertainty)
end

function slow_segment(path,patch,band)
    (;lo,hi,foot_half,uncertainty)=band
    before=subpath(path.points,0.,lo)
    zone=subpath(path.points,lo,hi)
    after=subpath(path.points,hi,1.)
    zone_length=sum(distance(a,b) for (a,b) in zip(zone,Iterators.drop(zone,1)))
    delay=zone_length*(1/PACE.speed_ratio-1)
    # The same patch is at risk once, even if adjacent segments overlap it.
    contact=max(expected_contact(before,patch),expected_contact(after,patch),
                expected_contact(zone,patch;foot_half,uncertainty))
    slow=(seconds=path.length+delay,contact)
    (;before,zone,after,foot_half,slow)
end

function gait_paths(patch,reach,angle;kwargs...)
    band=gait_band(patch,reach,angle;kwargs...)
    band===nothing && return nothing
    map(local_paths(reach,angle)) do path
        ordinary=(seconds=path.length,contact=expected_contact(path.points,patch))
        (;path...,ordinary,slow_segment(path,patch,band)...)
    end
end

function grouped_walk(indices,estimates)
    candidates=D[]
    keys=String[]
    for (i,est) in zip(indices,estimates)
        name=METHODS[cld(i,2)]
        gait=GAITS[mod1(i,2)]
        push!(keys,name)
        push!(candidates,D("method"=>string(name,":",gait),"question"=>"walk_segment",
                           "priority"=>est.net))
    end
    # A second gait must not give a route an extra vote. Use LW's peak per
    # relation, then preserve the ratio between the two gaits within a route.
    loop=BasicLoop("walk_segment";probabilistic=true,seed=RULES.seed)
    base=method_distribution(loop,candidates)
    probabilities=relational_candidate_distribution(loop,candidates,keys)
    for (c,p,q) in zip(candidates,base,probabilities)
        c["observation_log_prior"]=log(q/p)
    end
    @assert method_distribution(loop,candidates)≈probabilities
    (;candidates,probabilities)
end

function pace_choice(paths,bond;time_cost=PACE.time_cost)
    paths===nothing && return nothing
    estimates=NamedTuple[]
    for path in paths, gait in GAITS
        mode=getproperty(path,gait)
        delay=time_cost*(mode.seconds-path.length)
        est=forecast(path,mode.contact,bond;extra_time_cost=delay,horizon=PACE.horizon)
        push!(estimates,(;est...,delay))
    end
    (;candidates,probabilities)=grouped_walk(eachindex(estimates),estimates)
    routes=probabilities[1:2:end]+probabilities[2:2:end]
    (;estimates,candidates,probabilities,routes)
end

# Post-choice geometry audit, never evidence for the actor.
function audit_pace(path,stems)
    regular=verify_path(path.points,stems)
    careful=union(verify_path(path.before,stems),
                  verify_path(path.zone,stems;foot_half=path.foot_half),
                  verify_path(path.after,stems))
    (;path.points,path.length,path.zone,path.foot_half,
     ordinary=(;path.ordinary...,contacts=regular),slow=(;path.slow...,contacts=careful))
end

function pace_scenario(patch,reach,angle,stems)
    options=gait_paths(patch,reach,angle)
    choices=[pace_choice(options,bond) for bond in PACE.bonds]
    paths=map(path->audit_pace(path,stems),options)
    touches=[!isempty(getproperty(path,gait).contacts) for path in paths for gait in GAITS]
    rows=map(collect(PACE.bonds),choices) do bond,c
        counts=replay_choices(c.candidates)
        hit_rate=sum(c.probabilities[touches])
        slow_rate=sum(c.probabilities[2:2:end])
        slow_if_straight=c.probabilities[4]/c.routes[2]
        (;bond,c.probabilities,c.routes,slow_rate,slow_if_straight,hit_rate,counts,c.estimates)
    end
    (;angle,paths,rows)
end

function run_pace(input)
    @assert input.scene.actor=="B" && input.scene.trial=="return" && input.scene.sec==3
    @assert length(input.walk)==6 && all(abs(p[1])<1e-6 for p in input.walk)
    @assert !any(input.world.visitor)
    petals=observed_patch(input.pixels)
    reach=input.walk[end][2]
    stems=input.world.stems
    scenarios=map(angle->pace_scenario(petals,reach,angle,stems),RULES.goals)
    controls=map(((PACE.time_controls[1],true),(PACE.time_controls[2],true),(PACE.time_cost,false))) do (time_cost,careful)
        paths=careful ? gait_paths(petals,reach,0) : gait_paths(petals,reach,0;gap_ratio=1.,error_ratio=1.)
        rows=map(PACE.bonds) do bond
            c=pace_choice(paths,bond;time_cost)
            (;bond,c.probabilities,c.routes)
        end
        (;time_cost,careful,rows)
    end
    (;rules=merge(RULES,PACE),stems,petals,scenarios,controls)
end
