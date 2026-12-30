# Local two-person passage. Only the world receives both decisions.
using Random
const D=Dict{String,Any}
check(ok,message)=ok || error(message)
include("../../../src/body/parameters.jl")
include("../../../src/lw/world/moving_world.jl")
include("../../../src/lw/decision/basic_loop.jl")
include("../../../src/lw/configured_paths/passage_probe.jl")

mutable struct SideExperience
    executed::Int
    passed::Int
end

function walker(seed,sides)
    loop=BasicLoop("pass_peer";probabilistic=true,seed)
    experience=Dict(side=>SideExperience(0,0) for side in sides)
    (;loop,experience,sides)
end

function side_candidates(actor,mode)
    # Exposure is not a reward. With no H, log(1+n) gives each side one
    # initial unit of support, then one more per actual movement.
    [D("method"=>side,"question"=>"pass_peer",
       "priority"=>mode.practice ? log1p(actor.experience[side].executed) : 0.)
     for side in actor.sides]
end

function choose_side!(actor,mode,source)
    selected=choose_method!(actor.loop,side_candidates(actor,mode),source)
    side=selected["method"]
    stats=actor.experience[side]
    # Symmetric prior: one pass and one shortfall. Freeze this forecast
    # before observing the other choice or moving. It is not a second bonus.
    expected=(1+stats.passed)/(2+stats.executed)
    (;side,expected,source)
end

function finish_side!(actor,mode,attempt,motion)
    loop=actor.loop
    if loop.trial!==nothing
        check(loop.trial.method==attempt.side,"passage_side_binding")
    end
    executed=motion.travel>0
    observed=executed ? motion.passed : nothing
    evidence=executed && mode.residual ? (attempt.expected,Int(motion.passed)) : nothing
    accepted=resolve_method!(loop,attempt.source,observed,nothing;
        creditable=false,method_forecast=evidence)
    if accepted && executed
        stats=actor.experience[attempt.side]
        stats.executed+=1
        stats.passed+=motion.passed
    end
    accepted && executed
end

# Two equal-speed legs: start -> lateral waypoint at midpoint -> opposite
# start. Axes are relative to the first actor. The second faces backwards.
# In the first leg relative position is (t*dx, (1-t)*gap); the second is
# symmetric. If the discs meet, stop at the first contact, not after crossing.
function pass_motion(gap,offset,first_side,second_side;radius=HUMAN_COLLISION_RADIUS)
    gap>=0 && offset>=0 && radius>0 || throw(ArgumentError("passage dimensions"))
    right_sign(side)=side=="right" ? 1 : side=="left" ? -1 : error("unknown body side")
    first_x=right_sign(first_side)*offset
    second_x=-right_sign(second_side)*offset
    diameter=2radius
    gap<=diameter && return (;passed=false,travel=0.,closest=gap,first_x=0.,second_x=0.)
    dx=first_x-second_x
    span=hypot(gap,dx)
    closest=gap*abs(dx)/span
    leg=hypot(gap/2,offset)
    if closest>diameter
        return (;passed=true,travel=2leg,closest,first_x,second_x)
    end
    contact=(gap^2-sqrt(max(0.,(diameter*span)^2-(gap*dx)^2)))/span^2
    (;passed=false,travel=leg*contact,closest=diameter,
      first_x=first_x*contact,second_x=second_x*contact)
end

function encounter!(first_actor,second_actor,mode,source,gap,offset)
    a=choose_side!(first_actor,mode,source)
    b=choose_side!(second_actor,mode,source)
    motion=pass_motion(gap,offset,a.side,b.side)
    finish_side!(first_actor,mode,a,motion)
    finish_side!(second_actor,mode,b,motion)
    (;a,b,motion)
end
