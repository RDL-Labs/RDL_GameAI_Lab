# Local dimensionless model. Material defaults supply missing surface traits;
# the joint calculation itself has no material or recipe keys.
const ADHESION = (wood_porosity=0.75, stone_porosity=0.10, wood_roughness=0.50,
    smooth_contact=0.40, base_wetting=0.50, moisture_penalty=0.85,
    cohesion=0.80, max_area=1.0)

struct BondSurface
    roughness::Float64
    porosity::Float64
    moisture::Float64
    dirt::Float64
    function BondSurface(r,p,m,d)
        all(x->0<=x<=1,(r,p,m,d)) || throw(ArgumentError("surface traits outside [0,1]"))
        new(r,p,m,d)
    end
end

function wood_surface(piece::TreePiece; roughness=ADHESION.wood_roughness,
                      porosity=ADHESION.wood_porosity, moisture=0., dirt=0.)
    piece.part in (:branch,:root) || throw(ArgumentError("expected woody part"))
    BondSurface(roughness,porosity,moisture,dirt)
end
stone_surface(stone; roughness=stone.roughness, porosity=ADHESION.stone_porosity,
              moisture=0., dirt=0.) = BondSurface(roughness,porosity,moisture,dirt)

function surface_grip(s::BondSurface)
    # Moderate texture catches resin; extreme unevenness reduces contact.
    texture = 1 - (1-ADHESION.smooth_contact)*(2s.roughness-1)^2
    wetting = ADHESION.base_wetting + (1-ADHESION.base_wetting)*s.porosity
    texture * wetting * (1-ADHESION.moisture_penalty*s.moisture) * (1-s.dirt)
end

abstract type MaterialJoint end

mutable struct ResinJoint <: MaterialJoint
    const resin::ResinLump
    const limits::NamedTuple{(:a,:resin,:b),NTuple{3,Float64}}
    broken::Bool
end

function bond!(resin::ResinLump, a::BondSurface, b::BondSurface; area=1.)
    0 < area <= ADHESION.max_area || throw(ArgumentError("invalid contact area"))
    resin.bonded && return :already_used
    resin.phase == :soft || return :too_hard
    contact = Float64(area)*resin.warmth/RESIN_RULES.thermal_capacity
    limits = (a=contact*surface_grip(a),resin=Float64(area)*ADHESION.cohesion,
              b=contact*surface_grip(b))
    minimum(limits)>0 || return :no_contact
    joint = ResinJoint(resin,limits,false)
    resin.bonded = true
    joint
end

joint_active(joint::ResinJoint) = joint.resin.phase == :hard

function joint_strength(joint::MaterialJoint)
    (joint.broken || !joint_active(joint)) && return 0.
    minimum(joint.limits)
end

function test_joint!(joint::MaterialJoint, load::Real)
    isfinite(load) && load>=0 || throw(ArgumentError("invalid load"))
    joint.broken && return :broken
    load <= joint_strength(joint) && return :held
    joint.broken = true
    joint_active(joint) ? argmin(joint.limits) : :soft
end
