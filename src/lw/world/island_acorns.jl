# Stage 3. One raw food item is provisionally one island forage unit:
# 1/24 of a tree's annual crop, or one of eight portions per fall. This is
# an aggregate serving, not a botanical seed or a conversion between bodies.
const ISLAND_ACORN_PICKUP=(portion=1.,seed=20261220)

"""Join an empty camp to the existing island. Save this WITH the run so the
ground reference, last settlement and human food ledger survive together.
With mobile=true, derive a separate terrain view at each participant's feet."""
function island_gathering(camp,ground;mobile=false)
    all(iszero,values(camp.people.inventory)) || throw(ArgumentError("expected empty camp"))
    stores=Dict(a=>0 for a in IDS)
    cargo=Dict(a=>Union{Nothing,String}[] for a in IDS)
    # No duplicate human sites or district replenishment. The only entry
    # to this food ledger is an award from an island cell.
    foods=food_resources((typed_food=true,food_batch_expiry=true),camp.people,
        NamedTuple[],Int[],0,stores)
    (;camp.land,camp.people,ground,foods,stores,cargo,mobile,last_tick=Ref(-1),receipts=NamedTuple[])
end

function island_pickup_balance(gathering,ecology)
    (;ground,foods,people,stores)=gathering
    food_audit!(foods,people,Int[],0,stores)
    @assert all(a->length(gathering.cargo[a])==people.inventory[a],IDS)
    picked=foods.added[RDLBody.RAW_ACORN]*ISLAND_ACORN_PICKUP.portion
    balance=ecology.acorn_balance(ground.acorns;picked)
    (;balance...,picked)
end

# Only the result of one's own attempt can enter a later action / learning
# path. Never report another actor's claim, the hidden stock or the cause.
function island_pickup_result(gathering,tick,actor)
    tick==gathering.last_tick[] || return nothing
    for receipt in gathering.receipts
        receipt.actor==actor || continue
        return (status=receipt.status,received=Int(receipt.status=="picked_up"))
    end
    nothing
end

# Freeze one pickup request per person at their feet before deer planning.
# Group by the world cell, even when the actual pickup points differ.
function island_pickup_requests(gathering,tick,actors)
    tick>gathering.last_tick[] || throw(ArgumentError("already settled pickup tick"))
    claims=Dict{Int,Vector{String}}()
    for actor in sort!(unique(collect(actors)))
        actor in IDS || throw(ArgumentError("unknown gatherer"))
        point=gathering.people.positions[actor]
        k=island_cell_from_district(island_actor_land(gathering,actor),point)
        push!(get!(Vector{String},claims,k),actor)
    end
    (;tick,claims)
end

# Proportional lottery for indivisible portions. Clamp BEFORE rounding to
# leave any sub-portion on the ground for a continuous bite or a later fall.
# Cell-local randomness never advances any animal, weather or policy stream.
function island_pickup_winners(tick,k,actors,available,deer_request)
    cfg=ISLAND_ACORN_PICKUP
    capacity=min(length(actors),floor(Int,available/cfg.portion))
    capacity>0 || return String[]
    demand=length(actors)*cfg.portion+deer_request
    available>=demand && return actors
    quota=min(capacity,length(actors)*available/demand)
    rng=Random.Xoshiro(UInt64[cfg.seed,tick,k])
    count=floor(Int,quota)+(rand(rng)<quota-floor(quota))
    Random.shuffle(rng,actors)[1:count]
end

"""Run once after all deer requests, before any recorded bites. The caller
passes a batch from this tick. Keep world diagnostics out of actor memory."""
function settle_island_pickups!(gathering,batch,herd,forage,ecology)
    (;ground,people,foods)=gathering
    batch.tick==herd.tick && batch.tick>gathering.last_tick[] ||
        throw(ArgumentError("stale or repeated pickup tick"))
    ground===ecology.ground_forage(forage) && ground.world===herd.world ||
        throw(ArgumentError("unrelated island food ledger"))
    empty!(gathering.receipts)
    allocate_island_acorns!(gathering.receipts,batch,herd,forage,ecology)
    for receipt in gathering.receipts
        receipt.status=="picked_up" || continue
        food_push!(foods,receipt.actor,RDLBody.RAW_ACORN)
        people.inventory[receipt.actor]+=1
        push!(gathering.cargo[receipt.actor],"island:$(batch.tick):$(receipt.actor)")
        foods.added[RDLBody.RAW_ACORN]+=1
    end
    gathering.last_tick[]=batch.tick
    nothing
end

# Both the contact probe and the full human executor use the same ground
# debits. Only the caller issues food, using its own inventory/operation IDs.
function allocate_island_acorns!(receipts,batch,herd,forage,ecology)
    ground=ecology.ground_forage(forage)
    awards=Dict{Int,Float64}()
    for (k,actors) in batch.claims
        patch=get(ground.acorns.patches,k,nothing)
        stock=patch===nothing ? 0. : patch.remaining
        # Bare-hand pickup needs a visible surface. No digging action.
        # Deer retain their existing access, including under snow.
        covered=ecology.snow_cover(ground.vegetation.cells[k].snow)>=1
        requested=herd===nothing ? 0. :
            ecology.ground_demand(herd,forage,k)*ecology.acorn_fraction(herd.world.grass[k],stock)
        winners=island_pickup_winners(batch.tick,k,actors,covered ? 0. : stock,requested)
        if !isempty(winners)
            awards[k]=length(winners)*ISLAND_ACORN_PICKUP.portion
        end
        for actor in actors
            status=actor in winners ? "picked_up" : "not_found"
            push!(receipts,(;actor,cell=k,status,stock,covered,deer_request=requested))
        end
    end
    # Only the nut component is contested. The species' own allocator still
    # distributes grass, browse and the actual nut mass among the animals.
    herd===nothing || ecology.allocate_forage!(herd,forage,awards)
    for (k,quantity) in awards
        patch=ground.acorns.patches[k]
        @assert patch.remaining>=quantity
        patch.remaining-=quantity
    end
    nothing
end
