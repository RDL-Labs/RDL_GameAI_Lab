# Dimensionless local trial. A finished cord is supplied, not generated from plants.
const BINDING = (smooth_grip=0.35, moisture_penalty=0.40)

mutable struct Cord
    const tensile::Float64
    used::Bool
    function Cord(tensile::Real)
        0 < tensile <= 1 || throw(ArgumentError("invalid cord strength"))
        new(tensile,false)
    end
end

mutable struct CordJoint <: MaterialJoint
    const cord::Cord
    const limits::NamedTuple{(:a,:cord,:b),NTuple{3,Float64}}
    broken::Bool
end
joint_active(::CordJoint) = true

function cord_grip(s::BondSurface)
    texture = BINDING.smooth_grip + (1-BINDING.smooth_grip)*s.roughness
    texture * (1-BINDING.moisture_penalty*s.moisture) * (1-s.dirt)
end

function bind_cord!(cord::Cord, a::BondSurface, b::BondSurface; tightness=1.)
    0 < tightness <= 1 || throw(ArgumentError("invalid tightness"))
    cord.used && return :already_used
    limits = (a=Float64(tightness)*cord_grip(a),cord=cord.tensile,
              b=Float64(tightness)*cord_grip(b))
    minimum(limits)>0 || return :no_contact
    cord.used = true
    CordJoint(cord,limits,false)
end

# Caller supplies two constraints on the same pair. Equal load while both
# hold, then the survivor carries the full load. No extra synergy multiplier.
struct BoundJoint
    resin::ResinJoint
    cord::CordJoint
end

function joint_strength(j::BoundJoint)
    a,b = joint_strength(j.resin),joint_strength(j.cord)
    max(2min(a,b),max(a,b))
end

function test_joint!(j::BoundJoint, load::Real)
    isfinite(load) && load>=0 || throw(ArgumentError("invalid load"))
    a,b = joint_strength(j.resin),joint_strength(j.cord)
    share = a>0 && b>0 ? load/2 : load
    ra = a>0 ? test_joint!(j.resin,share) : (j.resin.broken ? :broken : :soft)
    rb = b>0 ? test_joint!(j.cord,share) : :broken
    if ra == :held && rb != :held
        ra = test_joint!(j.resin,load)
    elseif rb == :held && ra != :held
        rb = test_joint!(j.cord,load)
    end
    (held=ra==:held || rb==:held, resin=ra, cord=rb)
end
