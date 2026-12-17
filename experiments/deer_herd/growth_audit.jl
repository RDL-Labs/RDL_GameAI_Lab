# Offline family diagnostics. No group labels or measured positions enter
# the animals' observations. One LW day is a reporting scale, not a rule.
include("breeding.jl")
const FAMILY_DAY=DAY÷FAMILY_SAMPLE
const NEAR_MOTHER=Deer.SENSE.detail_range
const FAR_FROM_GROUP=Deer.SENSE.companion_range

struct FamilySample
    point::Deer.Point
    mother::Float64
    founders::Float64
    nearest::Float64
    pair::Bool
    state::UInt8
    mother_state::UInt8
end

# A living sibling or the sire can accompany a deer away from the three
# founder does. Also measure isolation from *all* other living deer.
function family_sample(points,states,i,mother)
    founders=RUT_YEARS.group
    gap(j)=Deer.distance(points[i],points[j])
    near=Inf
    does=Inf
    pair=false
    for j in eachindex(states)
        (j==i || iszero(states[j])) && continue
        d=gap(j)
        near=min(near,d)
        j in founders || continue
        does=min(does,d)
        for k in founders
            if k<j && !iszero(states[k]) && Deer.distance(points[j],points[k])<=NEAR_MOTHER
                pair=true
            end
        end
    end
    FamilySample(points[i],iszero(states[mother]) ? NaN : gap(mother),does,near,pair,states[i],states[mother])
end

far_from_does(s)=isfinite(s.founders) && s.founders>FAR_FROM_GROUP

# Compare simultaneous samples only. An individual series starts at the
# first tick after birth and ends at death or the end of the trial.
function paired_away(earlier,later,a,b)
    offset=(b.day-a.day)*FAMILY_DAY
    @assert offset>=0
    both=near=0
    first_near=last_near=nothing
    for k in 1:min(length(earlier)-offset,length(later))
        x,y=earlier[k+offset],later[k]
        far_from_does(x) && far_from_does(y) || continue
        both+=1
        Deer.distance(x.point,y.point)<=NEAR_MOTHER || continue
        near+=1
        last_near=b.day+1+(k-1)÷FAMILY_DAY
        first_near===nothing && (first_near=last_near)
    end
    (;children=(a.child,b.child),both,near,first_near,last_near)
end

function family_samples(dir,summary,days,births)
    @assert summary.complete && summary.layout=="family" && summary.initial==length(RUT_YEARS.group)+1
    @assert summary.sample==FAMILY_SAMPLE && FAMILY_DAY*FAMILY_SAMPLE==DAY
    @assert summary.days==length(days) && summary.births==length(births)
    trajectories=[FamilySample[] for _ in births]
    n=summary.initial
    open(joinpath(dir,"family.bin"),"r") do file
        for (day,row) in pairs(days)
            @assert day==row.day
            # Native Float64 coordinates and one byte for activity.
            bytes=FAMILY_DAY*n*(2sizeof(Float64)+sizeof(UInt8))
            data=IOBuffer(read(file,bytes))
            points=Vector{Deer.Point}(undef,n)
            states=zeros(UInt8,n)
            for _ in 1:FAMILY_DAY
                for j in 1:n
                    points[j]=(read(data,Float64),read(data,Float64))
                    states[j]=read(data,UInt8)
                    @assert states[j]<=length(Deer.STATES)
                end
                for b in 1:n-summary.initial
                    event=births[b]
                    @assert event.child==summary.initial+b && event.day<day
                    iszero(states[event.child]) && continue
                    push!(trajectories[b],family_sample(points,states,event.child,event.mother))
                end
            end
            @assert eof(data)
            n=length(row.energy)
        end
        @assert eof(file)
    end
    trajectories
end

# Gaps can cross midnight. At death, or if every reference doe is dead,
# stop counting. An interval in progress at the end is not a return.
function away_runs(samples,start_day)
    begin_at=0
    longest=away_days=0
    first_day=last_day=return_day=nothing
    for k in 1:length(samples)+1
        if k<=length(samples) && far_from_does(samples[k])
            iszero(begin_at) && (begin_at=k)
        elseif begin_at>0
            len=k-begin_at
            away_days+=len>=FAMILY_DAY
            if len>longest
                longest=len
                first_day=start_day+(begin_at-1)÷FAMILY_DAY
                last_day=start_day+(k-2)÷FAMILY_DAY
                return_day=nothing
                for q in k:length(samples)
                    if samples[q].founders<=NEAR_MOTHER
                        return_day=start_day+(q-1)÷FAMILY_DAY
                        break
                    end
                end
            end
            begin_at=0
        end
    end
    (;longest,first_day,last_day,return_day,at_least_one_day=away_days)
end

function family_interval(samples,start_day)
    isempty(samples) && return nothing
    close(s)=s.mother<=NEAR_MOTHER
    (;start_day,samples=length(samples),mother_alive=count(s->isfinite(s.mother),samples),
      mother_near=count(close,samples),same_near=count(s->close(s) && s.state==s.mother_state,samples),
      mother_far=count(s->s.mother>FAR_FROM_GROUP,samples),
      graze=count(s->s.state==H.GRAZE,samples),chew=count(s->s.state==Deer.RUMINATE,samples),
      rest=count(s->s.state==H.REST,samples),walk=count(s->s.state==H.SEARCH,samples),
      founders_alive=count(s->isfinite(s.founders),samples),
      far=count(far_from_does,samples),far_with_pair=count(s->far_from_does(s) && s.pair,samples),
      far_alone=count(s->far_from_does(s) && s.nearest>FAR_FROM_GROUP,samples),
      peak_mother=maximum((s.mother for s in samples if isfinite(s.mother));init=0.),
      peak_nearest_doe=maximum((s.founders for s in samples if isfinite(s.founders));init=0.),
      last_nearest_doe=isfinite(last(samples).founders) ? last(samples).founders : nothing,
      runs=away_runs(samples,start_day))
end

function growth_audit(dir)
    rows(name)=[JSON3.read(line) for line in eachline(joinpath(dir,name*".jsonl"))]
    summary=JSON3.read(read(joinpath(dir,"completed.json"),String))
    days=rows("days")
    events=rows("events")
    births=filter(e->e.kind=="birth",events)
    trajectories=family_samples(dir,summary,days,births)
    offspring=map(eachindex(births)) do b
        e=births[b]
        mature=e.day+Deer.DEER_LIFE.maturity_days
        series=trajectories[b]
        @assert length(series)<=(summary.days-e.day)*FAMILY_DAY
        if !any(d->e.child in d.deaths,days)
            @assert length(series)==(summary.days-e.day)*FAMILY_DAY
        end
        split_at=min(Deer.DEER_LIFE.maturity_days*FAMILY_DAY,length(series))
        id=e.child
        includes_mother(d)=d.mother_distance[id]!==nothing
        adult_ends=filter(includes_mother,days[mature+1:end])
        adult_days=length(adult_ends)
        near_ends=count(d->d.mother_distance[id]<=NEAR_MOTHER,adult_ends)
        pre=family_interval(@view(series[1:split_at]),e.day+1)
        adult=family_interval(@view(series[split_at+1:end]),mature+1)
        # Preserve age trends without splitting the longest interval at a
        # window boundary in the adult total.
        bins=[family_interval(@view(series[k:min(k+FAMILY_DAY*30-1,end)]),
                    e.day+1+(k-1)÷FAMILY_DAY) for k in 1:FAMILY_DAY*30:length(series)]
        intake=adult===nothing ? nothing : last(days).consumed[id]-days[mature].consumed[id]
        (;id,birth=e.day,mother=e.mother,female=e.female,adult_days,near_ends,intake,pre,adult,bins)
    end
    pairs_away=[paired_away(trajectories[i],trajectories[j],births[i],births[j])
                for j in eachindex(births) for i in 1:j-1]
    (;summary,events,offspring,pairs_away)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("growth_audit.jl control_dir growth_dir result.json")
    control=growth_audit(ARGS[1])
    growth=growth_audit(ARGS[2])
    @assert control.summary.comparison=="control" && growth.summary.comparison=="growth"
    @assert control.summary.days==growth.summary.days
    for arm in (control,growth), child in arm.offspring
        child.adult===nothing && continue
        println(arm.summary.comparison," ",child.id," ",JSON3.write(child.adult))
    end
    write(ARGS[3],JSON3.write((;near=NEAR_MOTHER,far=FAR_FROM_GROUP,day_samples=FAMILY_DAY,control,growth)))
end
