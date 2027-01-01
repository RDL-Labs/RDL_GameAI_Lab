"""One herd on the LW grazing world. Explicit opt-in, no change to the rabbit roster."""
module DeerHerd
using Random
using ..LWGrazing: H, P, AmbientVision, build_habitat

# Provisional game parameters. One tick = 1 LW second. Ranges in LW distance
# units, inclusive. Broad vision and night sensitivity borrow the rabbit proxy.
const SENSE = (companion_range=22., detail_range=8., disturbance_range=7.5,
               call_range=12., risk_retention=.72, call_strength=.80,
               risk_distance_discount=.45, scan_period=9., scan_amplitude=pi/3)
# Kinship is prior familiarity after nearby recognition. Distances in LW units.
# Provisional maternal gaze: up to .15 radians from the ordinary scan.
# Peak halfway through the same 18 LW seconds as the young's memory.
const HERD = (companion_gap=4., mother_gap=1.8, mother_weight=3., personal_space=1.3,
              attraction=1.6, separation=2., alignment=.7, forage_pull=1.2,
              turn_noise=.4, obstruction_turn=pi/3, memory_seconds=18, young_gaze_weight=.15)
# Unitless contributions to the shared per-candidate log scores. Reconsider
# routine activities at staggered intervals, danger at sensory tick resolution.
# One unit of observed activity weight gives half of the maximum social score.
# Several nearby peers can outweigh quiet rest even at the target energy.
const CHOICE = (interval=12, graze=5., rest=3.6, hunger_walk=2., regroup=4.,
                vacancy_drive=.18, ruminate=8.,
                synchrony=6., half_support=1., vigilance=-2., vigilance_risk=15., flight=-9.,
                flight_risk=25., crowd=4., attention=4., empty_patch_H=4.)
# Local comparison only. At full readiness distinguish a moving posture at
# up to 1.5x ordinary detail distance (provisional), within normal visibility.
const FLIGHT=(motion_detail_gain=.5,)
# Short trial only. Energy/grass units use the grazing prototype's scale.
# Intake per LW second is a quarter of the original .025. This puts the
# quiet maintenance budget near 25% grazing with full bites and no losses.
const BODY = (target=95., hunger_span=20., energy_limit=100., gut_limit=4.,
              bite=.00625, yield=3., quiet_cost=.0047,
              walk_cost=.012, flee_cost=.03, walk_speed=.22, flee_speed=.68)

# Updated at day boundaries by the breeding model. Ordinary herds use the
# original costs and the full maternal bonus. Identity stays in herd.mother.
struct DeerProfile
    cost_factor::Float64
    maternal_bonus::Float64
end
const DEFAULT_PROFILE=DeerProfile(1.,1.)
mother_spacing(profile)=HERD.mother_gap+(1-profile.maternal_bonus)*(HERD.companion_gap-HERD.mother_gap)
# Deer only. Keep the shared rabbit codes and tables unchanged.
const STATES = (H.STATES...,"ruminate")
const RUMINATE = UInt8(length(STATES))
const ACTIONS = (H.SEARCH,H.GRAZE,H.REST,H.ALERT,H.FLEE,RUMINATE)
const Point = NTuple{2,Float64}

# Provisional LW scale. Chewing rate is independent of bite size. Fractions per
# second on the starting pools: at 1 coarse + 1 fine the eventual yield
# (.00025 + .0009 + .00045) * 3 roughly covers one quiet second.
const RUMEN = (chew=.00625, coarse_fermentation=.00025, fine_fermentation=.0009,
               passage=.00045, absorption=.0025)
Base.@kwdef mutable struct Rumen
    fine::Float64 = 0.       # Part of a.gut, the rest is coarse grass.
    downstream::Float64 = 0. # Left the rumen, not yet credited to a.energy.
end

# Fermentation continues during every activity. Fine particles can also leave
# the store. Neither passage nor chewing by itself delivers energy.
function digest_rumen!(gut,rumen,fermentation=1.)
    coarse=max(0.,gut-rumen.fine)
    fermented_coarse=coarse*RUMEN.coarse_fermentation*fermentation
    fermented_fine=rumen.fine*RUMEN.fine_fermentation*fermentation
    passed=rumen.fine*RUMEN.passage
    absorbed=rumen.downstream*RUMEN.absorption
    rumen.downstream+=passed-absorbed
    rumen.fine-=fermented_fine+passed
    (coarse-fermented_coarse)+rumen.fine,fermented_coarse+fermented_fine+absorbed
end

function digest!(a,i,rumen,metabolism=nothing)
    a.gut[i],digested=digest_rumen!(a.gut[i],rumen)
    a.digested[i]+=digested
    if metabolism===nothing
        a.energy[i]=min(BODY.energy_limit,a.energy[i]+BODY.yield*digested)
    else
        feed_deer_ration!(metabolism,i,digested)
    end
end

function feeding_pressure(energy,gut)
    vacancy=clamp(1-gut/BODY.gut_limit,0.,1.)
    # One hunger span (20 energy below target) keeps the original slope.
    # Beyond it, each additional span contributes less, with the same slope
    # at the join. The pressure is a score input, not a probability. Above
    # one it opposes rest, while observed social support remains additive.
    shortfall=max(0.,(BODY.target-energy)/BODY.hunger_span)
    excess=max(0.,shortfall-1.)
    deficit=min(shortfall,1.)+excess/(1+excess)
    drive=vacancy*(CHOICE.vacancy_drive+(1-CHOICE.vacancy_drive)*deficit)
    (;vacancy,drive)
end

struct YoungTrace
    child::Int
    point::Point
    seen_tick::Int
end

Base.@kwdef mutable struct Attention
    walk_trend::Point = (0.,0.) # This observer's recent net motion of visible companions.
    risk::Float64 = 0.
    escape::Point = (0.,0.)
    remembered_mother::Point = (0.,0.)
    last_contact::Int = -HERD.memory_seconds
    young::Vector{YoungTrace} = YoungTrace[]
    empty_patch::Int = 0
    grazing_H::Float64 = 0.
end

include("deer_contact.jl")

mutable struct Herd
    world::H.World
    obstacle_grid::Union{Nothing,H.ObstacleGrid}
    animals::H.Animals
    mother::Vector{Int}
    profiles::Vector{DeerProfile}
    attention::Vector{Attention}
    rumens::Vector{Rumen}
    gaze::Vector{Float64}
    alive::BitVector
    calling::BitVector
    calls::Union{Nothing,ContactCalls}
    moved::BitVector
    rng::Xoshiro
    tick::Int
    bonds::Bool
    synchrony::Bool
    collective_walk::Bool
    attraction::Float64
    young_gaze_weight::Float64
    demand::Vector{Float64}
    ratio::Vector{Float64}
    active::Vector{Int}
end

function build(scene,positions,mothers;seed,habitat_seed=seed,bonds=true,synchrony=true,indexed=false,
               young=(),young_gaze_weight=HERD.young_gaze_weight,
               collective_walk=false,attraction=HERD.attraction)
    n=length(positions)
    n>0 && length(mothers)==n || throw(ArgumentError("one mother index per deer"))
    all(i->0<=mothers[i]<=n && mothers[i]!=i,1:n) || throw(ArgumentError("mother index"))
    0<=young_gaze_weight<=1 || throw(ArgumentError("young gaze weight must be in [0,1]"))
    isfinite(attraction) && attraction>=0 || throw(ArgumentError("invalid companion attraction"))
    attention=[Attention() for _ in 1:n]
    for child in unique(young)
        child in 1:n || throw(ArgumentError("young index"))
        mother=mothers[child]
        mother==0 && continue
        push!(attention[mother].young,YoungTrace(child,(0.,0.),-HERD.memory_seconds))
    end
    obstacle_grid=indexed ? H.ObstacleGrid() : nothing
    world,animals=build_habitat(scene,positions;seed=habitat_seed,obstacle_grid)
    animals.counts=zeros(Int,n,length(STATES))
    rng=Xoshiro(seed)
    animals.heading .= 2pi .* rand(rng,n)
    Herd(world,obstacle_grid,animals,collect(Int,mothers),fill(DEFAULT_PROFILE,n),attention,
         [Rumen() for _ in 1:n],copy(animals.heading),
         trues(n),falses(n),nothing,falses(n),rng,0,bonds,synchrony,collective_walk,attraction,
         young_gaze_weight,zeros(length(world.grass)),
         zeros(length(world.grass)),Int[])
end

position(a,i)=(a.x[i],a.z[i])
distance(p,q)=hypot(p[1]-q[1],p[2]-q[2])
unit(x,z)=(x,z)./max(hypot(x,z),eps())

include("deer_shore.jl")

# Include still silhouettes in the denominator. Opposing headings cancel.
# Smooth over one routine choice interval (12 LW seconds); stale motion
# alone cannot initiate a walk when nobody is seen moving now.
function collective_motion(previous,walk_sum,peer_weight)
    current=walk_sum./max(peer_weight,eps())
    trend=previous.+(current.-previous)./CHOICE.interval
    agreement=clamp(current[1]*trend[1]+current[2]*trend[2],0.,1.)
    support=agreement*peer_weight/(CHOICE.half_support+peer_weight)
    (;trend,support,alignment=unit(current...).*agreement)
end

function visible(world,origin,gaze,point,sight,obstacle_grid=nothing)
    distance(origin,point)<=sight &&
        P.field_factor(atan(point[2]-origin[2],point[1]-origin[1])-gaze,true)>0 &&
        P.los(world,origin,point,obstacle_grid)
end

# World -> observations. No access to another animal's destination, hunger,
# threat memory or perception. Calls reveal neither the source of danger nor ID.
grass_reader(forage)=H.grass!
function observe(herd,i,stimulus,light;silhouette_scale=1.,flight_mode=:legacy,doe_cues=nothing,
                 read_grass=H.grass!)
    a=herd.animals
    origin=position(a,i)
    factor=AmbientVision.range_factor(:rabbit,light)
    seen(point,range)=visible(herd.world,origin,herd.gaze[i],point,range*factor,herd.obstacle_grid)
    # Same apparent size at twice the distance for a 2x silhouette. Keep
    # the real endpoint for occlusion and bearing. No target or intent cue.
    visual_range=SENSE.disturbance_range*silhouette_scale
    direct=stimulus!==nothing && seen(stimulus,visual_range)
    danger=direct ? 1-SENSE.risk_distance_discount*distance(origin,stimulus)/visual_range : 0.
    away=direct ? unit((origin.-stimulus)...) : (0.,0.)
    contact=nothing
    young_contacts=nothing
    calls=herd.bonds ? herd.calls : nothing
    voice_level=0.
    voice_cue=(0.,0.)
    pull=pushaway=alignment=(0.,0.)
    collective=herd.synchrony && herd.collective_walk
    peer_weight=alarm_total=heard=watch=feeding=resting=walking=ruminating=0.
    profile=herd.profiles[i]
    # Read only the previous tick. Increased resolution is for motion, not
    # identity, hidden companions, the predator's position or its target.
    prepared=flight_mode!=:legacy && a.state[i] in (H.ALERT,H.FLEE) ? herd.attention[i].risk : 0.
    motion_range=SENSE.detail_range*factor*(1+FLIGHT.motion_detail_gain*prepared)
    runner_sum=(0.,0.)
    runner_weight=0.
    nearby=grazers_seen=0
    doe_seen=false
    for j in eachindex(a.x)
        (i==j || !herd.alive[j]) && continue
        point=position(a,j)
        gap=distance(origin,point)
        if herd.calling[j] && gap<=SENSE.call_range
            heard=max(heard,SENSE.call_strength*(1-gap/SENSE.call_range))
        end
        if calls!==nothing && calls.emitted[j]==herd.tick-1 && gap<=SENSE.call_range
            level,cue=listen_contact(calls.familiar[i],calls.timbre[j],point.-origin,gap)
            voice_level=max(voice_level,level)
            if hypot(cue...)>hypot(voice_cue...)
                voice_cue=cue
            end
        end
        seen(point,SENSE.companion_range*P.vision_factor(true,herd.moved[j],false)) || continue
        nearby+=1
        direction=unit((point.-origin)...)
        detail=gap<=SENSE.detail_range*factor
        if detail && doe_cues!==nothing && doe_cues[j]
            doe_seen=true
        end
        mother=herd.bonds && detail && herd.mother[i]==j
        mother && (contact=point)
        if herd.bonds && detail && herd.mother[j]==i
            slot=findfirst(t->t.child==j,herd.attention[i].young)
            if slot!==nothing
                young_contacts===nothing && (young_contacts=Tuple{Int,Point}[])
                push!(young_contacts,(slot,point))
            end
        end
        # Routine affiliation can fade. Keep the original danger response.
        divisor=1+gap/HERD.companion_gap
        alarm_weight=(mother ? HERD.mother_weight : 1.)/divisor
        alarm_total+=alarm_weight
        weight=mother ? (1+(HERD.mother_weight-1)*profile.maternal_bonus)/divisor : alarm_weight
        peer_weight+=weight
        desired=mother ? mother_spacing(profile) : HERD.companion_gap
        pull=pull.+direction.*(weight*clamp(gap/desired-1,0.,1.))
        pushaway=pushaway.-direction.*max(0.,1-gap/HERD.personal_space)
        # Only coarse motion at distance. Posture and kin require detail.
        if !collective && herd.moved[j]
            alignment=alignment.+(cos(a.heading[j]),sin(a.heading[j])).*weight
        end
        # Count each observed activity once. A distant still silhouette
        # supplies no posture evidence; a recognized flight is not a stroll.
        if flight_mode!=:legacy && herd.moved[j] && gap<=motion_range && a.state[j]==H.FLEE
            # A blocked escape supplies no heading. Familiar mothers already
            # have extra weight at identification range; do not add it twice.
            runner_sum=runner_sum.+(cos(a.heading[j]),sin(a.heading[j])).*alarm_weight
            runner_weight+=alarm_weight
        elseif detail && a.state[j] in (H.ALERT,H.FLEE)
            watch+=alarm_weight
        elseif herd.moved[j]
            walking+=weight
            if collective
                alignment=alignment.+(cos(a.heading[j]),sin(a.heading[j])).*weight
            end
        elseif detail && a.state[j]==H.GRAZE
            feeding+=weight
            grazers_seen+=1
        elseif detail && a.state[j]==H.REST
            resting+=weight
        elseif detail && a.state[j]==RUMINATE
            ruminating+=weight
        end
    end
    scale=1/max(peer_weight,eps())
    grass=read_grass(herd.world,a.current_cell[i],herd.tick)
    runners=runner_sum./(CHOICE.half_support+runner_weight)
    motion=collective ? collective_motion(herd.attention[i].walk_trend,alignment,peer_weight) : nothing
    observed_alignment=motion===nothing ? alignment.*scale : motion.alignment
    observed=(;direct,danger,away,heard,nearby,contact,young_contacts,voice_level,voice_cue,
      flight_mode,prepared,runners,runner_weight,
      grass,pushaway,pull=pull.*scale,motion,
      alignment=observed_alignment,walking,feeding,grazers_seen,resting,ruminating,
      watch=watch*(1/max(alarm_total,eps())))
    doe_cues===nothing ? observed : (;observed...,doe_seen)
end

# Shared social influence for ordinary activities. Evidence comes from local
# observations, not herd size. Preserve body, terrain, and danger gradients.
function routine_support(obs,vacancy,availability,risk)
    evidence=obs.walking+obs.feeding+obs.resting+obs.ruminating
    gain=CHOICE.synchrony*(1-risk)/(CHOICE.half_support+evidence)
    # Keep the original posture evidence for the other three activities.
    walking=obs.motion===nothing ? gain*obs.walking : CHOICE.synchrony*(1-risk)*obs.motion.support
    (;walking,feeding=gain*obs.feeding*availability*vacancy,
      resting=gain*obs.resting,ruminating=gain*obs.ruminating)
end

function choose_activity(scores,draw)
    probabilities=H.relational_score_distribution(scores)
    choice=1
    while choice<length(scores) && draw>probabilities[choice]
        draw-=probabilities[choice]
        choice+=1
    end
    ACTIONS[choice]
end

# Keep social direction out of personal threat memory. Alarms have no bearing.
# Conflicting headings cancel; a directly observed escape vector has unit
# length, so the bounded social vector cannot turn a deer toward that threat.
function flight_response(att,obs,synchrony)
    watch=synchrony ? obs.watch : 0.
    if obs.flight_mode==:legacy
        return (;bearing=att.escape,watch,urge=CHOICE.flight_risk*att.risk*hypot(att.escape...))
    end
    peers=synchrony && obs.flight_mode==:sync ? obs.runners : (0.,0.)
    bearing=att.escape.+peers
    # A fading sighting already limits risk. Limit the usable directional
    # evidence by the weaker signal instead of discounting it twice.
    directed=min(att.risk,max(hypot(att.escape...),hypot(peers...)))
    heading=unit(bearing...)
    agreement=max(0.,peers[1]*heading[1]+peers[2]*heading[2])
    urge=(CHOICE.flight_risk+CHOICE.attention*obs.prepared)*directed +
         CHOICE.synchrony*att.risk*agreement
    (;bearing,watch=watch*(1-att.risk),urge)
end

function plan!(herd,i,obs,draw,turn;on_choice=nothing,migration=nothing,place_reached=false,site_check=nothing,rut_cue=nothing,
               forage=nothing,condition=herd.animals.energy[i],island=nothing,shore=SHORE_RESPONSE)
    a=herd.animals
    att=herd.attention[i]
    obs.motion===nothing || (att.walk_trend=obs.motion.trend)
    if obs.contact!==nothing
        att.remembered_mother=obs.contact
        att.last_contact=herd.tick
    end
    if obs.young_contacts!==nothing
        for (slot,point) in obs.young_contacts
            att.young[slot]=YoungTrace(att.young[slot].child,point,herd.tick)
        end
    end
    echo=herd.synchrony ? obs.heard : 0.
    att.risk=max(obs.danger,echo,att.risk*SENSE.risk_retention)
    calls=herd.bonds ? herd.calls : nothing
    acoustic=calls===nothing ? nothing : voice_pull!(calls,i,herd.tick,obs,att)
    profile=herd.profiles[i]
    pull=obs.pull
    age=herd.tick-att.last_contact
    if acoustic!==nothing
        pull=pull.+acoustic.*profile.maternal_bonus
    elseif obs.contact===nothing && age<HERD.memory_seconds
        delta=att.remembered_mother.-position(a,i)
        pull=pull.+delta.*(profile.maternal_bonus*(1-age/HERD.memory_seconds)/max(mother_spacing(profile),hypot(delta...)))
    end
    herd.bonds || (pull=(0.,0.))
    # An alarm can heighten vigilance but carries no escape bearing.
    if obs.direct
        att.escape=obs.away
    else
        att.escape=att.escape.*SENSE.risk_retention
    end
    feeding=feeding_pressure(condition,a.gut[i])
    # Ground food is sampled only underfoot and in the same visible neighbours.
    local_food=deer_food(obs.grass,forage,a.current_cell[i],i)
    coarse=max(0.,a.gut[i]-herd.rumens[i].fine)
    crowd=hypot(obs.pushaway...)
    flight=flight_response(att,obs,herd.synchrony)
    rut_interest=rut_cue===nothing ? 0. : rut_cue.signal*(1-att.risk)
    reconsider=mod(herd.tick+i,CHOICE.interval)==0 || herd.tick==0 ||
        (shore.recheck && herd.moved[i] && a.next_sense[i]==herd.tick) ||
        (acoustic!==nothing && calls.matched_at[i]==herd.tick) ||
        obs.direct || echo>0 || flight.watch>0 ||
        (herd.synchrony && obs.flight_mode==:sync && obs.runner_weight>0) ||
        a.state[i] in (H.ALERT,H.FLEE) ||
        (a.state[i]==H.GRAZE && (local_food.amount<BODY.bite || a.gut[i]>=BODY.gut_limit)) ||
        (a.state[i]==RUMINATE && coarse<=0) || herd.moved[i] && crowd>0
    state=a.state[i]
    if reconsider
        grazing_H=att.empty_patch==a.current_cell[i] ? att.grazing_H : 0.
        availability=min(1.,local_food.amount/BODY.bite,max(0.,BODY.gut_limit-a.gut[i])/BODY.bite)
        social=herd.synchrony ? routine_support(obs,feeding.vacancy,availability,att.risk) :
            (walking=0.,feeding=0.,resting=0.,ruminating=0.)
        scores=[CHOICE.hunger_walk*feeding.drive + CHOICE.regroup*hypot(pull...) +
                    CHOICE.crowd*crowd + social.walking,
                CHOICE.graze*feeding.drive*availability*local_food.quality + social.feeding - grazing_H,
                CHOICE.rest*(1-feeding.drive) + social.resting,
                CHOICE.vigilance + CHOICE.vigilance_risk*att.risk + CHOICE.attention*flight.watch,
                CHOICE.flight + flight.urge]
        if rut_interest>0
            scores[1]+=DEER_SCENT.walk_score*rut_interest
        end
        # Only offer chewing when there are coarse particles. A visible
        # chewing posture supplies no information about another animal's fill.
        if coarse>0
            push!(scores,CHOICE.ruminate*coarse/BODY.gut_limit + social.ruminating)
        end
        state=choose_activity(scores,draw)
        # Immutable evidence only. A local comparison can reuse the same draw
        # without making another observation or advancing the simulation RNG.
        on_choice===nothing || on_choice(i,state,draw,Tuple(scores),social,feeding.drive)
    end
    heading=a.heading[i]
    if state==H.FLEE && hypot(flight.bearing...)>0
        heading=atan(flight.bearing[2],flight.bearing[1])
    elseif state==H.SEARCH
        # Local traversable grass cells only, using the rabbit observer.
        forage_pull=(0.,0.)
        read_grass=grass_reader(forage)
        for patch in H.observe_neighbors!(herd.world,a,i,herd.tick;obstacle_grid=herd.obstacle_grid,
                                          read_grass,grass_only=read_grass!==H.grass!)
            patch===nothing && continue
            P.field_factor(patch.direction-herd.gaze[i],true)>0 || continue
            patch_value=deer_food(patch.grass,forage,patch.cell,i).value
            weight=max(0.,patch_value-local_food.value)/(1+patch_value)
            forage_pull=forage_pull.+(cos(patch.direction),sin(patch.direction)).*weight
        end
        direction=(cos(heading),sin(heading)).+herd.attraction.*pull.+
            HERD.separation.*obs.pushaway.+(herd.synchrony ? HERD.alignment : 0.).*obs.alignment.+
            HERD.forage_pull.*feeding.drive.*forage_pull
        if migration!==nothing
            direction=direction.+migration_pull(migration,i,position(a,i),obs,feeding,att,a.current_cell[i];
                                                food=local_food.amount,place_reached,
                                                site_H=site_check===nothing ? 0. : site_check.H)
        end
        if rut_interest>0
            direction=direction.+(DEER_SCENT.pull*rut_interest).*rut_cue.direction
        end
        if shore.gradient
            direction=direction.+shore_gradient(herd,i,island)
        end
        heading=atan(direction[2],direction[1])+HERD.turn_noise*turn
    end
    request=state==H.GRAZE ? min(BODY.bite,max(0.,BODY.gut_limit-a.gut[i])) : 0.
    plan=(;state,heading,request,calling=obs.direct && state in (H.ALERT,H.FLEE))
    planned=forage_plan(forage,plan,local_food)
    site_check===nothing && return planned
    site_expected=site_forecast(site_check,migration.displacement[i],plan,feeding.drive,
                                herd.profiles[i].cost_factor,rut_interest)
    (;planned...,site_check,site_expected)
end

# Legacy mixtures share a single supply. Distinct food sources can instead
# divide each animal's request before the simultaneous allocation.
forage_plan(forage,plan,food)=plan
request_portions!(forage,k,plan)=nothing
function take_forage!(forage,i,k,plan,ratio)
    taken=plan.request*ratio
    taken,record_forage_intake!(forage,i,k,taken)
end

# Only the mother's own memories can bend the next scan. Already identified
# young need no check. Average the missing bearings to bound the total effect.
function young_gaze_offset(att,origin,scan,tick,weight)
    offset=0.
    unseen_count=0
    for trace in att.young
        age=tick-trace.seen_tick
        0<age<HERD.memory_seconds || continue
        dx,dz=trace.point.-origin
        dx==0 && dz==0 && continue
        # A sudden correction on the first unseen tick can alternate between
        # losing and finding a child at the blind spot. Grow concern as the
        # memory fades; use its lateral component so either side of pi agrees.
        elapsed=age/HERD.memory_seconds
        strength=4*elapsed*(1-elapsed) # normalized to 1 at half the lifetime
        offset+=strength*sin(atan(dz,dx)-scan)
        unseen_count+=1
    end
    unseen_count==0 ? 0. : weight*(1-att.risk)*offset/unseen_count
end

function execute!(herd,i,plan,island=nothing,migration=nothing,encounters=nothing,metabolism=nothing)
    w=herd.world
    a=herd.animals
    a.state[i]=plan.state
    a.counts[i,plan.state]+=1
    herd.calling[i]=plan.calling
    herd.moved[i]=false
    a.heading[i]=plan.heading
    cost=BODY.quiet_cost
    forage=deer_forage(metabolism)
    bite_value=0.
    if plan.request>0
        k=a.current_cell[i]
        taken,bite_value=take_forage!(forage,i,k,plan,herd.ratio[k])
        a.gut[i]+=taken
        a.consumed[i]+=taken
        if migration!==nothing
            record_bite!(migration.memory[i],migration.displacement[i],bite_value)
        end
        att=herd.attention[i]
        att.empty_patch=k
        att.grazing_H=CHOICE.empty_patch_H*(1-taken/plan.request)
    elseif plan.state==RUMINATE
        rumen=herd.rumens[i]
        chew_forage_share!(forage,i,max(0.,a.gut[i]-rumen.fine))
        rumen.fine=min(a.gut[i],rumen.fine+RUMEN.chew)
    elseif plan.state in (H.SEARCH,H.FLEE)
        speed=plan.state==H.FLEE ? BODY.flee_speed : BODY.walk_speed
        cost=plan.state==H.FLEE ? BODY.flee_cost : BODY.walk_cost
        origin=position(a,i)
        direction=(cos(plan.heading),sin(plan.heading))
        next_point=origin.+speed.*direction
        wet=island===nothing ? H.configured_rabbit_terrain_wet(w,origin,next_point) :
                               island_wet(w,origin,next_point)
        if wet
            next_point=origin.+min(speed,H.RABBIT_TERRAIN.water_speed).*direction
            cost*=H.RABBIT_TERRAIN.water_cost_multiplier
        elseif island!==nothing
            cost*=island_land_cost(island,a.current_cell[i])
        end
        herd.moved[i]=H.rabbit_land_step!(w,a,i,next_point,herd.obstacle_grid)
        # Schedule once from the committed transition. A projected wet step
        # may stay dry, and previous_cell persists until another cell change.
        if wet && herd.moved[i] && deer_in_water(w,origin,island) &&
                !deer_in_water(w,position(a,i),island)
            a.next_sense[i]=herd.tick+1
        end
        if migration!==nothing && herd.moved[i]
            migration.displacement[i]=migration.displacement[i].+(position(a,i).-origin)
        end
        if encounters!==nothing && herd.moved[i]
            history=encounters.observers[i]
            history.displacement=history.displacement.+(position(a,i).-origin)
        end
        if !herd.moved[i]
            a.blocked[i]+=1
            a.heading[i]+=HERD.obstruction_turn
        end
    end
    if hasproperty(plan,:site_check)
        settle_site!(plan.site_check,plan.site_expected,bite_value)
    end
    if metabolism===nothing
        a.energy[i]=max(0.,a.energy[i]-cost*herd.profiles[i].cost_factor)
        starved=a.energy[i]==0
    else
        body=metabolism.bodies[i]
        advance_deer_body!(body,cost,herd.profiles[i].cost_factor,plan.state==H.REST)
        a.energy[i]=deer_condition(body)
        starved=!body.alive
    end
    if starved
        a.starvation_ticks[i]+=1
        herd.alive[i]=false
        herd.calling[i]=herd.moved[i]=false
    elseif herd.bonds && herd.calls!==nothing && !plan.calling
        emit_contact!(herd.calls,i,herd.attention[i],herd.tick)
    end
    desired=a.heading[i]+SENSE.scan_amplitude*sin(herd.tick/SENSE.scan_period+i)
    if herd.bonds && !isempty(herd.attention[i].young)
        desired+=young_gaze_offset(herd.attention[i],position(a,i),desired,herd.tick,herd.young_gaze_weight)
    end
    herd.gaze[i]=P.turn_gaze(herd.gaze[i],desired)
end

"""Advance one LW second. Optional flight_mode: :legacy, :ready or :sync.
Pass the same configured_deer_rut state each step for scent and/or
configured_deer_encounters state for visual encounter memory. Optional
place_checks maps participating animal IDs to individual FeedingCheck states."""
function step!(herd;stimulus=nothing,light=AmbientVision.illumination(herd.tick),on_choice=nothing,
               silhouette_scale=1.,flight_mode=:legacy,island=nothing,migration=nothing,rut=nothing,
               encounters=nothing,stag_drive_active=true,metabolism=nothing,stag_appetite=nothing,
               shore_response=default_shore_response,place_arrivals=nothing,place_checks=nothing,
               allocate_meal! = allocate_forage!)
    isfinite(silhouette_scale) && silhouette_scale>0 || throw(ArgumentError("invalid silhouette scale"))
    flight_mode in (:legacy,:ready,:sync) || throw(ArgumentError("invalid flight mode"))
    a=herd.animals
    doe_cues=encounters===nothing ? nothing : encounters.does
    doe_cues===nothing || length(doe_cues)==length(a.x) || throw(DimensionMismatch("encounter roster differs from herd"))
    empty!(herd.active)
    forage=deer_forage(metabolism)
    rut===nothing || sense_rut!(rut,herd)
    read_grass=grass_reader(forage)
    observations=[herd.alive[i] ? observe(herd,i,stimulus,light;silhouette_scale,flight_mode,doe_cues,read_grass) : nothing for i in eachindex(a.x)]
    plans=map(eachindex(a.x)) do i
        draw=rand(herd.rng)
        turn=2rand(herd.rng)-1
        herd.alive[i] || return nothing
        digest!(a,i,herd.rumens[i],metabolism)
        # Same RNG budget in all arms, regardless of actions or visibility.
        rut_cue=rut===nothing ? nothing : rut.noses[i].cue
        if encounters!==nothing
            obs=observations[i]
            if encounters.search_H && encounters.recall && encounters.drives[i]>0
                check_encounter_places!(encounters.observers[i],herd,i,obs,light)
            end
            rut_cue=encounter_cue!(encounters,i,obs.doe_seen,herd.tick,rut_cue;nearby=obs.nearby>0)
        end
        # Keep the same scent and encounter observations even outside the rut.
        condition=feeding_condition(metabolism,i,a.energy[i],stag_appetite)
        place_reached=place_arrivals!==nothing && place_arrivals[i]
        site_check=feeding_check!(place_checks,migration,i,place_reached)
        plan=plan!(herd,i,observations[i],draw,turn;on_choice,migration,forage,condition,island,
                   place_reached,site_check,
                   shore=shore_response(i),
                   rut_cue=stag_drive_active ? rut_cue : NO_RUT_CUE)
        if plan.request>0
            k=a.current_cell[i]
            herd.demand[k]==0 && push!(herd.active,k)
            herd.demand[k]+=plan.request
            request_portions!(forage,k,plan)
        end
        plan
    end
    # All plans used the same stocks. A joined island can settle simultaneous
    # ground claims here, before any animal records its actual intake.
    allocate_meal!(herd,forage)
    for i in eachindex(plans)
        plans[i]===nothing || execute!(herd,i,plans[i],island,migration,encounters,metabolism)
    end
    for k in herd.active
        herd.demand[k]=0.
    end
    herd.tick+=1
    observations
end
include("deer_island.jl")
include("deer_migration.jl")
include("deer_rut.jl")
include("deer_encounters.jl")
include("deer_breeding.jl")
include("deer_population.jl")
include("deer_metabolism.jl")
include("deer_autumn.jl")
include("deer_greenup.jl")
include("island_vegetation.jl")
include("deer_acorn_decay.jl")
include("deer_island_forage.jl")
include("deer_plant_digestion.jl")
include("deer_browse.jl")
include("berry_patches.jl")
include("deer_berry_forage.jl")
end
