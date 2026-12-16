# Offline audit only. No labels, masks, or future locations go to Deer.step!.
include("rut_patrol.jl")

# As in ten_days.jl, use transitive 8 LW links. Exclude males as bridges.
# Confirmation spans one encounter separation interval (both endpoints).
# A long leg must exceed the normal maximum companion sight range.
const PATROL_RULE=(link=8.,hold=RUT_YEARS.reunion_gap,away=Deer.SENSE.companion_range)
frame_point(frame,i)=(reinterpret(Float64,frame[2i-1]),reinterpret(Float64,frame[2i]))
doe_ids(mask)=[j for j in DOES if mask & id_bit(j)!=0]
cohort_id(j)=1+(j-1)÷PATROL.size
sample_day(t)=1+t÷DAY

function doe_components!(groups,frame)
    for j in DOES
        groups[j]=frame[ALIVE_ROW] & id_bit(j)
        iszero(groups[j]) && continue
        p=frame_point(frame,j)
        for i in 1:j-1
            (iszero(groups[i]) || groups[i]==groups[j]) && continue
            q=frame_point(frame,i)
            abs(p[1]-q[1])<=PATROL_RULE.link && Deer.distance(p,q)<=PATROL_RULE.link || continue
            merged=groups[i] | groups[j]
            for k in 1:j
                merged & id_bit(k)!=0 && (groups[k]=merged)
            end
        end
    end
    groups
end

# A group is only anchored by at least two of the same females identified
# at every sample in the window. No decision between simultaneous groups.
function confirmed_group(groups,stable)
    confirmed=zero(UInt64)
    while !iszero(stable)
        group=groups[trailing_zeros(stable)+1]
        if count_ones(stable & group)>=VISIT.group_size
            !iszero(confirmed) && return zero(UInt64)
            confirmed=group
        end
        stable &= ~group
    end
    confirmed
end

struct PatrolContact
    tick::Int
    group::UInt64
    witnesses::UInt64
    frame::Vector{UInt64}
    groups::Vector{UInt64}
end

mutable struct StagAudit
    id::Int
    window::Vector{UInt64}
    previous::Union{Nothing,PatrolContact}
    sighted::UInt64
    confirmed::UInt64
    first_day::Union{Nothing,Int}
    mixed_samples::Int
    group_samples::Int
    legs::Vector{NamedTuple}
    recontacts::Dict{Int,NamedTuple}
    daily_previous::Union{Nothing,PatrolContact}
    daily_legs::Vector{NamedTuple}
    doe_samples::Vector{Int}
    seen_days::Vector{Int}
    seen_today::UInt64
end
StagAudit(i,hold)=StagAudit(i,zeros(UInt64,1+cld(hold,PATROL.sample)),nothing,0,0,nothing,0,0,
    NamedTuple[],Dict{Int,NamedTuple}(),nothing,NamedTuple[],zeros(Int,length(DOES)),zeros(Int,length(DOES)),0)

function endpoint(contact,i)
    (;day=sample_day(contact.tick),second=contact.tick%DAY,
        point=round.(frame_point(contact.frame,i);digits=2),group=doe_ids(contact.group),
        identified=doe_ids(contact.witnesses))
end

# Which directly identified members of one group were still together
# far from the male at the other endpoint? Reject lone, merged or dead IDs.
function separate_pairs(near,far,i)
    far_point=frame_point(far.frame,i)
    distant=[j for j in doe_ids(near.witnesses) if !iszero(far.groups[j]) &&
        far.groups[j]!=far.group && Deer.distance(far_point,frame_point(far.frame,j))>PATROL_RULE.away]
    [(j,k) for j in distant for k in distant if j<k && far.groups[j]==far.groups[k]]
end

function compare_contacts!(legs,i,prev,arrival)
    iszero(prev.group & arrival.group) || return
    gap=Deer.distance(frame_point(prev.frame,i),frame_point(arrival.frame,i))
    gap>PATROL_RULE.away || return
    left=separate_pairs(prev,arrival,i)
    joined=separate_pairs(arrival,prev,i)
    push!(legs,(;from=endpoint(prev,i),to=endpoint(arrival,i),
        gap=round(gap;digits=2),elapsed=arrival.tick-prev.tick,left,joined,
        separate=!isempty(left) && !isempty(joined)))
end

function audit_contact!(audit,frame,groups,seen,tick)
    audit.sighted |= seen
    audit.seen_today |= seen
    for j in DOES
        audit.doe_samples[j]+=seen & id_bit(j)!=0
    end
    if !iszero(seen) && audit.first_day===nothing
        audit.first_day=sample_day(tick)
    end
    window=audit.window
    window[1+mod(tick÷PATROL.sample,length(window))]=seen
    stable=reduce(&,window)
    count_ones(stable)>=VISIT.group_size || return
    group=confirmed_group(groups,stable)
    iszero(group) && return
    witnesses=stable & group
    audit.confirmed |= witnesses
    audit.group_samples+=1
    origin=cohort_id(1+trailing_zeros(group))
    origin_bits=((UInt64(1)<<PATROL.size)-1)<<((origin-1)*PATROL.size)
    audit.mixed_samples+=!iszero(group & ~origin_bits)

    prev=audit.previous
    if prev===nothing
        audit.previous=PatrolContact(tick,group,witnesses,copy(frame),copy(groups))
        return
    end
    if iszero(prev.group & group)
        compare_contacts!(audit.legs,audit.id,prev,PatrolContact(tick,group,witnesses,copy(frame),groups))
    end
    # Reuse snapshot storage, including across midnight/year boundaries.
    audit.previous=PatrolContact(tick,group,witnesses,copyto!(prev.frame,frame),copyto!(prev.groups,groups))
    # A later meeting can also follow a merger or movement of the does.
    # Do not promote it to a round trip without a second verified leg.
    for (index,leg) in enumerate(audit.legs)
        (!leg.separate || haskey(audit.recontacts,index)) && continue
        for (j,k) in leg.left
            pair=id_bit(j) | id_bit(k)
            if witnesses & pair==pair
                audit.recontacts[index]=endpoint(audit.previous,audit.id)
                break
            end
        end
    end
end

function finish_patrol_day!(audit,day)
    for j in DOES
        audit.seen_days[j]+=audit.seen_today & id_bit(j)!=0
    end
    audit.seen_today=0
    current=audit.previous
    # A second, coarser check permits other contacts during the transition.
    # Keep the last confirmed group on each day that has a confirmation.
    (current===nothing || sample_day(current.tick)!=day) && return
    if audit.daily_previous!==nothing
        compare_contacts!(audit.daily_legs,audit.id,audit.daily_previous,current)
    end
    audit.daily_previous=deepcopy(current)
end

function patrol_loops(legs)
    # A -> B -> A needs the same identified pair at both A contacts and
    # another pair at both B contacts, on consecutive long legs.
    loops=Int[]
    for k in 2:length(legs)
        a,b=legs[k-1],legs[k]
        a.separate && b.separate && !isdisjoint(a.left,b.joined) &&
            !isdisjoint(a.joined,b.left) && push!(loops,k)
    end
    loops
end

# Post-hoc cross-check. A different subset can be facing the stag on his
# return. Flag changes in full membership and check all samples for mergers
# of the two cores (at least two recurring does each), even without the stag.
function group_round_trips(out,report)
    frames=patrol_frames()
    groups=zeros(UInt64,length(DOES))
    trips=NamedTuple[]
    open(joinpath(out,"samples.bin")) do io
        for stag in report.stags, scale in (:legs,:daily_legs)
            legs=getproperty(stag,scale)
            for k in 2:length(legs)
                a,b=legs[k-1],legs[k]
                a.separate && b.separate || continue
                origin=intersect(a.from.group,b.to.group)
                other=intersect(a.to.group,b.from.group)
                min(length(origin),length(other))>=VISIT.group_size || continue
                unchanged=a.from.group==b.to.group && a.to.group==b.from.group
                other_mask=reduce(|,id_bit.(other))
                linked=shared=sample_count=0
                first_tick=(a.from.day-1)*DAY+a.from.second
                last_tick=(b.to.day-1)*DAY+b.to.second
                seek(io,(a.from.day-1)*sizeof(frames))
                for day in a.from.day:b.to.day
                    read!(io,frames)
                    for n in axes(frames,2)
                        tick=(day-1)*DAY+(n-1)*PATROL.sample
                        first_tick<=tick<=last_tick || continue
                        sample_count+=1
                        frame=@view frames[:,n]
                        doe_components!(groups,frame)
                        linked+=any(j->groups[j] & other_mask!=0,origin)
                        seen=frame[ALIVE_ROW+stag.id-first(STAGS)+1]
                        shared+=seen & other_mask!=0 && any(j->seen & id_bit(j)!=0,origin)
                    end
                end
                @assert sample_count==1+(last_tick-first_tick)÷PATROL.sample
                push!(trips,(;stag.id,scale,leg=k,origin,other,unchanged,start=a.from.day,
                    join=a.to.day,leave=b.from.day,finish=b.to.day,sample_count,linked,shared))
            end
        end
    end
    trips
end

function patrol_totals(audit,rows)
    s=audit.id-first(STAGS)+1
    legs=audit.legs
    annual=map(1:Deer.ISLAND_YEAR.days:length(rows)) do start
        period=start:min(start+Deer.ISLAND_YEAR.days-1,length(rows))
        samples=rows[period]
        (;year=1+(start-1)÷Deer.ISLAND_YEAR.days,days=length(period),
            active=sum(r.active[s] for r in samples),seen=sum(r.seen[s] for r in samples),
            smell=sum(r.smell[s] for r in samples),misses=sum(r.misses[s] for r in samples),
            travel=sum(r.travel[s] for r in samples),legs=count(l->l.to.day in period,legs),
            separate=count(l->l.separate && l.to.day in period,legs))
    end
    (;id=audit.id,first_day=audit.first_day,identified=doe_ids(audit.sighted),
        confirmed=doe_ids(audit.confirmed),group_samples=audit.group_samples,
        mixed_samples=audit.mixed_samples,doe_samples=audit.doe_samples,seen_days=audit.seen_days,
        annual,legs,loops=patrol_loops(legs),recontacts=audit.recontacts,daily_legs=audit.daily_legs,
        daily_loops=patrol_loops(audit.daily_legs))
end

function audit_patrol(out;days=nothing,hold=PATROL_RULE.hold,record_daily=false)
    rows=map(JSON3.read,readlines(joinpath(out,"days.jsonl")))
    complete_check=days===nothing
    if complete_check
        finish=JSON3.read(read(joinpath(out,"completed.json")))
        @assert finish.complete && finish.days==length(rows)==finish.requested
        days=finish.days
    end
    @assert 0<days<=length(rows) && all(j->rows[j].day==j,1:days)
    resize!(rows,days)
    frames=patrol_frames()
    groups=zeros(UInt64,length(DOES))
    audits=[StagAudit(i,hold) for i in STAGS]
    daily=Vector{Vector{Vector{Int}}}()
    previous=[copy(audit.doe_samples) for audit in audits]
    open(joinpath(out,"samples.bin")) do io
        for day in 1:days
            read!(io,frames)
            for k in axes(frames,2)
                frame=@view frames[:,k]
                tick=(day-1)*DAY+(k-1)*PATROL.sample
                doe_components!(groups,frame)
                for (s,audit) in enumerate(audits)
                    seen=frame[ALIVE_ROW+s]
                    @assert seen<id_bit(first(STAGS)) && iszero(seen & ~frame[ALIVE_ROW])
                    audit_contact!(audit,frame,groups,seen,tick)
                end
            end
            for audit in audits
                finish_patrol_day!(audit,day)
            end
            if record_daily
                push!(daily,[a.doe_samples.-previous[s] for (s,a) in enumerate(audits)])
                for (s,a) in enumerate(audits)
                    copyto!(previous[s],a.doe_samples)
                end
            end
        end
        @assert position(io)==days*sizeof(frames)
        if complete_check
            @assert eof(io)
        end
    end
    if record_daily
        @assert complete_check
        write(joinpath(out,"sightings.json"),JSON3.write(daily))
    end
    (;days,hold,alive=rows[end].alive,deaths=[(;r.day,r.deaths) for r in rows if !isempty(r.deaths)],
        seconds=sum(r.seconds for r in rows),stags=[patrol_totals(a,rows) for a in audits])
end

if abspath(PROGRAM_FILE)==@__FILE__
    out=only(ARGS)
    records=audit_patrol(out;record_daily=true)
    report=(;records...,group_trips=group_round_trips(out,records))
    write(joinpath(out,"patrol.json"),JSON3.write(report))
    for stag in report.stags
        println(stag.id," identified ",length(stag.identified)," legs ",length(stag.legs),
            " separate ",count(l->l.separate,stag.legs)," returns ",length(stag.loops))
    end
end
