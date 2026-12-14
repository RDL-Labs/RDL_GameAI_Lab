# One local stock unit supplies a bundle for one standard cord.
# Relative traits are game inputs, not measured plant properties.
const FIBER_PROFILES = (
    grass=(length=0.60, section=0.55, flexibility=0.95),
    vine=(length=0.95, section=0.85, flexibility=0.85))
const ROOT_FIBER = (min_length=0.55, min_section=0.60, stiffness_loss=0.50)
const TWIST_RULES = (short_retention=0.40, stiff_retention=0.50)

struct FiberBundle
    length::Float64
    section::Float64
    flexibility::Float64
    damage::Float64
    function FiberBundle(length,section,flexibility,damage)
        0 < length <= 1 && 0 < section <= 1 && 0 <= flexibility <= 1 &&
            0 <= damage <= 1 || throw(ArgumentError("invalid fiber traits"))
        new(length,section,flexibility,damage)
    end
end

function root_fibers(piece::TreePiece; damage=0.)
    piece.part == :root || throw(ArgumentError("expected a root"))
    r = ROOT_FIBER
    FiberBundle(r.min_length+(1-r.min_length)*piece.size,
                r.min_section+(1-r.min_section)*piece.size,
                1-r.stiffness_loss*piece.hardness,damage)
end

function fiber_tensile(f::FiberBundle)
    r = TWIST_RULES
    overlap = r.short_retention + (1-r.short_retention)*f.length
    twist = r.stiff_retention + (1-r.stiff_retention)*f.flexibility
    f.section * overlap * twist * (1-f.damage)
end

# Grass and vines share basket stock. Resolve failure before withdrawing material.
function make_cord!(world::Materials.World, source::Symbol; damage=0.)
    hasproperty(FIBER_PROFILES,source) || throw(ArgumentError("unknown fiber stock"))
    profile = FIBER_PROFILES[source]
    stock = world.transport
    field = source == :grass ? :long_grass : :vines
    count = getfield(stock,field)
    count > 0 || return :insufficient_fiber
    fibers = FiberBundle(profile.length,profile.section,profile.flexibility,damage)
    strength = fiber_tensile(fibers)
    strength > 0 || return :unusable
    cord = Cord(strength)
    setfield!(stock,field,count-1)
    cord
end

# Local combined harvest and manufacture. A stale root cannot produce a second cord.
function make_cord!(trees::TreeResources, root::TreePiece, day::Int; damage=0.)
    strength = fiber_tensile(root_fibers(root;damage))
    strength > 0 || return :unusable
    cord = Cord(strength)
    take_tree_piece!(trees,root,day) || return :unavailable
    cord
end
