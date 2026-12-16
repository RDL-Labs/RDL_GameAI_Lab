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
mutable struct RutNose
    inspected::Dict{RutCell,Int}
    cue::RutCue
end
RutNose()=RutNose(Dict{RutCell,Int}(),NO_RUT_CUE)
struct RutScent
    starts::Vector{Union{Nothing,Int}}
    drives::Vector{Float64}
    marks::RutMarks
    noses::Vector{RutNose}
    bearings::Bool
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

function smell_rut!(nose,marks,origin,drive,tick;bearings=true)
    cfg=DEER_SCENT
    cx,cz=rut_cell(origin)
    reach=ceil(Int,cfg.radius/cfg.cell)
    peak=total=0.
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
        signal=strength*(1-gap/cfg.radius)*drive*response
        peak=max(peak,signal)
        total+=signal
        gradient=gradient.+signal.*unit(delta...)
    end
    # One walking incentive, not one vote per footprint. Conflicting
    # directions cancel without amplifying the remaining weak signal.
    nose.cue=RutCue(peak,bearings && total>0 ? gradient./total : (0.,0.))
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
            smell_rut!(nose,rut.marks,position(herd.animals,i),rut.drives[i],tick;bearings=rut.bearings)
        else
            nose.cue=NO_RUT_CUE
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
