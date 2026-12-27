# Local world model only. Times are integer LW seconds. Parameters are
# provisional game scales, not physical constants or actor decisions.
const HEARTH_RULES = (
    # One dry unit gives one flame second. A fully damp large branch takes
    # longer to dry than a full bed of embers lasts. Other dry wood can help.
    wood_per_size=480, drying_s_per_size=180, wood_per_ash=60,
    # Residual heat, not a second wood stock. One burning second adds one
    # second of glow up to the cap. At the threshold a roast is still possible.
    ember_cap_s=120, strong_ember_s=30, heat_radius=1.25, roast_heat=2,
    handoff_radius=1.25, # Direct local handoff only. No long-range transport.
    # Integer heat stages shared with resin and clay. Light uses the existing
    # local point-source scale. These give radii 8, 0.8 and 0.2 LW respectively.
    flame=(heat=3, light_source=.16), embers=(heat=2, light_source=.0016),
    faint=(heat=1, light_source=.0001), out=(heat=0, light_source=0.),
    radius=.20, height=.50)

# Designer-side relations, never installed as an individual's knowledge.
# Heat is an exposure shared during an interval, ash is a finite byproduct.
const HEARTH_RELATIONS = (
    (operation=:feed_branch, needs=(:branch,:dry), gives=(:dry_wood,)),
    (operation=:feed_branch, needs=(:branch,:damp), gives=(:damp_branch,)),
    (operation=:dry, needs=(:damp_branch,:heat), gives=(:dry_wood,)),
    (operation=:burn, needs=(:dry_wood,:live_ember), gives=(:light,:heat,:wood_ash)),
    (operation=:glow, needs=(:live_ember,), gives=(:light,:heat)),
    (operation=:share_embers, needs=(:live_ember,:nearby_hearth), gives=(:live_ember,)),
    (operation=:collect, needs=(:wood_ash,), gives=(:collected_ash,)),
    (operation=(:hold_over_heat,:turn), needs=(:heat,:food,:facility), gives=(:heated_food,)),
    (operation=:soften, needs=(:heat,:hard_resin), gives=(:soft_resin,)),
    (operation=:fire_clay, needs=(:heat,:dry_clay), gives=(:ceramic,)))

hearth_uses(material::Symbol) = filter(r -> material in r.needs, HEARTH_RELATIONS)
hearth_sources(product::Symbol) = filter(r -> product in r.gives, HEARTH_RELATIONS)

struct DryingBranch
    ready_hot_s::Int
    wood::Int
end

mutable struct Hearth
    const position::NTuple{2,Float64}
    now_s::Int
    hot_s::Int
    ember_s::Int
    dry_wood::Int
    const drying::Vector{DryingBranch}
    supplied::Int
    burned::Int
    collected_ash::Int
    function Hearth(x, z; now_s::Int=0, ember_s::Int=0)
        position = (Float64(x),Float64(z))
        all(isfinite,position) && now_s>=0 && 0<=ember_s<=HEARTH_RULES.ember_cap_s ||
            throw(ArgumentError("invalid hearth initial state"))
        new(position,now_s,0,ember_s,0,DryingBranch[],0,0,0)
    end
end

function fire_phase(fire::Hearth)
    fire.ember_s == 0 && return :out
    fire.dry_wood > 0 && return :flame
    fire.ember_s >= HEARTH_RULES.strong_ember_s ? :embers : :faint
end

function fire_heat_at(fire::Hearth, point)
    hypot(point[1]-fire.position[1],point[2]-fire.position[2]) <= HEARTH_RULES.heat_radius || return 0
    HEARTH_RULES[fire_phase(fire)].heat
end

# Rebuild the local light field on a phase change. A dead hearth emits no
# visual object and does not turn into a new shadow-casting obstacle.
function fire_visual(fire::Hearth)
    phase = fire_phase(fire)
    phase == :out && return nothing
    rules = HEARTH_RULES
    (x=fire.position[1], z=fire.position[2], radius=rules.radius, height=rules.height,
     color="orange", solid=false, light_source=rules[phase].light_source)
end

# Local adapter for the shared roasting motion only. Ordinary LW facilities
# and non-thermal work are unchanged. Test the station, not the actor's light.
roasting_facilities(fire::Hearth, facilities) =
    filter(f -> fire_heat_at(fire,(f.x,f.z)) >= HEARTH_RULES.roast_heat, facilities)

function fire_balance(fire::Hearth)
    damp = sum(branch.wood for branch in fire.drying; init=0)
    made, remainder = divrem(fire.burned, HEARTH_RULES.wood_per_ash)
    (;supplied=fire.supplied, dry=fire.dry_wood, damp, burned=fire.burned,
      ash=made-fire.collected_ash, collected=fire.collected_ash, remainder)
end

function collect_ash!(fire::Hearth)
    available = div(fire.burned, HEARTH_RULES.wood_per_ash) - fire.collected_ash
    fire.collected_ash += available
    available
end

# The transferred amount is remaining glow time. Do not copy the heat
# balance, move ash or auto-ignite a cold hearth from the presence of wood.
function share_embers!(donor::Hearth, receiver::Hearth, seconds::Int)
    seconds > 0 || throw(ArgumentError("expected positive ember duration"))
    donor.now_s == receiver.now_s || throw(ArgumentError("hearth clocks differ"))
    donor === receiver && return false
    dx, dz = donor.position .- receiver.position
    hypot(dx,dz) <= HEARTH_RULES.handoff_radius || return false
    seconds <= min(donor.ember_s,HEARTH_RULES.ember_cap_s-receiver.ember_s) || return false
    donor.ember_s -= seconds
    receiver.ember_s += seconds
    true
end

# A local transfer at the current world time. Only a live tree slot or a
# fallen branch can supply fuel. A copied TreePiece is not a second holding.
function feed_branch!(fire::Hearth, source::Union{TreeResources,BranchWeather},
                      piece::TreePiece, day::Int; moisture=0.)
    piece.part == :branch || throw(ArgumentError("expected branch fuel"))
    wetness = wood_surface(piece; moisture).moisture
    rules = HEARTH_RULES
    wood = round(Int,piece.size * rules.wood_per_size)
    wood > 0 || throw(ArgumentError("empty branch"))
    drying_s = ceil(Int,wetness * piece.size * rules.drying_s_per_size)
    ready_s = Base.checked_add(fire.hot_s, drying_s)
    total = Base.checked_add(fire.supplied, wood)
    if source isa TreeResources
        take_tree_piece!(source,piece,day) || return false
    else
        day >= source.trees.last_harvest_day || throw(ArgumentError("past tree state unavailable"))
        pick_fallen_branch!(source,piece) === nothing && return false
    end
    fire.supplied = total
    if drying_s == 0
        fire.dry_wood += wood
    else
        push!(fire.drying, DryingBranch(ready_s,wood))
        sort!(fire.drying; by=b->b.ready_hot_s, rev=true)
    end
    true
end

"""
Advance to an absolute LW second. Emit constant-phase intervals [start, end)
for simultaneous exposures. Reading the light or heat never advances time.
Only the world clock calls this once, irrespective of observer count.
The exposure callback may update the recipients, but must not change the
hearth. Advance to the time of a fuel addition or handoff before applying it.
"""
function advance_fire!(fire::Hearth, until_s::Int; expose=nothing)
    until_s >= fire.now_s || throw(ArgumentError("fire time rewind"))
    rules = HEARTH_RULES
    while fire.now_s < until_s
        phase = fire_phase(fire)
        span = until_s - fire.now_s
        if phase != :out
            # Last strong second counts. Newly dried wood ignites only if
            # there is still some heat at the start of the next interval.
            boundary = phase == :flame ? fire.dry_wood :
                       phase == :embers ? fire.ember_s - rules.strong_ember_s + 1 : fire.ember_s
            span = min(span, boundary)
            isempty(fire.drying) || (span = min(span,last(fire.drying).ready_hot_s-fire.hot_s))
        end
        expose === nothing || expose(fire,span)
        fire.now_s += span
        phase == :out && continue
        fire.hot_s += span
        if phase == :flame
            fire.dry_wood -= span
            fire.burned += span
            fire.ember_s += min(span,rules.ember_cap_s-fire.ember_s)
        else
            fire.ember_s -= span
        end
        while !isempty(fire.drying) && last(fire.drying).ready_hot_s <= fire.hot_s
            fire.dry_wood += pop!(fire.drying).wood
        end
    end
    fire_phase(fire)
end
