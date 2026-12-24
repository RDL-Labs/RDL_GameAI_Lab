# Joint foraging. A site is a view of the island patch.
# Only picked portions enter the ordinary human fruit inventory.
const ISLAND_BERRY_PICKUP=(lifetime_days=2,appearance="red_berry_cluster")

function island_berry_sites!(sites,cells,production,window,obstacles,patches)
    patches===nothing && return
    land=window.landscape
    cfg=ISLAND_DISTRICT
    occupied=Set(cells)
    # Preserve the existing site's identity if a nut fall or coastal bed
    # already uses this cell. Deer still have access to all island patches.
    for (i,cell) in enumerate(window.cells)
        k=cell.world_id
        haskey(patches,k) && !(k in occupied) || continue
        x,z=district_center(land,i)
        hypot((x,z).-Tuple(cfg.local_home)...)>cfg.clearing || continue
        district_free(land,obstacles,sites,x,z,cfg.clearance,cfg.clearance) || continue
        push!(sites,(;x,z,stock=island_portions(patches[k]),renewable=false,berry=true,
            food_kind=RDLBody.FRUIT_FOOD,appearance=ISLAND_BERRY_PICKUP.appearance,
            harvested_lifetime_days=ISLAND_BERRY_PICKUP.lifetime_days))
        push!(cells,k)
        # Ripening belongs solely to the island, not the district calendar.
        push!(production,zeros(Int,LWGrazing.DeerHerd.ISLAND_YEAR.days))
    end
end

function award_island_berries!(receipts,tick,k,actors,forage,ecology)
    patch=forage.patches[k]
    stock=patch.remaining
    requested=ecology.berry_demand(forage,k)
    winners=island_pickup_winners(tick,k,actors,stock,requested)
    for actor in actors
        status=actor in winners ? "picked_up" : "not_found"
        push!(receipts,(;actor,cell=k,status,stock,deer_request=requested,
            berry=true,food_kind=RDLBody.FRUIT_FOOD))
    end
    quantity=length(winners)*ISLAND_ACORN_PICKUP.portion
    patch.remaining-=quantity
    patch.picked+=quantity
    winners
end

# Deer have already planned the mixed bite. Debit the human berry awards
# first, then the existing nut allocator settles ALL forage exactly once.
function allocate_island_shared!(life,batch,herd,forage)
    if hasproperty(life,:berry_sites) && !isempty(life.berry_sites)
        for k in collect(keys(batch.claims))
            haskey(life.berry_sites,k) || continue
            actors=pop!(batch.claims,k)
            award_island_berries!(life.receipts,batch.tick,k,actors,forage,life.ecology)
        end
    end
    allocate_island_acorns!(life.receipts,batch,herd,forage,life.ecology)
end

function island_berry_gathering(camp,forage,cells=sort!(collect(keys(forage.patches))))
    ground=LWGrazing.DeerHerd.ground_forage(forage)
    g=island_gathering(camp,ground)
    keys_in_view=collect(cells)
    allunique(keys_in_view) || throw(ArgumentError("duplicate berry site"))
    food=map(keys_in_view) do k
        haskey(forage.patches,k) || throw(ArgumentError("unknown berry patch"))
        x,z=LWGrazing.H.center(ground.world,k).-Tuple(camp.land.origin)
        (;x,z,food_kind=RDLBody.FRUIT_FOOD,appearance=ISLAND_BERRY_PICKUP.appearance,renewable=false)
    end
    prior_picked=sum(p->p.picked,values(forage.patches);init=0.)
    (;g...,patches=forage.patches,cells=keys_in_view,food,prior_picked)
end

island_berry_stock(g)=[island_portions(g.patches[k]) for k in g.cells]

function island_berry_balance(g)
    food_audit!(g.foods,g.people,Int[],0,g.stores)
    @assert all(a->length(g.cargo[a])==g.people.inventory[a],IDS)
    balance=LWGrazing.DeerHerd.berry_balance(g.patches)
    @assert balance.picked==g.prior_picked+g.foods.added[RDLBody.FRUIT_FOOD]*ISLAND_ACORN_PICKUP.portion
    balance
end

# Callback after all deer have planned, before any actual bite. Resolve the
# selected site by world cell, even when the gatherer stands in another cell.
function settle_island_berries!(g,plans,herd,forage)
    ecology=LWGrazing.DeerHerd
    tick=herd.tick
    tick>g.last_tick[] || throw(ArgumentError("already settled berry tick"))
    g.patches===forage.patches && g.ground===ecology.ground_forage(forage) &&
        herd.world===g.ground.world || throw(ArgumentError("unrelated berry ledger"))
    day=g.ground.vegetation.day
    if g.foods.game.expiry_day!=day
        food_expire_batches!(g.foods,NamedTuple[],Int[],0,day)
    end
    empty!(g.receipts)
    claims=island_life_claims(g,g.people,g.food,plans)
    if claims!==nothing
        for (k,actors) in claims
            filter!(actors) do a
                body=g.people.bodies[a]
                body_alive(body) && body.strain<1 && body.damage<1
            end
            winners=award_island_berries!(g.receipts,tick,k,actors,forage,ecology)
            for actor in winners
                deadline=g.foods.game.expiry_day+ISLAND_BERRY_PICKUP.lifetime_days
                food_push!(g.foods,actor,RDLBody.FRUIT_FOOD;deadline,lifetime_days=ISLAND_BERRY_PICKUP.lifetime_days)
                g.foods.added[RDLBody.FRUIT_FOOD]+=1
                g.people.inventory[actor]+=1
                push!(g.cargo[actor],"berry:$(tick):$(actor)")
            end
        end
    end
    ecology.allocate_forage!(herd,forage)
    g.last_tick[]=tick
    nothing
end
