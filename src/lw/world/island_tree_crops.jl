# Joint island. Deer already distribute mast over walkable cells beside
# anonymous trunks. Keep that historical ledger intact, including overlapping
# patches. Only show nuts on designated broadleaf trees with such an edge.
function island_tree_crops!(sites,cells,production,land,ground,obstacles)
    resources=scene_tree_resources((;obstacles),land.seed)
    cfg=ISLAND_DISTRICT
    crops=NamedTuple[]
    # Place a pickup within the trunk's own cell, diagonally clear of the
    # collision circle. The surrounding cells remain available for acorns.
    delta=(land.cell-cfg.clearance)/2
    for o in obstacles
        o.kind==WorldFeatures.TREE || continue
        k=o.world_id
        resources.trees[k].kind==:broadleaf || continue
        if tree_food_profile(land.seed,k)==:nut
            any(LWGrazing.H.OFFSETS) do (dx,dz)
                patch=get(ground.acorns.patches,k+dx+dz*land.island_n,nothing)
                patch!==nothing && patch.annual>0
            end || continue
            push!(crops,(tree=k,fruit_site=0))
            continue
        end
        k in cells && continue
        for (dx,dz) in ((1,1),(-1,1),(-1,-1),(1,-1))
            x,z=o.x+dx*delta,o.z+dz*delta
            district_free(land,obstacles,sites,x,z,cfg.clearance,cfg.clearance) || continue
            island_cell_from_district(land,(x,z))==k || continue
            fruit=(;x,z,stock=cfg.fruit_stock,renewable=false,
                food_kind=RDLBody.FRUIT_FOOD,appearance="red_round_fruit")
            # Same summer growth model as the independent district. Each
            # tree's fractional yield is seeded by cell, not by site order.
            calendar=district_production(ground.vegetation.map,k,fruit,k)
            for day in eachindex(calendar)
                TREE_CROP.fruit_start_day<=day<=TREE_CROP.fruit_end_day || (calendar[day]=0)
            end
            stock=island_fruit_on_entry(calendar,land.first_day)
            push!(sites,merge(fruit,(;stock)))
            push!(cells,k)
            push!(production,calendar)
            push!(crops,(tree=k,fruit_site=length(sites)))
            break
        end
    end
    crops
end

function island_fruit_on_entry(calendar,day)
    d=mod1(day,length(calendar))
    TREE_CROP.fruit_start_day<=d<=TREE_CROP.fruit_end_day || return 0
    min(ISLAND_DISTRICT.fruit_stock,sum(@view calendar[TREE_CROP.fruit_start_day:d]))
end

# Joint sites are ordered shared acorns first, then finite fruit. Acorn
# patches stay a concrete vector in the per-second deer refresh loop.
function island_life_sites(ground,cells,food,ecology)
    n=count(f->site_food_kind(f)==RDLBody.RAW_ACORN,food)
    all(i->site_food_kind(food[i])==(i<=n ? RDLBody.RAW_ACORN : RDLBody.FRUIT_FOOD),
        eachindex(cells)) || throw(ArgumentError("invalid island site order"))
    patches=[ground.acorns.patches[cells[i]] for i in 1:n]
    exposed=[ecology.snow_cover(ground.vegetation.cells[cells[i]].snow)<1 for i in 1:n]
    # Falls and snow change only at dawn. Deer or people can only reduce
    # today's supply. Skip dormant sites throughout the per-second loop.
    active_acorns=[i for i in 1:n if exposed[i] && island_portions(patches[i])>0]
    fruit_sites=Dict(cells[i]=>i for i in n+1:length(cells))
    (;patches,exposed,active_acorns,fruit_sites)
end

# Fruit is on the tree, outside the deer ground allocator. Keep the same
# human reach, lottery and single-use receipt contract as a fallen nut.
function island_pick_fruit!(life,claims,stock,tick)
    for k in collect(keys(claims))
        j=get(life.fruit_sites,k,0)
        j==0 && continue
        actors=pop!(claims,k)
        available=stock[j]
        winners=island_pickup_winners(tick,k,actors,available*ISLAND_ACORN_PICKUP.portion,0.)
        stock[j]-=length(winners)
        for actor in actors
            won=actor in winners
            push!(life.receipts,(;actor,cell=k,food_kind=RDLBody.FRUIT_FOOD,status=won ? "picked_up" : "not_found",
                stock=available,covered=false,deer_request=0.))
        end
    end
end
