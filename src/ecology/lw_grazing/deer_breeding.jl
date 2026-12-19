# Optional world physiology. All values are provisional LW game scales.
# One peak day per mature doe, one draw at its close, one calf if carried
# to term. A full investment yields 63 energy, below the adult energy limit.
const DEER_LIFE=(maturity_days=360,gestation_days=210,daily_cost=.30,
    contact_radius=3.,sample_seconds=CHOICE.interval,half_contact_seconds=600.,
    energy_low=35.,energy_full=75.,max_chance=.90)

Base.@kwdef mutable struct DeerLife
    female::Bool
    born::Int = -DEER_LIFE.maturity_days # elapsed days, founders already mature
    father::Int = 0
    sire::Int = 0                        # pending pregnancy only
    due::Int = 0
    invested::Float64 = 0.
    contacts::Dict{Int,Int} = Dict{Int,Int}()
end
deer_mature(animal,elapsed)=elapsed-animal.born>=DEER_LIFE.maturity_days

# Game assumption, not a measured sex difference. Body cost rises to 110%
# over the first LW year. Only the extra pull towards the mother fades
# during the next year. Founders are adults. No order to leave, new goal,
# or change in herd-wide synchrony, risk, sensory range or kinship.
const DEER_GROWTH=(stag_cost=1.10,fade_days=ISLAND_YEAR.days)
function deer_profile(animal,elapsed)
    animal.female && return DEFAULT_PROFILE
    age=elapsed-animal.born
    size_fraction=clamp(age/DEER_LIFE.maturity_days,0.,1.)
    dependence=1-clamp((age-DEER_LIFE.maturity_days)/DEER_GROWTH.fade_days,0.,1.)
    DeerProfile(1+(DEER_GROWTH.stag_cost-1)*size_fraction,dependence)
end

mutable struct BreedingRun
    trial::MigrationRun
    rut::RutScent
    encounters::DeerEncounters
    life::Vector{DeerLife}
    growth::Bool
    rng::Xoshiro
    calendar_rng::Xoshiro
    receptive::Vector{Int}
    events::Vector{NamedTuple}
    elapsed::Int
    paid::Float64
    delivered::Float64
    lost::Float64
end

"""Opt in on a fresh year-one island. Owns the supplied trial and its rut/encounter state."""
function breeding_run(;trial,rut,encounters,seed,calendar_seed,growth=false)
    island=trial.island_run
    herd=island.herd
    herd.tick==0 && island.pasture.first_day==1 || throw(ArgumentError("start at the first day of year one"))
    n=length(herd.alive)
    length(rut.starts)==length(encounters.does)==length(rut.drives)==n &&
        rut.drives===encounters.drives || throw(ArgumentError("incompatible rut and encounter roster"))
    all(i->encounters.does[i]==(!isnothing(rut.starts[i])) &&
        xor(encounters.does[i],rut.drives[i]>0),1:n) ||
        throw(ArgumentError("each founder needs one adult role"))
    life=[DeerLife(female=female) for female in encounters.does]
    run=BreedingRun(trial,rut,encounters,life,growth,Xoshiro(seed),Xoshiro(calendar_seed),
        Int[],NamedTuple[],0,0.,0.,0.)
    for i in eachindex(life)
        configured_deer_adult!(run,i)
    end
    prepare_deer_day!(run)
    run
end

function prepare_deer_day!(run)
    if run.growth
        herd=run.trial.island_run.herd
        for (i,animal) in pairs(run.life)
            herd.profiles[i]=deer_profile(animal,run.elapsed)
        end
    end
    if iszero(run.elapsed%ISLAND_YEAR.days)
        order=configured_deer_breeding_year!(run,run.elapsed)
        peaks=[(;doe=i,day=1+run.rut.starts[i]÷ISLAND_YEAR.seconds) for i in order]
        push!(run.events,(;kind=:calendar,day=run.elapsed+1,peaks))
    end
    empty!(run.receptive)
    for (i,onset) in pairs(run.rut.starts)
        onset===run.elapsed*ISLAND_YEAR.seconds && run.life[i].due==0 &&
            deer_mature(run.life[i],run.elapsed) && push!(run.receptive,i)
    end
end

# Physical encounters only. The pedigree is a game constraint, never a cue
# passed to navigation. Zero denotes an unknown parent, not a shared parent.
function deer_close_kin(run,i,j)
    mothers=run.trial.island_run.herd.mother
    a,b=run.life[i],run.life[j]
    mothers[j]==i || a.father==j || (mothers[i]!=0 && mothers[i]==mothers[j]) ||
        (a.father!=0 && a.father==b.father)
end

function sample_deer_contacts!(run)
    herd=run.trial.island_run.herd
    cfg=DEER_LIFE
    light=AmbientVision.illumination(herd.tick)
    sight=SENSE.detail_range*AmbientVision.range_factor(:rabbit,light)
    for i in run.receptive
        herd.alive[i] || continue
        doe=run.life[i]
        q=position(herd.animals,i)
        for (j,stag) in pairs(run.life)
            herd.alive[j] && !stag.female && deer_mature(stag,run.elapsed) || continue
            p=position(herd.animals,j)
            distance(p,q)<=cfg.contact_radius && !deer_close_kin(run,i,j) || continue
            !island_wet(herd.world,p,q) && H.clear(herd.world,p,q,herd.obstacle_grid) &&
                visible(herd.world,p,herd.gaze[j],q,sight,herd.obstacle_grid) || continue
            doe.contacts[j]=get(doe.contacts,j,0)+cfg.sample_seconds
        end
    end
end

function deer_conception_chance(energy,seconds)
    cfg=DEER_LIFE
    condition=clamp((energy-cfg.energy_low)/(cfg.energy_full-cfg.energy_low),0.,1.)
    cfg.max_chance*condition*seconds/(seconds+cfg.half_contact_seconds)
end

function finish_deer_peak!(run,i)
    herd=run.trial.island_run.herd
    doe=run.life[i]
    seconds=sum(values(doe.contacts))
    energy=herd.animals.energy[i]
    chance=herd.alive[i] ? deer_conception_chance(energy,seconds) : 0.
    if chance>0 && rand(run.rng)<chance
        # A single lottery over actual contact time, independent of Dict order.
        slot=rand(run.rng,1:seconds)
        for j in sort!(collect(keys(doe.contacts)))
            slot-=doe.contacts[j]
            slot>0 && continue
            doe.sire=j
            doe.due=run.elapsed+DEER_LIFE.gestation_days
            break
        end
    end
    push!(run.events,(;kind=:peak,day=run.elapsed,doe=i,energy,seconds,chance,
        contacts=copy(doe.contacts),father=doe.sire,due=doe.due))
    empty!(doe.contacts)
end

# Append at the boundary after all previous-day decisions and grass debits.
# ID is stable, even after a death. No parent's memory is copied into a calf.
function add_fawn!(run,mother,metabolism=nothing)
    herd=run.trial.island_run.herd
    doe=run.life[mother]
    a=herd.animals
    child=length(run.life)+1
    heading=2pi*rand(run.rng)
    calf=DeerLife(female=rand(run.rng,Bool),born=run.elapsed,father=doe.sire)
    for (field,value) in ((:x,a.x[mother]),(:z,a.z[mother]),(:heading,heading),
            (:energy,doe.invested),(:gut,0.),(:sleepy,0.),(:state,H.REST),
            (:previous_cell,0),(:current_cell,a.current_cell[mother]),(:target,0),
            (:next_sense,herd.tick),(:distance,0.),(:consumed,0.),(:digested,0.),
            (:starvation_ticks,0),(:blocked,0))
        push!(getfield(a,field),value)
    end
    a.counts=vcat(a.counts,zeros(Int,1,length(STATES)))
    push!(herd.alive,true)
    push!(herd.mother,mother)
    push!(herd.profiles,DEFAULT_PROFILE)
    push!(herd.attention,Attention())
    push!(herd.attention[mother].young,YoungTrace(child,(0.,0.),-HERD.memory_seconds))
    push!(herd.rumens,Rumen())
    push!(herd.gaze,heading)
    push!(herd.calling,false)
    push!(herd.moved,false)
    if herd.calls!==nothing
        calls=herd.calls
        push!(calls.timbre,rand(calls.rng))
        push!(calls.familiar,calls.timbre[mother])
        push!(calls.emitted,-CHOICE.interval)
        push!(calls.matched_at,-HERD.memory_seconds)
        push!(calls.bearing_cue,(0.,0.))
    end
    push!(run.trial.migration.memory,SeasonalMemory())
    push!(run.trial.migration.displacement,(0.,0.))
    push!(run.rut.starts,nothing)
    push!(run.rut.drives,0.) # Shared by DeerEncounters.
    push!(run.rut.noses,RutNose())
    push!(run.encounters.does,false)
    push!(run.encounters.observers,EncounterHistory())
    push!(run.life,calf)
    if metabolism!==nothing
        newborn=deer_newborn_body(doe.invested)
        push!(metabolism.bodies,newborn)
        add_forager!(deer_forage(metabolism))
        a.energy[child]=deer_condition(newborn)
    end
    run.delivered+=doe.invested
    push!(run.events,(;kind=:birth,day=run.elapsed,mother,father=calf.father,child,
        female=calf.female,energy=doe.invested))
end

function gestate_deer!(run,i,metabolism=nothing)
    herd=run.trial.island_run.herd
    a=herd.animals
    doe=run.life[i]
    if herd.alive[i] && run.elapsed<=doe.due
        if metabolism===nothing
            cost=min(a.energy[i],DEER_LIFE.daily_cost)
            a.energy[i]-=cost
            starved=a.energy[i]<=0
        else
            body=metabolism.bodies[i]
            cost=deer_gestation_transfer!(body)
            a.energy[i]=deer_condition(body)
            starved=!body.alive
        end
        doe.invested+=cost
        run.paid+=cost
        if starved
            herd.alive[i]=herd.calling[i]=herd.moved[i]=false
            a.starvation_ticks[i]+=1
        end
    end
    if !herd.alive[i]
        run.lost+=doe.invested
        push!(run.events,(;kind=:loss,day=run.elapsed,mother=i,father=doe.sire,energy=doe.invested))
    elseif run.elapsed>=doe.due && herd.world.material[a.current_cell[i]]!=H.WATER
        add_fawn!(run,i,metabolism)
    else
        return # No extra pregnancy debit if the due day ended in water.
    end
    doe.sire=doe.due=0
    doe.invested=0.
end

function finish_deer_day!(run,metabolism=nothing)
    herd=run.trial.island_run.herd
    herd.tick==(run.elapsed+1)*ISLAND_YEAR.seconds || throw(ArgumentError("not a new day boundary"))
    run.elapsed+=1
    for i in eachindex(run.life)
        animal=run.life[i]
        animal.due>0 && gestate_deer!(run,i,metabolism)
        if animal.born>=0 && run.elapsed-animal.born==DEER_LIFE.maturity_days
            mother=herd.mother[i]
            filter!(trace->trace.child!=i,herd.attention[mother].young)
            herd.calls===nothing || (herd.calls.familiar[i]=nothing)
            if herd.alive[i]
                configured_deer_adult!(run,i)
                push!(run.events,(;kind=:mature,day=run.elapsed,id=i,female=animal.female))
            end
        end
    end
    for i in run.receptive
        finish_deer_peak!(run,i)
    end
    prepare_deer_day!(run)
    @assert run.paid≈run.delivered+run.lost+sum(d->d.invested,run.life)
    run
end

# A shared world owns both day boundaries. Only this part runs once per
# second, including the original pre-movement contact sample and digestion.
function breeding_second!(run::BreedingRun;metabolism=nothing,kwargs...)
    island=run.trial.island_run
    if !isempty(run.receptive) && iszero(island.herd.tick%DEER_LIFE.sample_seconds)
        sample_deer_contacts!(run)
    end
    step!(island.herd;island=island.pasture.map,migration=run.trial.migration,
        rut=run.rut,encounters=run.encounters,metabolism,kwargs...)
end

function finish_breeding_day!(run::BreedingRun,metabolism)
    island=run.trial.island_run
    island.herd.tick==(run.elapsed+1)*ISLAND_YEAR.seconds && island.pasture.elapsed_days==run.elapsed ||
        throw(ArgumentError("island day already closed or incomplete"))
    finish_pasture_day!(island.pasture,deer_forage(metabolism))
    finish_migration_day!(run.trial)
    finish_deer_day!(run,metabolism)
end

# Compatibility entry for the original single-second deer experiments.
function step!(run::BreedingRun;metabolism=nothing,kwargs...)
    herd=run.trial.island_run.herd
    if iszero(herd.tick%ISLAND_YEAR.seconds)
        prepare_forage_day!(deer_forage(metabolism),run.elapsed+1)
    end
    observations=breeding_second!(run;metabolism,kwargs...)
    if iszero(herd.tick%ISLAND_YEAR.seconds)
        finish_breeding_day!(run,metabolism)
    end
    observations
end
