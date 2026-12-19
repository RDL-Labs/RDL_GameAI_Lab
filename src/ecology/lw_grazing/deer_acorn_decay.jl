# Island experiment. One effective day is a warm, wet LW day. Provisional
# game values, not a fit to measured acorn viability. Even the driest frost
# advances time. Each fall has its own stream, independent of deer and clouds.
const ACORN_DECAY=(cold_c=0.,warm_c=15.,cold_rate=.10,dry_rate=.50,
                   min_days=120.,max_days=180.,seed=20261219)

struct AcornFall
    day::Int
    quantity::Vector{Float64}
    life::Vector{Float64}
end

# Keep extra state outside the old AcornPatch / AutumnForage layouts so the
# original year-end file can be loaded. Only the aggregate enters a bite.
struct AcornDecay
    cells::Vector{Int}
    falls::Vector{AcornFall}
end
function AcornDecay(acorns::AutumnForage)
    all(p->iszero(p.remaining),values(acorns.patches)) ||
        throw(ArgumentError("existing acorns require their fall history"))
    AcornDecay(sort!(collect(keys(acorns.patches))),AcornFall[])
end

@inline function acorn_age_step(temperature,soil_mm)
    cfg=ACORN_DECAY
    warmth=island_ramp(cfg.cold_c,cfg.warm_c,temperature)
    moisture=clamp(soil_mm/ISLAND_WATER.soil_limit,0.,1.)
    island_mix(cfg.cold_rate,1.,warmth)*island_mix(cfg.dry_rate,1.,moisture)
end

function add_acorn_fall!(acorns,decay,day)
    cfg=ACORN_DECAY
    rng=Xoshiro(UInt64[cfg.seed,day])
    qty=Vector{Float64}(undef,length(decay.cells))
    life=similar(qty)
    for (j,k) in pairs(decay.cells)
        patch=acorns.patches[k]
        qty[j]=patch.annual/length(DEER_AUTUMN.fall_days)
        life[j]=island_mix(cfg.min_days,cfg.max_days,rand(rng))
        patch.remaining+=qty[j]
        acorns.fallen+=qty[j]
    end
    push!(decay.falls,AcornFall(day,qty,life))
end

# Loss is linear in effective age. Grazing reduces the stock without
# refreshing its lifetime. The final fraction is removed at life <= step.
function age_acorns!(acorns,decay,vegetation,sky)
    day=vegetation.day
    day==acorns.day && return
    day==acorns.day+1 || throw(ArgumentError("skipped an acorn day"))
    acorns.day=day
    acorns.appetite=autumn_appetite(day)
    if !isempty(decay.falls)
        for (j,k) in pairs(decay.cells)
            patch=acorns.patches[k]
            patch.remaining>0 || continue
            temp=island_temperature(vegetation.map,k,sky.date)+sky.temperature_delta
            step=acorn_age_step(temp,vegetation.cells[k].soil)
            remaining=0.
            for fall in decay.falls
                amount=fall.quantity[j]
                amount>0 || continue
                life=fall.life[j]
                fall.life[j]=max(0.,life-step)
                fall.quantity[j]=life<=step ? 0. : amount*(1-step/life)
                acorns.lost+=amount-fall.quantity[j]
                remaining+=fall.quantity[j]
            end
            patch.remaining=remaining
        end
        filter!(fall->any(>(0),fall.quantity),decay.falls)
    end
    # The new fall starts at full life. No winter or year-boundary purge.
    mod1(day,ISLAND_YEAR.days) in DEER_AUTUMN.fall_days &&
        add_acorn_fall!(acorns,decay,day)
    nothing
end

# At dusk apportion the actual post-grazing stock among the surviving falls.
# Also used once when importing the old total after replaying weather only.
function reconcile_acorn_falls!(acorns,decay;import_stock=false)
    isempty(decay.falls) && !import_stock && return
    for (j,k) in pairs(decay.cells)
        remaining=acorns.patches[k].remaining
        before=sum(f->f.quantity[j],decay.falls;init=0.)
        remaining==before && continue
        before>0 && remaining>=0 && (import_stock || remaining<before) ||
            error("inconsistent acorn stock at cell $k")
        for fall in decay.falls
            fall.quantity[j]=remaining*(fall.quantity[j]/before)
        end
    end
end
