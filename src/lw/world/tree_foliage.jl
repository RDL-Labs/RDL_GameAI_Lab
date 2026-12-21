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

# Provisional LW calendar. A green fruit is visible before a serving can be
# picked. Nuts ripen shortly before the first of the existing three falls.
const TREE_CROP=(fruit_green_day=75,fruit_start_day=91,fruit_end_day=180,
    nut_green_days=45,nut_brown_days=10)

function island_tree_season(land,life,stamp,stock=nothing)
    deer=LWGrazing.DeerHerd
    # Standalone districts only carry their entry date, not the climate grid.
    day=life===nothing ? land.first_day+stamp.participant_days : stamp.world_day
    climate=life===nothing ? nothing : life.run.trial.island_run.pasture.map.climate
    season=(;day=mod1(day,deer.ISLAND_YEAR.days),climate)
    stock===nothing && return season
    # World-side lookup only. Zero denotes a tree contributing to the
    # existing ground crop, never an extra supply on the branches.
    crops=Dict{Int,Int}(c.tree=>c.fruit_site for c in get(land,:tree_crops,()))
    (;season...,crops,stock,production=land.production)
end

function tree_crop(tree,season)
    cfg=TREE_CROP
    d=season.day
    if tree.kind==:broadleaf
        site=get(season.crops,tree.id,-1)
        site<0 && return nothing
    elseif tree.kind in (:fruit,:nut)
        site=tree.kind==:nut ? 0 : tree.food_index
    else
        return nothing
    end
    if site==0
        falls=LWGrazing.DeerHerd.DEER_AUTUMN.fall_days
        first(falls)-cfg.nut_green_days<=d<last(falls) || return nothing
        tone=d<first(falls)-cfg.nut_brown_days ? "green" : "brown"
        return (;tone,shape="capped_ovoid")
    end
    cfg.fruit_green_day<=d<=cfg.fruit_end_day || return nothing
    # A cold or dry site may not produce its first serving on day 91.
    # Keep the green stage until that first yield, not after picking.
    if d<cfg.fruit_start_day || (season.stock[site]==0 &&
            !any(>(0),@view season.production[site][cfg.fruit_start_day:d]))
        return (tone="green",shape="round")
    end
    season.stock[site]>0 ? (tone="red",shape="round") : nothing
end

# An unresolved branch is not evidence of an empty one. Only a lit close
# inspection can confirm absence or distinguish the cap from a round fruit.
function visible_tree_crop(crop,distance,rho,light)
    light>0 || return nothing
    fine=rho=="fine"
    if fine && distance<=TREE_DETAIL_RANGE.near
        return crop===nothing ? (seen=false,) : (;seen=true,crop...)
    end
    if crop!==nothing && crop.tone!="green" &&
            distance<=(fine ? TREE_DETAIL_RANGE.focused : TREE_DETAIL_RANGE.near)
        return (seen=true,tone=crop.tone)
    end
    nothing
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
