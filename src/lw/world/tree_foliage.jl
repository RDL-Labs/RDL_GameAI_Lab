# Seasonal island only. Derive the crown once per local tree at dawn, also on
# resume. No per-tree timer, global scan, weather resampling or simulation RNG.
# Provisional LW days relative to the spring and autumn climate midpoints.
const TREE_FOLIAGE = (
    bud_lead_days=16, bud_days=8, opening_days=16, fresh_days=24,
    # Provisional length of the pale flush at conifer branch tips, in LW days.
    conifer_shoot_days=24,
    tint_lead_days=10, mixed_days=12, colored_days=18, shedding_days=16,
    # Warmer spring advances budding, warmer autumn delays tinting. Use the
    # cell's seasonal climate, so a single cold day cannot reverse leaf fall.
    days_per_degree=2., climate_limit_days=24, individual_days=6)

function island_tree_season(land,life,stamp)
    deer=LWGrazing.DeerHerd
    # Standalone districts only carry their entry date, not the climate grid.
    day=life===nothing ? land.first_day+stamp.participant_days : stamp.world_day
    climate=life===nothing ? nothing : life.run.trial.island_run.pasture.map.climate
    (;day=mod1(day,deer.ISLAND_YEAR.days),climate)
end

function tree_foliage(tree,season,appearance_rng)
    tree.kind==:bamboo && return (density="full",tone="green",tips="leaves")
    cfg=TREE_FOLIAGE
    deer=LWGrazing.DeerHerd
    reference=deer.ISLAND_TEMPERATURE.east
    climate=season.climate===nothing ? reference : season.climate[tree.id]
    climate_shift(i)=clamp(round(Int,(climate[i]-reference[i])*cfg.days_per_degree),
        -cfg.climate_limit_days,cfg.climate_limit_days)
    # Continue the tree's own reproducible appearance stream. Adjacent cells
    # share bits of the world ID, so using them directly would stripe the map.
    spread=cfg.individual_days
    offset=rand(appearance_rng,-spread:spread)
    spring,_,autumn,_=deer.ISLAND_YEAR.midpoints
    opening=season.day-(spring-cfg.bud_lead_days-climate_shift(1)+offset)
    tint=season.day-(autumn-cfg.tint_lead_days+climate_shift(3)+offset)
    winter=opening<0 || tint>=cfg.mixed_days+cfg.colored_days+cfg.shedding_days
    if tree.kind==:conifer
        # Evergreen needles stay on the tree. Only a close view can resolve
        # the pale tips against the older needles, even during the flush.
        tips=winter ? "leaves" : opening<cfg.bud_days ? "buds" :
            opening<cfg.bud_days+cfg.conifer_shoot_days ? "pale_shoots" : "leaves"
        return (density="full",tone=winter ? "blue_green" : "deep_green",tips=tips)
    end
    if winter
        return (density="bare",tone=nothing,tips="twigs")
    elseif opening<cfg.bud_days
        return (density="bare",tone=nothing,tips="buds")
    elseif opening<cfg.bud_days+cfg.opening_days
        return (density="thin",tone="pale_green",tips="opening")
    elseif opening<cfg.bud_days+cfg.opening_days+cfg.fresh_days
        return (density="full",tone="pale_green",tips="leaves")
    elseif tint<0
        return (density="full",tone="green",tips="leaves")
    elseif tint<cfg.mixed_days
        return (density="full",tone="mottled",tips="leaves")
    end
    density=tint<cfg.mixed_days+cfg.colored_days ? "full" : "thin"
    (;density,tone=rand(appearance_rng,("red","gold")),tips="leaves")
end
