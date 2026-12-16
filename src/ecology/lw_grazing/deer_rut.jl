# Optional reproductive scent for the deer herd. As with prey scent, the
# ground holds anonymous, fading marks. A planner receives only local cues.
include("../../lw/configured_paths/deer_rut.jl")

# Trial scales, not field measurements. Even a running doe travels at most
# one cell width between samples. A stamp lasts a quarter LW day. No wind.
# The nose samples within the base detail radius, independently of daylight.
# Within one walking interval a spot becomes familiar; recover over 10 intervals.
const DEER_SCENT_CELL=4.
const DEER_SCENT=(cell=DEER_SCENT_CELL,interval=floor(Int,DEER_SCENT_CELL/BODY.flee_speed),
    lifetime=ISLAND_YEAR.seconds÷4,
    radius=SENSE.detail_range,inspected=BODY.walk_speed*CHOICE.interval,
    recovery=10*CHOICE.interval,walk_score=CHOICE.regroup,pull=HERD.attraction)
const RutCell=Tuple{Int,Int}
struct RutMark
    point::Point
    strength::Float64
    tick::Int
end
const RutMarks=Dict{RutCell,RutMark}
struct RutCue
    signal::Float64
    direction::Point
end
const NO_RUT_CUE=RutCue(0.,(0.,0.))

# Provisional time resolution. Compare about one walking choice apart.
# One habituation cycle sets the decay scale and the maximum sample gap.
# One ordinary stride towards a full-strength point sets the noise scale.
const DEER_SCENT_TIME=(sample=CHOICE.interval,span=DEER_SCENT.recovery,
    noise=BODY.walk_speed/DEER_SCENT.radius)
struct RutSample
    tick::Int
    point::Point
    level::Float64
    trend::Point
end
mutable struct RutNose
    inspected::Dict{RutCell,Int}
    cue::RutCue
    sample::Union{Nothing,RutSample}
end
RutNose()=RutNose(Dict{RutCell,Int}(),NO_RUT_CUE,nothing)
struct RutScent
    starts::Vector{Union{Nothing,Int}}
    drives::Vector{Float64}
    marks::RutMarks
    noses::Vector{RutNose}
    bearings::Bool
    temporal::Bool
end

rut_cell(point)=floor.(Int,point./DEER_SCENT.cell)
function rut_strength(mark,tick)
    age=tick-mark.tick
    0<=age<DEER_SCENT.lifetime || return 0.
    mark.strength*(1-age/DEER_SCENT.lifetime)
end

# Keep only the strongest remaining signal per cell. A weaker new deposit
# cannot rejuvenate the stronger old one. No individual ID or route index.
function leave_rut_mark!(marks,point,strength,tick)
    strength>0 || return
    key=rut_cell(point)
    old=get(marks,key,nothing)
    if old===nothing || strength>=rut_strength(old,tick)
        marks[key]=RutMark(point,strength,tick)
    end
end

# Only self-displacement, elapsed time and received intensity. Neither the
# depositing animal's direction nor the age or location of a mark is an input.
function rut_trend!(nose,origin,level,tick)
    cfg=DEER_SCENT_TIME
    previous=nose.sample
    if level<=0
        nose.sample=nothing
        return (0.,0.)
    end
    if previous===nothing || tick<previous.tick || tick-previous.tick>=cfg.span
        nose.sample=RutSample(tick,origin,level,(0.,0.))
        return (0.,0.)
    end
    elapsed=tick-previous.tick
    elapsed<cfg.sample && return previous.trend
    delta=origin.-previous.point
    difference=level-previous.level
    evidence=difference/(abs(difference)+cfg.noise)
    # A dip between two marks can weaken the earlier hypothesis. Only a
    # rise during actual motion can suggest another direction.
    trend=previous.trend.*((1-elapsed/cfg.span)*(1+min(0.,evidence))).+
          unit(delta...).*max(0.,evidence)
    trend=trend./max(1.,hypot(trend...))
    nose.sample=RutSample(tick,origin,level,trend)
    trend
end

function smell_rut!(nose,marks,origin,drive,tick;bearings=true,temporal=false)
    cfg=DEER_SCENT
    cx,cz=rut_cell(origin)
    reach=ceil(Int,cfg.radius/cfg.cell)
    peak=total=level=0.
    gradient=(0.,0.)
    for x in cx-reach:cx+reach,z in cz-reach:cz+reach
        key=(x,z)
        mark=get(marks,key,nothing)
        mark===nothing && continue
        delta=mark.point.-origin
        gap=hypot(delta...)
        gap<cfg.radius || continue
        strength=rut_strength(mark,tick)
        strength>0 || continue
        # Local adaptation belongs to this nose only. Do not pull back
        # repeatedly to the strongest point that was just examined.
        gap<=cfg.inspected && (nose.inspected[key]=tick)
        elapsed=tick-get(nose.inspected,key,tick-cfg.recovery)
        response=min(1.,elapsed/cfg.recovery)
        received=strength*(1-gap/cfg.radius)
        level=max(level,received)
        signal=received*drive*response
        peak=max(peak,signal)
        total+=signal
        gradient=gradient.+signal.*unit(delta...)
    end
    # One walking incentive, not one vote per footprint. Conflicting
    # directions cancel without amplifying the remaining weak signal.
    direction=bearings && total>0 ? gradient./total : (0.,0.)
    if temporal && bearings && drive>0
        trend=rut_trend!(nose,origin,level,tick)
        # Replace part of the spatial direction, keeping the incentive and
        # the total steering budget unchanged for this observation.
        if total>0
            direction=direction.*(1-hypot(trend...)).+trend
        end
    else
        nose.sample=nothing
    end
    nose.cue=RutCue(peak,direction)
end

function sense_rut!(rut,herd)
    length(rut.noses)==length(herd.alive) || throw(DimensionMismatch("rut roster differs from herd"))
    tick=herd.tick
    cfg=DEER_SCENT
    if tick%cfg.recovery==0
        filter!(entry->tick-entry.second.tick<cfg.lifetime,rut.marks)
        for nose in rut.noses
            filter!(entry->tick-entry.second<cfg.recovery,nose.inspected)
        end
    end
    # Sample the same ground for all listeners before laying any new marks.
    for i in eachindex(herd.alive)
        nose=rut.noses[i]
        if herd.alive[i] && rut.drives[i]>0
            smell_rut!(nose,rut.marks,position(herd.animals,i),rut.drives[i],tick;
                bearings=rut.bearings,temporal=rut.temporal)
        else
            nose.cue=NO_RUT_CUE
            nose.sample=nothing
        end
    end
    tick%cfg.interval==0 || return
    for i in eachindex(herd.alive)
        start=rut.starts[i]
        (start===nothing || !herd.alive[i]) && continue
        strength=configured_deer_emission(tick,start)
        leave_rut_mark!(rut.marks,position(herd.animals,i),strength,tick)
    end
end
