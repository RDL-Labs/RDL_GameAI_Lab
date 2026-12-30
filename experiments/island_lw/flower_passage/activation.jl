# Local retrieval experiment. Continuation is B's recorded walk, not a new
# steering command. The other five slots are possible changes to that walk.
include("pace.jl")
include("../../../src/common/relational_expansion.jl")
const WALK=3 # stable order from pace.jl: left, straight, right × ordinary, slow
const WALK_IDS=1:6

# Test hypothesis, in walk-equivalent units. One common attention draw
# recalls stronger links first and admits tied links together. Widening
# only affects retrieval; it is neither a loss nor an action bonus.
function recall_probability(saved,extra,expansion)
    saved<=0 && return 0.
    (saved/hypot(saved,extra*(1-expansion)))^2
end

function walk_recall(patch,reach,angle,bond;H=0.,fragility=RULES.fragility,
                     resistance=RULES.resistance,time_cost=PACE.time_cost,
                     gap_ratio=PACE.gap_ratio,error_ratio=PACE.error_ratio)
    isempty(patch) && return nothing
    direct=local_path(reach,angle,0)
    contact=expected_contact(direct.points,patch)
    current=forecast(direct,contact,bond;fragility,resistance,horizon=PACE.horizon)
    activation=zeros(length(WALK_IDS))
    activation[WALK]=1.
    saved=zeros(length(WALK_IDS))
    extra=zeros(length(WALK_IDS))
    # A cue about damaging this patch is separate from drag or collision.
    # Do not even inspect alternatives when the current walk puts no value at risk.
    band=iszero(current.damage) ? nothing : gait_band(patch,reach,angle;gap_ratio,error_ratio)
    if band!==nothing
        expansion=relational_expansion_fraction(H)
        (;foot_half,uncertainty)=band
        # Cheap transverse clearance at the observed depths. No stems, clipped
        # polylines, action records or alternate outcome forecasts at this stage.
        s,c=sind(angle),cosd(angle)
        axes=[(x*c-z*s,x*s+z*c) for (x,z) in patch]
        gaps=map(BENDS) do bend
            slope=tand(bend)
            minimum(abs(side-slope*min(z,reach-z)) for (side,z) in axes)
        end
        slow_direct=contact_from_gap(gaps[cld(WALK,2)];foot_half,uncertainty)
        for (route,bend) in enumerate(BENDS)
            i=2route-1
            lateral=gaps[route]
            ordinary=iszero(bend) ? contact : contact_from_gap(lateral)
            slow=iszero(bend) ? slow_direct : contact_from_gap(lateral;foot_half,uncertainty)
            travel=reach/cosd(bend)
            # A combined turn + slowdown needs a benefit over either change
            # alone. Never give the same avoidance credit to a redundant gait.
            safer=min(contact,ordinary,iszero(bend) ? contact : slow_direct)
            saved[i]=bond*fragility*max(0.,contact-ordinary)
            saved[i+1]=bond*fragility*max(0.,safer-slow)
            extra[i]=travel-reach
            extra[i+1]=extra[i]+time_cost*travel*(band.hi-band.lo)*(1/PACE.speed_ratio-1)
        end
        for i in WALK_IDS
            i==WALK && continue
            activation[i]=recall_probability(saved[i],extra[i],expansion)
        end
    end
    (;patch,reach,angle,bond,fragility,resistance,time_cost,current,band,activation,saved,extra)
end

# Evaluate only recalled changes. Reuse the continuation's forecast. The
# retrieval odds never enter the score compared by the ordinary walk loop.
function activated_walk(plan,u)
    0<=u<1 || throw(ArgumentError("recall draw outside [0,1)"))
    indices=findall(>(u),plan.activation)
    estimates=map(indices) do i
        i==WALK && return plan.current
        path=local_path(plan.reach,plan.angle,BENDS[cld(i,2)])
        if iseven(i)
            mode=slow_segment(path,plan.patch,plan.band).slow
            delay=plan.time_cost*(mode.seconds-path.length)
            contact=mode.contact
        else
            delay=0.
            contact=expected_contact(path.points,plan.patch)
        end
        forecast(path,contact,plan.bond;resistance=plan.resistance,fragility=plan.fragility,
                 extra_time_cost=delay,horizon=PACE.horizon)
    end
    (;indices,estimates,grouped_walk(indices,estimates)...)
end

# Integrate the finite set of possible choice lists exactly, separately from
# the draws. For u in [lower,upper) the same links are active throughout.
function activation_distribution(plan)
    probabilities=zeros(length(WALK_IDS))
    lists=NamedTuple[]
    lower=0.
    for upper in sort(unique(plan.activation))
        upper==0 && continue
        choice=activated_walk(plan,lower)
        probabilities[choice.indices].+=(upper-lower).*choice.probabilities
        push!(lists,(;lower,upper,choice...))
        lower=upper
    end
    (;probabilities,lists)
end

function replay_activation(plan,lists)
    # Common random numbers across bonds. Keep the old choice stream intact;
    # independent, reproducible attention draws use a distinct stream.
    attention=BasicLoop("walk_segment:recall";probabilistic=true,seed=RULES.seed)
    loop=BasicLoop("walk_segment";probabilistic=true,seed=RULES.seed)
    counts=zeros(Int,length(WALK_IDS))
    lit_counts=zero(counts)
    for trial in 1:RULES.repetitions
        u=rand(attention.rng)
        # Identical image and hypotheses on every draw, so reuse that list.
        list=first(l for l in lists if u<l.upper)
        @assert list.indices==findall(>(u),plan.activation)
        lit_counts[list.indices].+=1
        choice=choose_method!(loop,list.candidates,trial)
        j=findfirst(c->c["method"]==choice["method"],list.candidates)
        counts[list.indices[j]]+=1
        resolve_method!(loop,trial,true,nothing;creditable=false)
    end
    @assert loop.trial===nothing && all(n->iszero(n.H)&&iszero(n.reward),values(loop.methods))
    (;counts,lit_counts)
end

function activation_row(plan)
    (;activation)=plan
    (;probabilities,lists)=activation_distribution(plan)
    routes=probabilities[1:2:end]+probabilities[2:2:end]
    slow_lit=maximum(activation[2:2:end])
    detour_lit=maximum(activation[[1,2,5,6]])
    only_walk=1-max(slow_lit,detour_lit)
    slow_rate=sum(probabilities[2:2:end])
    slow_if_straight=probabilities[4]/routes[2]
    sets=[(;l.lower,l.upper,l.indices,l.probabilities,l.estimates) for l in lists]
    (;plan.bond,activation,plan.saved,plan.extra,current_loss=plan.current.damage,
     mean_candidates=sum(activation),slow_lit,detour_lit,only_walk,probabilities,routes,
     slow_rate,slow_if_straight,sets,replay_activation(plan,lists)...)
end

function activation_scenario(patch,reach,angle,stems)
    decisions=[activation_row(walk_recall(patch,reach,angle,b)) for b in PACE.bonds]
    # Separate full-expansion control and world audit AFTER the decisions.
    previous=pace_scenario(patch,reach,angle,stems)
    paths=previous.paths
    touches=[!isempty(getproperty(path,gait).contacts) for path in paths for gait in GAITS]
    rows=map(decisions,previous.rows) do r,b
        baseline=(;b.probabilities,b.routes,b.slow_rate,b.hit_rate)
        (;r...,baseline,hit_rate=sum(r.probabilities[touches]))
    end
    (;angle,paths,rows)
end

function run_activation(input)
    @assert input.scene.actor=="B" && input.scene.trial=="return" && input.scene.sec==3
    @assert length(input.walk)==6 && all(abs(p[1])<1e-6 for p in input.walk)
    @assert !any(input.world.visitor)
    petals=observed_patch(input.pixels)
    reach=input.walk[end][2]
    stems=input.world.stems
    scenarios=map(angle->activation_scenario(petals,reach,angle,stems),RULES.goals)
    controls=map((0.,10.,20.)) do H
        p=walk_recall(petals,reach,0,.25;H)
        (;H,p.bond,p.activation,probabilities=activation_distribution(p).probabilities)
    end
    (;rules=merge(RULES,PACE,(H=0.,)),stems,petals,scenarios,controls)
end
