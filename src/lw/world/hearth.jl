# Local world model only. Times are integer LW seconds. Parameters are
# provisional game scales, not physical constants or actor decisions.
const HEARTH_RULES = (
    # One dry unit gives one flame second. A fully damp large branch takes
    # longer to dry than a full bed of embers lasts. Other dry wood can help.
    wood_per_size=480, drying_s_per_size=180, wood_per_ash=60,
    # Residual heat, not a second wood stock. One burning second adds one
    # second of glow up to the cap. At the threshold a roast is still possible.
    ember_cap_s=120, strong_ember_s=30, heat_radius=1.25, roast_heat=2,
    # Local calibration only. At this rain rate an exposed flame just
    # breaks even. Fixed-point cooling preserves fractions across calls.
    rain_balance_mm_h=8., heat_units_per_s=1024,
    handoff_radius=1.25, # Direct local handoff only. No long-range transport.
    starter_ember_s=1, # Minimum living seed. Sustained heat comes from the branch.
    # Integer heat stages shared with resin and clay. Light uses the existing
    # local point-source scale. These give radii 8, 0.8 and 0.2 LW respectively.
    flame=(heat=3, light_source=.16), embers=(heat=2, light_source=.0016),
    faint=(heat=1, light_source=.0001), out=(heat=0, light_source=0.),
    radius=.20, height=.50)

# Designer-side relations, never installed as an individual's knowledge.
# Heat is an exposure shared during an interval, ash is a finite byproduct.
const HEARTH_RELATIONS = (
    (operation=:illuminate, needs=(:sun,:above_horizon,:clear_sky,:exposed_surface), gives=(:direct_sunlight,)),
    (operation=:dry, needs=(:damp,:open_air,:direct_sunlight), gives=(:faster_drying,)),
    (operation=:wet, needs=(:rain,:exposed_surface), gives=(:damp,)),
    (operation=:cover, needs=(:roof,:beneath), gives=(:overhead_cover,)),
    (operation=:shelter, needs=(:rain,:overhead_cover), gives=(:rain_blocked,)),
    (operation=:cool, needs=(:rain,:exposed_surface,:heat), gives=(:rain_heat_loss,)),
    (operation=:shelter, needs=(:rain_blocked,:heat), gives=(:sheltered_heat,)),
    (operation=:extinguish, needs=(:rain_heat_loss,:heat_exhausted), gives=(:fire_out,)),
    (operation=:preserve, needs=(:dry,:rain_blocked), gives=(:kept_dry,)),
    (operation=:wet, needs=(:wet_soil,:ground_contact), gives=(:damp,)),
    (operation=:dry, needs=(:damp,:open_air), gives=(:dry,)),
    (operation=:feed_branch, needs=(:branch,:dry), gives=(:dry_wood,)),
    (operation=:feed_branch, needs=(:branch,:damp), gives=(:damp_branch,)),
    (operation=:dry, needs=(:damp_branch,:heat), gives=(:dry_wood,)),
    (operation=:dry, needs=(:damp_branch,:open_air), gives=(:dry_wood,)),
    (operation=:dry, needs=(:wet_clay,:open_air), gives=(:dry_clay,)),
    (operation=:dry, needs=(:wet_clay,:gentle_heat), gives=(:dry_clay,)),
    (operation=:ignite, needs=(:fire_starter,:dry_wood), gives=(:live_ember,)),
    (operation=:burn, needs=(:dry_wood,:live_ember), gives=(:light,:heat,:wood_ash)),
    (operation=:illuminate, needs=(:torch,:light), gives=(:lit_surroundings,)),
    (operation=:illuminate, needs=(:hearth,:light), gives=(:lit_surroundings,)),
    (operation=:glow, needs=(:live_ember,), gives=(:light,:heat)),
    (operation=:share_embers, needs=(:live_ember,:nearby_hearth), gives=(:live_ember,)),
    (operation=:collect, needs=(:wood_ash,), gives=(:collected_ash,)),
    (operation=(:hold_over_heat,:turn), needs=(:heat,:food,:facility), gives=(:heated_food,)),
    (operation=:soften, needs=(:heat,:hard_resin), gives=(:soft_resin,)),
    (operation=:fire_clay, needs=(:heat,:dry_clay), gives=(:ceramic,)))

hearth_uses(material::Symbol) = filter(r -> material in r.needs, HEARTH_RELATIONS)
hearth_sources(product::Symbol) = filter(r -> product in r.gives, HEARTH_RELATIONS)

struct DryingBranch
    ready_dose::Int
    wood::Int
    water::Moisture.Load
end

mutable struct Hearth
    const position::NTuple{2,Float64}
    const kind::Symbol
    now_s::Int
    hot_s::Int
    ember_s::Int             # Whole LW ticks left, including a partial last tick.
    ember_spent::Int         # Fraction already lost, in heat units. Never a second stock.
    dry_wood::Int
    const drying::Vector{DryingBranch}
    water_added::Float64
    supplied::Int
    burned::Int
    collected_ash::Int
    function Hearth(x, z; kind::Symbol=:hearth, now_s::Int=0, ember_s::Int=0)
        kind in (:hearth,:torch) || throw(ArgumentError("unknown fire fixture"))
        position = (Float64(x),Float64(z))
        all(isfinite,position) && now_s>=0 && 0<=ember_s<=HEARTH_RULES.ember_cap_s ||
            throw(ArgumentError("invalid hearth initial state"))
        new(position,kind,now_s,0,ember_s,0,0,DryingBranch[],0.,0,0,0)
    end
end

@inline fire_heat_units(fire::Hearth) = fire.ember_s*HEARTH_RULES.heat_units_per_s-fire.ember_spent
@inline fire_reserve_s(fire::Hearth) = fire_heat_units(fire)/HEARTH_RULES.heat_units_per_s

@inline function fire_phase(wood::Int, ember_s::Int, spent::Int=0)
    ember_s == 0 && return :out
    wood > 0 && return :flame
    ember_s-(spent>0) >= HEARTH_RULES.strong_ember_s ? :embers : :faint
end
fire_phase(fire::Hearth) = fire_phase(fire.dry_wood,fire.ember_s,fire.ember_spent)

# Fixture appearance is independent of the world's calculation resolution.
# Normalise the torch flame to the existing camp marker. The smaller source
# reaches half as far in the default light field, also used for heat reach.
const TORCH_LIGHT_RATIO = CAMP_TORCH_DEFAULTS.light_source / HEARTH_RULES.flame.light_source
const TORCH_HEAT_RADIUS = HEARTH_RULES.heat_radius * sqrt(TORCH_LIGHT_RATIO)

@inline function fire_output(kind::Symbol,phase::Symbol)
    rules = HEARTH_RULES
    stage = phase == :flame ? rules.flame : phase == :embers ? rules.embers :
            phase == :faint ? rules.faint : rules.out
    torch = kind == :torch
    (;stage.heat, light_source=torch ? stage.light_source*TORCH_LIGHT_RATIO : stage.light_source,
      heat_radius=torch ? TORCH_HEAT_RADIUS : rules.heat_radius)
end
fire_output(fire::Hearth) = fire_output(fire.kind,fire_phase(fire))

function fire_heat_at(fire::Hearth, point)
    output = fire_output(fire)
    hypot(point[1]-fire.position[1],point[2]-fire.position[2]) <= output.heat_radius ? output.heat : 0
end

# Rebuild the local light field on a phase change. A dead hearth emits no
# visual object and does not turn into a new shadow-casting obstacle.
function fire_visual(fire::Hearth)
    phase = fire_phase(fire)
    phase == :out && return nothing
    shape = fire.kind == :torch ? CAMP_TORCH_DEFAULTS : HEARTH_RULES
    (x=fire.position[1], z=fire.position[2], radius=shape.radius, height=shape.height,
     color="orange", solid=false, light_source=fire_output(fire.kind,phase).light_source)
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
    available = donor.ember_s-(donor.ember_spent>0)
    seconds <= min(available,HEARTH_RULES.ember_cap_s-receiver.ember_s) || return false
    donor.ember_s -= seconds
    receiver.ember_s += seconds
    true
end

# Local world capability only. The scene designates an existing reusable
# object by ID, as for a fishing rod. No auto-pickup, tool creation or MB
# grant. The caller advances the fire before use and refreshes its window.
function ignite!(fire::Hearth, spec, items, world, actor)
    starter_id = item_field(spec,:fire_starter_item_id,nothing)
    items !== nothing && item_integer(starter_id) && starter_id > 0 || return false
    starter = get(items["items"],starter_id,nothing)
    starter !== nothing && starter["location"] == ITEM_HELD && starter["owner"] == actor || return false
    item_can_use_body(world.bodies[actor]) || return false
    fire.ember_s == 0 && fire.dry_wood > 0 || return false
    # The item clock is in microseconds. A later pickup cannot ignite a past fire.
    fire.now_s >= cld(items["clock_us"],1_000_000) || throw(ArgumentError("fire predates tool state"))
    position = world.positions[actor]
    hypot((position .- fire.position)...) <= HEARTH_RULES.handoff_radius || return false
    any(o->segment_hit(position,fire.position,o,0.),world.obstacles) && return false
    fire.ember_s = HEARTH_RULES.starter_ember_s
    true
end

# A local transfer at the current world time. Only a live tree slot or a
# fallen branch can supply fuel. A copied TreePiece is not a second holding.
function feed_branch!(fire::Hearth, source::Union{TreeResources,BranchWeather},
                      piece::TreePiece, day::Int; moisture=0.)
    _transfer_branch!(fire,piece,moisture) do
        source isa TreeResources && return take_tree_piece!(source,piece,day)
        day >= source.trees.last_harvest_day || throw(ArgumentError("past tree state unavailable"))
        pick_fallen_branch!(source,piece) !== nothing
    end
end

# Validate the fuel and water loads before withdrawing from any source.
function _transfer_branch!(withdraw!,fire::Hearth,piece::TreePiece,moisture)
    piece.part == :branch || throw(ArgumentError("expected branch fuel"))
    wetness = wood_surface(piece; moisture).moisture
    rules = HEARTH_RULES
    wood = round(Int,piece.size * rules.wood_per_size)
    wood > 0 || throw(ArgumentError("empty branch"))
    water = Moisture.Load(piece.size,wetness * piece.size,
                          rules.drying_s_per_size * Moisture.DRYING.heat)
    drying_dose = Moisture.required(water)
    ready_dose = Base.checked_add(fire_dose(fire), drying_dose)
    total = Base.checked_add(fire.supplied, wood)
    withdraw!() || return false
    fire.supplied = total
    fire.water_added += water.initial
    if drying_dose == 0
        fire.dry_wood += wood
    else
        push!(fire.drying, DryingBranch(ready_dose,wood,water))
        sort!(fire.drying; by=b->b.ready_dose, rev=true)
    end
    true
end

# Island trees use the global cell index as their world_id. A fallen branch
# can also stay damp against wet soil. The larger cue sets one fraction,
# without adding the same rain twice. Harvest directly into the pile so
# later changes in the source cell never rehydrate harvested wood.
function feed_island_branch!(pile::Hearth, source::Union{TreeResources,BranchWeather},
                             piece::TreePiece, day::Int, surface::LWGrazing.DeerHerd.SurfaceWetness)
    island = LWGrazing.DeerHerd
    moisture = island.surface_wetness(surface,piece.id,day)
    if source isa BranchWeather
        soil = surface.vegetation.cells[piece.id].soil
        moisture = max(moisture,clamp(soil/island.ISLAND_WATER.soil_limit,0.,1.))
    end
    feed_branch!(pile,source,piece,day;moisture)
end

# Inside a live fire all pending branches share one exposure clock. Read
# individual loads only when inspecting moisture or working on a cold pile.
fire_dose(fire::Hearth) = Base.checked_mul(fire.hot_s,Moisture.DRYING.heat)
function fire_water(fire::Hearth)
    retained = 0.
    capacity = fire.dry_wood / HEARTH_RULES.wood_per_size
    for branch in fire.drying
        dose = Moisture.required(branch.water) - (branch.ready_dose-fire_dose(fire))
        retained += Moisture.project(branch.water,dose).retained
        capacity += branch.water.capacity
    end
    (;supplied=fire.water_added, retained, evaporated=fire.water_added-retained,
      fraction=capacity > 0 ? retained/capacity : 0.)
end

function finish_drying!(fire::Hearth)
    while !isempty(fire.drying) && last(fire.drying).ready_dose <= fire_dose(fire)
        fire.dry_wood += pop!(fire.drying).wood
    end
end

# The branches are spread on the cold hearth. A single world call advances
# both clocks. The neighbouring source may die mid-interval. No ember transfer.
function spread_branches!(pile::Hearth, until_s::Int; heater=nothing, sun::Bool=false, wind::Bool=false)
    until_s >= pile.now_s || throw(ArgumentError("drying time rewind"))
    pile.ember_s == 0 || throw(ArgumentError("expected a cold pile"))
    elapsed = until_s-pile.now_s
    Base.checked_mul(elapsed,Moisture.DRYING.heat) # Validate before advancing the source.
    hot = 0
    if heater !== nothing
        heater !== pile && heater.now_s == pile.now_s || throw(ArgumentError("drying source clock"))
        function receive!(source,span)
            fire_heat_at(source,pile.position) > 0 && (hot += span)
        end
        advance_fire!(heater,until_s;expose=receive!)
    end
    dose = Moisture.exposure(hot;heat=1) + Moisture.exposure(elapsed-hot;sun,wind)
    for i in eachindex(pile.drying)
        branch = pile.drying[i]
        pile.drying[i] = DryingBranch(branch.ready_dose-dose,branch.wood,branch.water)
    end
    finish_drying!(pile)
    pile.now_s = until_s
    fire_water(pile)
end

# Constant liquid rain intensity for this interval. The island's daily
# precipitation total alone does not specify an intensity or a duration.
@inline function fire_rain_loss(fire::Hearth,rain_mm_h,roofs)
    isfinite(rain_mm_h) && rain_mm_h>=0 || throw(ArgumentError("invalid rain intensity"))
    (iszero(rain_mm_h) || under_roof(roofs,fire.position)) && return 0
    rules = HEARTH_RULES
    # No tick can remove more than a full bed plus one second of generation.
    cooling = min(rain_mm_h/rules.rain_balance_mm_h,rules.ember_cap_s+1)
    round(Int,cooling*rules.heat_units_per_s)
end

# World resolution is chosen by the information required over the interval.
# An explicit level is a minimum. Even a distant torch must handle drying
# and all heat recipients. No information about the observer's MB enters here.
@inline function world_fire_rho(fire::Hearth; rain_mm_h=0.,roofs=(),kwargs...)
    _fire_rho(fire,fire_rain_loss(fire,rain_mm_h,roofs);kwargs...)
end

@inline function _fire_rho(fire::Hearth,loss::Int; rho::Symbol=:auto, distant::Bool=false,
                           expose=nothing, combustion=nothing)
    rho in (:auto,:low,:medium,:high) || throw(ArgumentError("unknown world fire rho"))
    (rho == :high || combustion !== nothing || !isempty(fire.drying) ||
     loss>0 || fire.ember_spent>0) && return :high
    (rho == :medium || expose !== nothing) && return :medium
    rho == :low || distant || fire.kind == :torch ? :low : :medium
end

# Low rho. Integrate the remaining dry flame and glow in closed form, even
# across several phase boundaries. Always project from the last committed
# state. Feeding, handoff and ash collection cannot leave a stale deadline.
@inline function dry_fire_projection(fire::Hearth, until_s::Int)
    until_s >= fire.now_s || throw(ArgumentError("fire time rewind"))
    isempty(fire.drying) || throw(ArgumentError("dry forecast has a pending drying event"))
    elapsed = until_s - fire.now_s
    flame = fire.ember_s == 0 ? 0 : min(elapsed,fire.dry_wood)
    glow = fire.ember_s + min(flame,HEARTH_RULES.ember_cap_s-fire.ember_s)
    spent = min(elapsed-flame,glow)
    fraction = glow==spent || flame>HEARTH_RULES.ember_cap_s-fire.ember_s ? 0 : fire.ember_spent
    (;dry_wood=fire.dry_wood-flame, ember_s=glow-spent, ember_spent=fraction,
      hot_s=fire.hot_s+flame+spent, burned=fire.burned+flame)
end

# For light-only consumers. Previewing a later instant never consumes time
# needed by heating work. Forecast intervals assume no further interaction.
function dry_fire_signal(fire::Hearth, until_s::Int)
    state = dry_fire_projection(fire,until_s)
    phase = fire_phase(state.dry_wood,state.ember_s,state.ember_spent)
    flame_left = phase == :flame ? state.dry_wood : 0
    glow_left = state.ember_s + min(flame_left,HEARTH_RULES.ember_cap_s-state.ember_s)
    (;phase, fire_output(fire.kind,phase)..., flame_left, glow_left)
end

# Duration until the next event. A drying boundary can rekindle a fire.
# At exactly 30 s of glow there is still one usable roasting second.
@inline function fire_interval_s(fire::Hearth, phase::Symbol, detailed::Bool, loss::Int=0)
    phase == :out && return typemax(Int)
    rules = HEARTH_RULES
    unit = rules.heat_units_per_s
    heat = fire_heat_units(fire)
    if phase == :flame
        span = fire.dry_wood
        net = unit-loss
        if net<0
            span = min(span,cld(heat,-net))
        elseif detailed && net>0 && heat<rules.ember_cap_s*unit
            span = min(span,cld(rules.ember_cap_s*unit-heat,net))
        end
    elseif phase == :embers
        span = fld(heat-rules.strong_ember_s*unit,unit+loss)+1
    else
        span = cld(heat,unit+loss)
    end
    if detailed && !isempty(fire.drying)
        remaining = last(fire.drying).ready_dose-fire_dose(fire)
        span = min(span,cld(remaining,Moisture.DRYING.heat))
    end
    span
end

"""
Stable light/heat over [now_s, end_s). The world may keep just this signal
until end_s. Commit the clock before interacting, saving, or reading fuel.
Discard the window on a change of rain, roof, fuel, ignition or ember transfer.
This never authorises skipping work for heat recipients or scene changes.
"""
function fire_window(fire::Hearth, limit_s::Int; rho::Symbol=:auto, distant::Bool=false,
                     rain_mm_h=0., roofs=())
    limit_s >= fire.now_s || throw(ArgumentError("fire time rewind"))
    loss = fire_rain_loss(fire,rain_mm_h,roofs)
    level = _fire_rho(fire,loss;rho,distant)
    phase = fire_phase(fire)
    span = min(limit_s-fire.now_s,fire_interval_s(fire,phase,level == :high,loss))
    (;phase, fire_output(fire.kind,phase)..., end_s=fire.now_s+span)
end

"""
Advance to an absolute LW second. Emit constant-phase intervals [start, end)
for simultaneous exposures. Reading the light or heat never advances time.
Only the world clock calls this once, irrespective of observer count.
Callbacks may update the recipients, but must not change the hearth.
Advance to the time of a fuel addition, handoff or weather change before
applying it. rain_mm_h and roofs describe the whole elapsed interval.
"""
@inline function advance_fire!(fire::Hearth, until_s::Int; rho::Symbol=:auto, distant::Bool=false,
                               expose=nothing, combustion=nothing, rain_mm_h=0., roofs=())
    loss = fire_rain_loss(fire,rain_mm_h,roofs)
    level = _fire_rho(fire,loss; rho, distant, expose, combustion)
    until_s >= fire.now_s || throw(ArgumentError("fire time rewind"))
    # Most single-tick calls stay within a dry flame or a cold interval.
    # No changes of flux are observable on this path.
    if expose === nothing && combustion === nothing && level != :high
        elapsed = until_s-fire.now_s
        if fire.ember_s == 0
            fire.now_s = until_s
            return :out
        elseif elapsed < fire.dry_wood
            fire.now_s = until_s
            fire.hot_s += elapsed
            fire.dry_wood -= elapsed
            fire.burned += elapsed
            fire.ember_s += min(elapsed,HEARTH_RULES.ember_cap_s-fire.ember_s)
            return :flame
        end
    end
    if level == :low
        state = dry_fire_projection(fire,until_s)
        fire.dry_wood = state.dry_wood
        fire.ember_s = state.ember_s
        fire.hot_s = state.hot_s
        fire.burned = state.burned
        fire.now_s = until_s
        return fire_phase(fire)
    end
    _advance_fire_intervals!(fire,until_s,level == :high,expose,combustion,loss)
end

# Integrate one phase in fixed-point units. While flaming, net production
# can be positive, zero or negative. Without fuel a live bed also cools
# naturally. Only the final tick can run out partway through its losses.
@inline function fire_heat_after(heat,phase,span,loss)
    phase == :out && return 0
    unit = HEARTH_RULES.heat_units_per_s
    cap = HEARTH_RULES.ember_cap_s*unit
    net = (phase == :flame ? unit : -unit)-loss
    # Even the smallest nonzero rate crosses the full range in cap ticks.
    clamp(heat+net*min(cap,span),0,cap)
end

function fire_flux(phase,span,flame_s,heat,remaining,loss)
    unit = HEARTH_RULES.heat_units_per_s
    used = flame_s+(heat-remaining)/unit
    natural = 0.
    if phase == :embers || phase == :faint
        # Charge natural cooling first on each tick, even on a partial
        # last tick. The loss breakdown is independent of call grouping.
        last_heat = heat-(span-1)*(unit+loss)
        natural = span-1+min(unit,last_heat)/unit
    end
    rain = min(used-natural,span*(loss/unit))
    (;span,flame_s,glow_formed_s=flame_s,glow_used_s=used,
      natural_loss_s=natural,rain_loss_s=rain,overflow_s=used-natural-rain)
end

# Medium rho follows changes of heating/lighting. High rho also resolves
# the onset of simultaneous flaming and ember consumption at saturation.
# The proxy for active char is remaining glow time, not a second wood stock.
function _advance_fire_intervals!(fire::Hearth, until_s::Int, detailed::Bool, expose, combustion, loss::Int)
    unit = HEARTH_RULES.heat_units_per_s
    while fire.now_s < until_s
        phase = fire_phase(fire)
        span = min(until_s-fire.now_s,fire_interval_s(fire,phase,detailed,loss))
        expose === nothing || expose(fire,span)
        flame_s = phase == :flame ? span : 0
        heat = fire_heat_units(fire)
        remaining = fire_heat_after(heat,phase,span,loss)
        if combustion !== nothing
            combustion(fire,fire_flux(phase,span,flame_s,heat,remaining,loss))
        end
        fire.now_s += span
        phase == :out && continue
        fire.hot_s += span
        fire.dry_wood -= flame_s
        fire.burned += flame_s
        fire.ember_s = cld(remaining,unit)
        fire.ember_spent = fire.ember_s*unit-remaining
        finish_drying!(fire)
    end
    fire_phase(fire)
end
