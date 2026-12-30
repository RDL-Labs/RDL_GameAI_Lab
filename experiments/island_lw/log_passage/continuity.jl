# Local B5 comparison. Use the recorded front gap before reading a single
# pixel or constructing any candidate. An absent cue is not a clear path.
include("passage.jl")
include("../../../src/body/parameters.jl")
include("../../../src/lw/configured_paths/passage_probe.jl")

# Extra horizontal changes alone. Constant velocity on a straight segment
# costs zero here; distance, vertical effort, time and risk are in passage.jl.
function turn_effort(points,entry,pace)
    vx,vz=0.,entry
    work=0.
    for i in 2:length(points)
        dx,dz=points[i] .- points[i-1]
        scale=pace/hypot(dx,dz)
        nx,nz=dx*scale,dz*scale
        work+=(vx-nx)^2+(vz-nz)^2
        vx,vz=nx,nz
    end
    work+vx^2+(vz-entry)^2 # same heading and pace again after the obstacle
end

function passage_transition(rules,entry,key,points)
    if key=="left" || key=="right"
        # Two ways to execute one path, not two votes. Only the additional
        # effort is varied; keep the B5 time and distance terms identical.
        keep=turn_effort(points,entry,entry)
        walk=turn_effort(points,entry,rules.walk)
        pace=walk<keep ? rules.walk : entry
        return (;pace,cost=rules.weight*min(keep,walk))
    end
    pace=getproperty(rules.approach,Symbol(key))
    # Straight passage. Adjust to the entry pace of the maneuver, then
    # restore the original pace. Do not charge vertical takeoff twice.
    (;pace,cost=rules.weight*((entry-pace)^2+(pace-entry)^2))
end

mutable struct PassageCalls
    inspections::Int
    comparisons::Int
    estimates::Int
end
PassageCalls()=PassageCalls(0,0,0)

function inspect_passage(observation,goal,calls)
    calls.inspections+=1
    obstacle=observe_barrier(observation.pixels,observation.radius,goal)
    obstacle===nothing && return nothing
    # The B5 comparison requires room to draw both bends within view.
    pad=observation.radius+TEST.margin
    0<obstacle.near-pad<obstacle.far+pad<goal || return nothing
    obstacle
end

function review_segment(observation,segment,entry,rules,calls;enrolled,reconsider,goal=TEST.goal)
    # The existing commitment may end before the log. Only after it is
    # interrupted do we need a common destination on the far side.
    status=configured_passage_review(observation.front,observation.reach,segment;enrolled,reconsider)
    status===:inspect || return (;status,report=nothing)
    segment<=goal<=observation.reach || return (status=:observe,report=nothing)
    obstacle=inspect_passage(observation,goal,calls)
    obstacle===nothing && return (status=:observe,report=nothing)
    calls.comparisons+=1
    function transition(key,points)
        calls.estimates+=1
        passage_transition(rules,entry,key,points)
    end
    report=compare_passage(obstacle,observation.radius,"B5";goal,transition)
    (;status=:compare,report)
end
