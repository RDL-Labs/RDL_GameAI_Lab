# Matched releases on three reaches of the 20261216 island. Regions and
# bank labels describe initial positions and are never sent to the deer.
const RIVER_REACHES=((name=:east,x=1056,z=134),(name=:west,x=-628,z=60),
                     (name=:north,x=264,z=862))
const BANK_OFFSET=60
const BANK_SIDES=(:west,:east)

function bank_founders()
    founders=NamedTuple[]
    for reach in RIVER_REACHES, (side,sign) in zip(BANK_SIDES,(-1,1))
        centre=(reach.x+sign*BANK_OFFSET,reach.z)
        for offset in VISIT.offsets
            push!(founders,(;reach=reach.name,side,female=true,point=centre.+offset))
        end
        push!(founders,(;reach=reach.name,side,female=false,point=Float64.(centre)))
    end
    founders
end

# Alternative release on the same terrain seed. For each climate zone, take
# the walkable cell nearest its walkable-area centroid that admits the entire
# VISIT formation in the same zone. No scoring by food or winter conditions.
const ZONE_CENTRES=(north=(-15.,1083.),alpine=(-121.,133.),west=(-713.,-49.),
                    east=(647.,101.),south=(-1359.,-1251.),coast=(-209.,-427.))

function zone_founders()
    founders=NamedTuple[]
    for reach in Deer.ISLAND_ZONES
        centre=ZONE_CENTRES[reach]
        for offset in VISIT.offsets
            push!(founders,(;reach,side=:none,female=true,point=centre.+offset))
        end
        push!(founders,(;reach,side=:none,female=false,point=centre))
    end
    founders
end

function river_bank_state(founders=bank_founders())
    island=Deer.seasonal_herd([f.point for f in founders],zeros(Int,length(founders));
        seed=RUT_YEARS.seed,habitat_seed=RUT_YEARS.terrain,collective_walk=true)
    for (i,f) in pairs(founders)
        f.side==:none || continue
        k=island.herd.animals.current_cell[i]
        Deer.ISLAND_ZONES[island.pasture.map.zone[k]]==f.reach || error("wrong release zone for $i")
        H.clear(island.herd.world,f.point,f.point,island.herd.obstacle_grid) || error("blocked release for $i")
    end
    rut=Deer.configured_deer_rut(island.herd;
        does=Tuple(i=>0 for (i,f) in pairs(founders) if f.female),
        stags=Tuple(i=>RUT_YEARS.drive for (i,f) in pairs(founders) if !f.female))
    encounters=Deer.configured_deer_encounters(rut;search_H=true,fade_expansion=true)
    (;trial=Deer.migration_run(island),rut,encounters)
end
