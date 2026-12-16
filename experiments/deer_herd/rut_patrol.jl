# Free-ranging stags. Origin cohorts and sighting IDs are observational only.
include("rut_years.jl")
using Random

const PATROL=(center=(1240.,10.),groups=5,size=6,males=3,group_radius=100.,
    spread=3.,male_radius=32.,calendar_seed=20261217,sample=Deer.CHOICE.interval)
const DOES=1:PATROL.groups*PATROL.size
const STAGS=last(DOES).+(1:PATROL.males)
const ALIVE_ROW=2last(STAGS)+1
patrol_frames()=Matrix{UInt64}(undef,ALIVE_ROW+length(STAGS),DAY÷PATROL.sample)
id_bit(i)=UInt64(1)<<(i-1)

function patrol_state()
    c=PATROL
    offset(r,i,n)=r .* reverse(sincospi(2i/n))
    positions=[c.center.+offset(c.group_radius,g,c.groups).+offset(c.spread,j,c.size)
        for g in 0:c.groups-1 for j in 0:c.size-1]
    append!(positions,[c.center.+offset(c.male_radius,j,c.males) for j in 0:c.males-1])
    @assert minimum(Deer.distance(positions[i],positions[j]) for i in STAGS for j in DOES)>Deer.SENSE.companion_range
    run=Deer.seasonal_herd(positions,zeros(Int,length(positions));
        seed=RUT_YEARS.seed,habitat_seed=RUT_YEARS.terrain,collective_walk=true)
    rut=Deer.configured_deer_rut(run.herd;does=Tuple(i=>0 for i in DOES),
        stags=Tuple(i=>RUT_YEARS.drive for i in STAGS))
    encounters=Deer.configured_deer_encounters(rut;search_H=true,fade_expansion=true)
    (;trial=Deer.migration_run(run),rut,encounters)
end

# Each column is one pre-movement sample. Native Float64 x,z, then UInt64
# alive mask and one doe recognition mask per stag. Bit 0 = animal 1.
function patrol_frame!(frames,k,herd)
    a=herd.animals
    alive=zero(UInt64)
    for i in eachindex(a.x)
        frames[2i-1,k]=reinterpret(UInt64,Float64(a.x[i]))
        frames[2i,k]=reinterpret(UInt64,Float64(a.z[i]))
        herd.alive[i] && (alive|=id_bit(i))
    end
    frames[ALIVE_ROW,k]=alive
    light=Deer.AmbientVision.illumination(herd.tick)
    factor=Deer.AmbientVision.range_factor(:rabbit,light)
    for (s,i) in enumerate(STAGS)
        mask=zero(UInt64)
        if herd.alive[i]
            p=Deer.position(a,i)
            for j in DOES
                herd.alive[j] || continue
                q=Deer.position(a,j)
                Deer.distance(p,q)<=Deer.SENSE.detail_range*factor || continue
                sight=Deer.SENSE.companion_range*Deer.P.vision_factor(true,herd.moved[j],false)*factor
                Deer.visible(herd.world,p,herd.gaze[i],q,sight,herd.obstacle_grid) && (mask|=id_bit(j))
            end
        end
        frames[ALIVE_ROW+s,k]=mask
    end
end

function patrol_day!(state,frames)
    (;trial,rut,encounters)=state
    run=trial.island_run
    herd=run.herd
    a=herd.animals
    before=copy(herd.alive)
    distance=copy(a.distance)
    day=run.pasture.elapsed_days+1
    @assert herd.tick==(day-1)*DAY
    season=trial.migration.season
    active=zeros(Int,length(STAGS))
    seen=zero(active)
    smell=zero(active)
    misses=zero(active)
    for t in 0:DAY-1
        tick=herd.tick
        k=iszero(t%PATROL.sample) ? 1+t÷PATROL.sample : 0
        k>0 && patrol_frame!(frames,k,herd)
        observations=Deer.step!(trial;rut,encounters,flight_mode=:sync)
        for (s,i) in enumerate(STAGS)
            obs=observations[i]
            obs===nothing && continue
            if k>0
                @assert !iszero(frames[ALIVE_ROW+s,k])==obs.doe_seen
            end
            active[s]+=1
            seen[s]+=obs.doe_seen
            smell[s]+=rut.noses[i].cue.signal>0
            for p in encounters.observers[i].places
                misses[s]+=p.check.misses>0 && p.check.missed_at==tick
            end
        end
    end
    @assert run.pasture.elapsed_days==day
    @assert trial.migration.guide===nothing && trial.migration.lesson===nothing
    @assert a.consumed≈a.gut.+a.digested.+getfield.(herd.rumens,:downstream)
    (;day,season,alive=count(herd.alive),deaths=findall(before .& .!herd.alive),
        active,seen,smell,misses,travel=a.distance[STAGS].-distance[STAGS],energy=copy(a.energy),
        positions=[Deer.position(a,i) for i in eachindex(herd.alive)])
end

function run_patrol(out;days=RUT_YEARS.years*Deer.ISLAND_YEAR.days)
    days>0 || throw(ArgumentError("positive days required"))
    mkpath(out)
    any(name->ispath(joinpath(out,name)),("calendar.json","days.jsonl","samples.bin","completed.json","STOP")) &&
        error("use a fresh output directory")
    println("Seasonal island: ",days," days | ",PATROL," | movement seed ",RUT_YEARS.seed,
        " terrain ",RUT_YEARS.terrain," | staggered autumn peak, drive ",RUT_YEARS.drive,
        " | collective walk, sight, scent, temporal cues, place H and fading expansion ON",
        " | no guide, forced visits, kinship, humans, births or predators")
    flush(stdout)
    started=time_ns()
    state=patrol_state()
    frames=patrol_frames()
    @assert iszero(DAY%PATROL.sample)
    rng=Xoshiro(PATROL.calendar_seed)
    calendar=NamedTuple[]
    open(joinpath(out,"samples.bin"),"w") do trace
        open(joinpath(out,"days.jsonl"),"w") do log
            for day in 1:days
                isfile(joinpath(out,"STOP")) && break
                if iszero((day-1)%Deer.ISLAND_YEAR.days)
                    order=Deer.configured_deer_staggered_rut!(state.rut,day-1,rng)
                    push!(calendar,(;first_day=1+state.rut.starts[first(order)]÷DAY,order))
                    write(joinpath(out,"calendar.json"),JSON3.write(calendar))
                end
                tm=@timed patrol_day!(state,frames)
                row=tm.value
                write(trace,frames)
                flush(trace)
                println(log,JSON3.write((;row...,seconds=tm.time,gc=tm.gctime)))
                flush(log)
                if day==1 || iszero(day%RUT_YEARS.report_days) || !isempty(row.deaths)
                    println("day ",day," alive ",row.alive," deaths ",row.deaths," seen ",row.seen,
                        " elapsed ",round((time_ns()-started)/1e9;digits=2))
                    flush(stdout)
                end
            end
        end
    end
    balance=island_stag_balance(state)
    completed=state.trial.island_run.pasture.elapsed_days
    summary=(;config=PATROL,requested=days,days=completed,complete=days==completed,
        seconds=(time_ns()-started)/1e9,balance)
    write(joinpath(out,"completed.json"),JSON3.write(summary))
    println(JSON3.write(summary))
    summary
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_patrol(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-patrol") : only(ARGS))
end
