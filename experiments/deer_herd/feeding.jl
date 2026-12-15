# Choice probe. Only the peers' observed posture varies across the six scenes.
# Their positions are synthetic observations, not a prescribed live routine.
include("fixture.jl")

function feeding_scene(feeding; n=5, energy=Deer.BODY.target, grass=true,
                       synchrony=true, danger=false)
    origin=(-6.,26.)
    positions=vcat([origin],[origin .+ 3 .* sincospi(2*j/n) for j in 1:n])
    herd=Deer.build(SCENE,positions,zeros(Int,n+1);seed=first(SEEDS),synchrony)
    herd.gaze[1]=pi/2
    herd.animals.energy[1]=energy
    herd.animals.state.=H.REST
    herd.animals.state[2:feeding+1].=H.GRAZE
    k=herd.animals.current_cell[1]
    grass || (herd.world.grass[k]=0.)
    obs=Deer.observe(herd,1,danger ? (-6.,27.) : nothing,1.)
    @assert obs.nearby==n
    herd,obs
end

const GRAZE_INDEX=only(findall(==(H.GRAZE),Deer.ACTIONS))

function feeding_probe(feeding; kwargs...)
    herd,obs=feeding_scene(feeding;kwargs...)
    probability=Ref(NaN)
    function record(i,state,draw,scores,social,hunger)
        probability[]=H.relational_score_distribution(collect(scores))[GRAZE_INDEX]
    end
    Deer.plan!(herd,1,obs,.5,0.;on_choice=record)
    probability[]
end

function audit_starts(seed)
    herd=family(seed)
    a=herd.animals
    previous=copy(a.consumed)
    starts=changed=without_hunger=0
    candidate=falses(length(START))
    switched=falses(length(START))
    satisfied=falses(length(START))
    function compare(i,state,draw,scores,social,hunger)
        state==H.GRAZE && a.state[i]!=H.GRAZE || return
        candidate[i]=true
        satisfied[i]=iszero(hunger)
        alternative=collect(scores)
        alternative[GRAZE_INDEX]-=social.feeding
        switched[i]=Deer.choose_activity(alternative,draw)!=H.GRAZE
    end
    for t in 0:DAY-1
        copyto!(previous,a.consumed)
        fill!(candidate,false)
        Deer.step!(herd;stimulus=disturbance(t),on_choice=compare)
        for i in eachindex(previous)
            candidate[i] && a.consumed[i]>previous[i] || continue
            starts+=1
            changed+=switched[i]
            without_hunger+=satisfied[i]
        end
    end
    (;seed,starts,changed,without_hunger,meals=sum(a.consumed),behavior=vec(sum(a.counts;dims=1)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    println("One resting observer, five peers at distance 3, target energy, full grass, no leader")
    for n in 0:5
        println(n," feeding, ",5-n," resting: ",feeding_probe(n))
    end
    println("one alone: ",feeding_probe(1;n=1)," / all five, synchrony off: ",feeding_probe(5;synchrony=false))
    println("energy limit: ",feeding_probe(5;energy=Deer.BODY.energy_limit),
            " / no grass: ",feeding_probe(5;grass=false)," / near disturbance: ",feeding_probe(5;danger=true))
    println("Natural starts / 6 deer, same one-day trials, drop only feeding support on the same draw")
    foreach(seed->println(audit_starts(seed)),SEEDS)
end
