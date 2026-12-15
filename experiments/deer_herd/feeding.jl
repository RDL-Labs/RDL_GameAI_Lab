# Choice probe. Vary the observer's stores and the peers' observed postures.
# Their positions are synthetic observations, not a prescribed live routine.
include("fixture.jl")

function feeding_scene(feeding; n=5, energy=Deer.BODY.target, gut=0., fine=0.,
                       ruminating=0, grass=true,
                       synchrony=true, danger=false)
    @assert 0<=fine<=gut<=Deer.BODY.gut_limit && 0<=ruminating<=n-feeding
    origin=(-6.,26.)
    positions=vcat([origin],[origin .+ 3 .* sincospi(2*j/n) for j in 1:n])
    herd=Deer.build(SCENE,positions,zeros(Int,n+1);seed=first(SEEDS),synchrony)
    herd.gaze[1]=pi/2
    herd.animals.energy[1]=energy
    herd.animals.gut[1]=gut
    herd.rumens[1].fine=fine
    herd.animals.state.=H.REST
    herd.animals.state[2:feeding+1].=H.GRAZE
    herd.animals.state[feeding+2:feeding+1+ruminating].=Deer.RUMINATE
    k=herd.animals.current_cell[1]
    grass || (herd.world.grass[k]=0.)
    obs=Deer.observe(herd,1,danger ? (-6.,27.) : nothing,1.)
    @assert obs.nearby==n
    herd,obs
end

const GRAZE_INDEX=only(findall(==(H.GRAZE),Deer.ACTIONS))
const REST_INDEX=only(findall(==(H.REST),Deer.ACTIONS))
const CHEW_INDEX=only(findall(==(Deer.RUMINATE),Deer.ACTIONS))

function activity_probe(feeding; kwargs...)
    herd,obs=feeding_scene(feeding;kwargs...)
    probability=Ref{Vector{Float64}}()
    function record(i,state,draw,scores,social,drive)
        probability[]=H.relational_score_distribution(collect(scores))
    end
    Deer.plan!(herd,1,obs,.5,0.;on_choice=record)
    rates=probability[]
    p(action)=sum((rates[j] for j in eachindex(rates) if Deer.ACTIONS[j]==action);init=0.)
    (;graze=p(H.GRAZE),ruminate=p(Deer.RUMINATE),rest=p(H.REST))
end
feeding_probe(feeding;kwargs...)=activity_probe(feeding;kwargs...).graze

function audit_starts(seed)
    herd=family(seed)
    a=herd.animals
    previous=copy(a.consumed)
    starts=changed=without_deficit=0
    rests=rest_to_graze=chews=chew_to_graze=0
    candidate=falses(length(START))
    switched=falses(length(START))
    satisfied=falses(length(START))
    reconsidered=falses(length(START))
    ate_before=falses(length(START))
    all_seen=chose_chewing=joined=0
    grass_available=chew_with_grass=0
    first_chew=nothing
    function compare(i,state,draw,scores,social,drive)
        reconsidered[i]=true
        # Same observation and draw. Count changes of intent only, not bites.
        if state==H.REST
            rests+=1
            alternative=collect(scores)
            alternative[REST_INDEX]-=social.resting
            rest_to_graze+=Deer.choose_activity(alternative,draw)==H.GRAZE
        elseif state==Deer.RUMINATE
            chews+=1
            alternative=collect(scores)
            alternative[CHEW_INDEX]-=social.ruminating
            chew_to_graze+=Deer.choose_activity(alternative,draw)==H.GRAZE
        end
        state==H.GRAZE && a.state[i]!=H.GRAZE || return
        candidate[i]=true
        satisfied[i]=a.energy[i]>=Deer.BODY.target
        alternative=collect(scores)
        alternative[GRAZE_INDEX]-=social.feeding
        switched[i]=Deer.choose_activity(alternative,draw)!=H.GRAZE
    end
    for t in 0:DAY-1
        copyto!(previous,a.consumed)
        fill!(candidate,false)
        fill!(reconsidered,false)
        obs=Deer.step!(herd;stimulus=disturbance(t),on_choice=compare)
        previous_eaters=count(ate_before)
        for i in eachindex(previous)
            # Independent audit of previous bites. Only the posture, never the
            # peers' intake or digestion, was available to the animal.
            if reconsidered[i] && obs[i].grazers_seen==length(START)-1 &&
                    previous_eaters-ate_before[i]==length(START)-1
                all_seen+=1
                joined+=a.consumed[i]>previous[i]
                chose_chewing+=a.state[i]==Deer.RUMINATE
                if obs[i].grass>=Deer.BODY.bite
                    grass_available+=1
                    chew_with_grass+=a.state[i]==Deer.RUMINATE
                end
                if a.state[i]==Deer.RUMINATE && first_chew===nothing
                    first_chew=(;t,i,grass=obs[i].grass,fill_fraction=a.gut[i]/Deer.BODY.gut_limit)
                end
            end
            ate_before[i]=a.consumed[i]>previous[i]
            candidate[i] && ate_before[i] || continue
            starts+=1
            changed+=switched[i]
            without_deficit+=satisfied[i]
        end
    end
    # Diagnostic potential only. Do not credit undigested grass to the animal.
    pending_energy=Deer.BODY.yield .* (a.gut .+ getfield.(herd.rumens,:downstream))
    (;seed,starts,changed,without_deficit,rests,rest_to_graze,chews,chew_to_graze,
      all_seen,joined,chose_chewing,grass_available,chew_with_grass,first_chew,
      pending_energy,
      end_energy=round.(a.energy;digits=2),meals=sum(a.consumed),behavior=vec(sum(a.counts;dims=1)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    println("One resting observer, five peers at distance 3, target energy, full grass, no leader")
    for n in 0:5
        println(n," feeding, ",5-n," resting: ",feeding_probe(n))
    end
    println("one alone: ",feeding_probe(1;n=1)," / all five, synchrony off: ",feeding_probe(5;synchrony=false))
    println("energy limit: ",feeding_probe(5;energy=Deer.BODY.energy_limit),
            " / no grass: ",feeding_probe(5;grass=false)," / near disturbance: ",feeding_probe(5;danger=true))
    println("Five grazing peers, coarse grass only, target energy")
    for fraction in (0.,.25,.5,.75,1.)
        println(fraction," full: ",activity_probe(5;gut=fraction*Deer.BODY.gut_limit))
    end
    println("Half-full with fine grass only: ",activity_probe(5;gut=2.,fine=2.))
    println("Half-full, peers chewing: ",activity_probe(0;gut=2.,ruminating=5))
    println("One-day trials, same draw without social support for the chosen activity")
    foreach(seed->println(audit_starts(seed)),SEEDS)
end
