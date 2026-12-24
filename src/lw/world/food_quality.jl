# Sparse deviations from ordinary quality: no per-product IDs in warehouse stacks.
# Game abstraction: raw acorns are dried/stored before edible preparation; drying is implicit.
# Existing saved lot deadlines are preserved; new lots use this duration.
const FOOD_LIFETIME_DAYS=(5,2,360,10,1,0,1,1,1,1) # authored game durations, not food safety guidance
mutable struct FoodAgeState
    enabled::Bool
    inventory::Dict{String,Vector{Int}}
    stores::Dict{String,Dict{NTuple{3,Int},Int}}
    sites::Dict{Int,Int}
end
FoodAgeState()=FoodAgeState(false,Dict{String,Vector{Int}}(),Dict{String,Dict{NTuple{3,Int},Int}}(),Dict{Int,Int}())
food_deadline(r,k)=k==RDLBody.SPOILED_FOOD ? typemax(Int) : r.game.expiry_day+FOOD_LIFETIME_DAYS[k]
function food_acquisition_deadline(r,site,source=nothing)
    deadline=get(r.game.age.sites,site,typemax(Int))
    # Dropped items keep their original deadline. A crop can have a shorter
    # picked life than the food kind it shares with other crops (e.g. berries).
    deadline!=typemax(Int) && return deadline
    lifetime=source===nothing ? nothing : get(source,:harvested_lifetime_days,nothing)
    lifetime===nothing && return food_deadline(r,r.site_kinds[site])
    lifetime isa Integer && !(lifetime isa Bool) && lifetime>0 ||
        throw(ArgumentError("invalid harvested food lifetime"))
    Base.checked_add(r.game.expiry_day,Int(lifetime))
end
food_inventory_deadline(r,a,i)=r.game.age.enabled ? r.game.age.inventory[a][i] : food_deadline(r,r.inventory[a][i])
mutable struct FoodGameState
    enabled::Bool
    skills::Dict{String,Any}
    inventory::Dict{String,Dict{Int,Int}}
    stores::Dict{String,Dict{Tuple{Int,Int},Int}}
    sites::Dict{Int,Int}
    fishing::Dict{String,Any}
    expired_by_kind::Dict{Int,Int}
    salted_fish::Int
    expired_fish::Int
    expiry_day::Int
    age::FoodAgeState
    freshness::Dict{String,Any}
end
FoodGameState(enabled=false)=FoodGameState(enabled,Dict{String,Any}(),Dict{String,Dict{Int,Int}}(),Dict{String,Dict{Tuple{Int,Int},Int}}(),Dict{Int,Int}(),Dict{String,Any}(),Dict{Int,Int}(),0,0,0,FoodAgeState(),Dict{String,Any}())
food_fresh_inventory(r,a)=get!(() -> Dict{Int,Int}(),r.game.freshness,"inventory:$a")
food_prepared_us(r,a,i)=get(food_fresh_inventory(r,a),i,nothing)
food_fresh_store(r,owner)=get!(() -> Dict{NTuple{3,Int},Vector{Union{Nothing,Int}}}(),r.game.freshness,"store:$owner")
# A short-lived harvest can share kind, quality AND deadline with an older
# ordinary fruit. Keep its original lifespan alongside the existing freshness
# metadata. Old saves have no such entries and retain their kind's default.
food_lifetime_override(r,scope,i)=get(get(r.game.freshness,scope,()),i,nothing)
function food_lifetime_set!(r,scope,i,days)
    if days===nothing
        entries=get(r.game.freshness,scope,nothing)
        entries===nothing || delete!(entries,i)
    else
        get!(() -> Dict{Int,Int}(),r.game.freshness,scope)[i]=days
    end
end
function food_pickup!(r,a,site,source=nothing)
    deadline=food_acquisition_deadline(r,site,source)
    lifetime_days=get(r.game.age.sites,site,typemax(Int))!=typemax(Int) ?
        food_lifetime_override(r,"lifetime_sites",site) :
        source===nothing ? nothing : get(source,:harvested_lifetime_days,nothing)
    stamp=get(get(r.game.freshness,"sites",()),site,-1)
    food_push!(r,a,r.site_kinds[site],get(r.game.sites,site,2);deadline,lifetime_days,prepared_us=stamp<0 ? nothing : stamp)
end
function food_fresh_remove!(r,a,i)
    for scope in ("inventory:$a","lifetime_inventory:$a")
        entries=get(r.game.freshness,scope,nothing)
        entries===nothing && continue
        delete!(entries,i)
        for j in sort!([j for j in keys(entries) if j>i]);entries[j-1]=pop!(entries,j);end
    end
end
food_taste_key(kind,q=2)=q==2 ? RDLBody.FOOD_APPEARANCE[kind] : RDLBody.FOOD_APPEARANCE[kind]*":quality:$q"
function food_held_quality(r,a,kind,q)
    any(i->r.inventory[a][i]==kind && (hasproperty(r,:game) ? food_quality(r,a,i)==q : q==2),eachindex(r.inventory[a]))
end
function food_stored_quality_count(r,a,stores,kind,q)
    kind>length(stores) && return 0 # older stock observations
    !hasproperty(r,:game) && return q==2 ? stores[kind] : 0
    owner=stores===r.shared ? "shared" : a
    entries=get(r.game.stores,owner,Dict{Tuple{Int,Int},Int}())
    q==2 ? stores[kind]-sum(get(entries,(Int(kind),v),0) for v in (1,3,4)) : get(entries,(Int(kind),Int(q)),0)
end
food_quality(r,a,i)=get(get(r.game.inventory,a,Dict{Int,Int}()),i,2)
function food_quality_set!(r,a,i,q)
    1<=q<=4 || error("food quality")
    entries=get!(()->Dict{Int,Int}(),r.game.inventory,a)
    q==2 ? delete!(entries,i) : (entries[i]=q)
    q
end
function food_quality_remove!(r,a,i)
    entries=get(r.game.inventory,a,nothing);entries===nothing && return
    # Shift sparse positions in order so deleting one item cannot lose a neighbour.
    delete!(entries,i)
    for j in sort!([j for j in keys(entries) if j>i])
        entries[j-1]=pop!(entries,j)
    end
end
function food_push!(r,a,kind,q=2;deadline=food_deadline(r,kind),prepared_us=nothing,lifetime_days=nothing)
    push!(r.inventory[a],UInt8(kind));q!=2 && food_quality_set!(r,a,length(r.inventory[a]),q)
    r.game.age.enabled && push!(get!(()->Int[],r.game.age.inventory,a),deadline)
    r.game.age.enabled && lifetime_days!==nothing &&
        food_lifetime_set!(r,"lifetime_inventory:$a",length(r.inventory[a]),lifetime_days)
    prepared_us===nothing || (food_fresh_inventory(r,a)[length(r.inventory[a])]=prepared_us)
end
function food_give!(r,a,b,i=1)
    q=food_quality(r,a,i);deadline=food_inventory_deadline(r,a,i);prepared_us=food_prepared_us(r,a,i)
    lifetime_days=food_lifetime_override(r,"lifetime_inventory:$a",i)
    kind=food_remove!(r,a,i);food_push!(r,b,kind,q;deadline,prepared_us,lifetime_days)
end
function food_quality_store_add!(r,owner,kind,q,n=1;deadline=food_deadline(r,kind),prepared_us=nothing,lifetime_days=nothing)
    # FIFO within an existing expiry/quality lot; unknown batches remain unknown.
    fresh=food_fresh_store(r,owner);key=(Int(kind),Int(q),r.game.age.enabled ? deadline : 0)
    if prepared_us!==nothing || haskey(fresh,key)
        if !haskey(fresh,key)
            old=r.game.age.enabled ? get(get(r.game.age.stores,owner,Dict()),key,0) :
                (q==2 ? (owner=="shared" ? r.shared[kind] : r.personal[owner][kind])-sum(get(get(r.game.stores,owner,Dict()),(Int(kind),v),0) for v in (1,3,4)) : get(get(r.game.stores,owner,Dict()),(Int(kind),Int(q)),0))
            fresh[key]=Union{Nothing,Int}[nothing for _ in 1:old]
        end
        append!(fresh[key],fill(prepared_us,n))
    end
    if r.game.age.enabled && n>0
        lots=get!(()->Dict{NTuple{3,Int},Int}(),r.game.age.stores,owner)
        # FIFO only for lots containing a lifespan override. Untagged portions
        # already in the same lot keep the original kind's shelf life.
        scope="lifetime_store:$owner"
        spans=get(r.game.freshness,scope,nothing)
        if lifetime_days!==nothing || (spans!==nothing && haskey(spans,key))
            spans=get!(() -> Dict{NTuple{3,Int},Vector{Int}}(),r.game.freshness,scope)
            queue=get!(() -> fill(FOOD_LIFETIME_DAYS[kind],get(lots,key,0)),spans,key)
            append!(queue,fill(something(lifetime_days,FOOD_LIFETIME_DAYS[kind]),n))
        end
        lots[key]=get(lots,key,0)+n
    end
    q==2 && return
    entries=get!(()->Dict{Tuple{Int,Int},Int}(),r.game.stores,owner)
    key=(Int(kind),Int(q));entries[key]=get(entries,key,0)+n
end
function food_quality_store_take!(r,owner,kind,total;q=0,with_deadline=false,with_freshness=false,with_lifetime=false)
    total>0 || error("empty quality store")
    entries=get!(()->Dict{Tuple{Int,Int},Int}(),r.game.stores,owner)
    ordinary=total-sum(get(entries,(Int(kind),v),0) for v in (1,3,4))
    ordinary>=0 || error("quality stock mismatch")
    deadline=food_deadline(r,kind);lifetime_days=nothing
    if r.game.age.enabled
        lots=r.game.age.stores[owner]
        keys_available=filter(k->k[1]==kind && (q==0 || k[2]==q),collect(keys(lots)))
        isempty(keys_available) && error("food age lot unavailable")
        # Physical withdrawal order within the selected kind/quality.
        key=first(sort!(keys_available;by=k->(k[3],k[2])))
        q=key[2];deadline=key[3]
        spans=get(r.game.freshness,"lifetime_store:$owner",nothing)
        if spans!==nothing && haskey(spans,key)
            duration=popfirst!(spans[key])
            duration!=FOOD_LIFETIME_DAYS[kind] && (lifetime_days=duration)
            isempty(spans[key]) && delete!(spans,key)
        end
        lots[key]==1 ? delete!(lots,key) : (lots[key]-=1)
    end
    if q==0
        # Deterministic physical withdrawal, not a cognitive preference rule.
        q=ordinary>0 ? 2 : first(v for v in (1,3,4) if get(entries,(Int(kind),v),0)>0)
    end
    if q==2
        ordinary>0 || error("ordinary quality unavailable")
    else
        key=(Int(kind),Int(q));n=get(entries,key,0);n>0 || error("quality unavailable")
        n==1 ? delete!(entries,key) : (entries[key]=n-1)
    end
    fresh=food_fresh_store(r,owner);key=(Int(kind),Int(q),r.game.age.enabled ? deadline : 0)
    prepared_us=nothing
    if haskey(fresh,key)
        prepared_us=popfirst!(fresh[key]);r.game.age.enabled && isempty(fresh[key]) && delete!(fresh,key)
    end
    with_lifetime && return (q,deadline,prepared_us,lifetime_days)
    with_freshness ? (q,deadline,prepared_us) : with_deadline ? (q,deadline) : q
end
function food_quality_swap!(r,a,b,give,want)
    if !r.game.age.enabled
        for owner in (a,b),kind in eachindex(give),q in 1:4
            give[kind]+want[kind]>0 || continue
            fresh=food_fresh_store(r,owner);key=(kind,q,0)
            n=q==2 ? r.personal[owner][kind]-sum(get(get(r.game.stores,owner,Dict()),(kind,v),0) for v in (1,3,4)) : get(get(r.game.stores,owner,Dict()),(kind,q),0)
            haskey(fresh,key) || (fresh[key]=Union{Nothing,Int}[nothing for _ in 1:n])
        end
    end
    # Extract both directions before adding either, including same-kind trades.
    outgoing=Tuple{String,Int,Int,Int,Union{Nothing,Int},Union{Nothing,Int}}[]
    for (src,dst,counts) in ((a,b,give),(b,a,want)), k in eachindex(counts)
        for i in 1:counts[k]
            q,deadline,prepared_us,lifetime_days=food_quality_store_take!(r,src,k,r.personal[src][k]-i+1;with_lifetime=true)
            push!(outgoing,(dst,k,q,deadline,prepared_us,lifetime_days))
        end
    end
    for (dst,k,q,deadline,prepared_us,lifetime_days) in outgoing
        food_quality_store_add!(r,dst,k,q;deadline,prepared_us,lifetime_days)
    end
end
function food_skill_forecast(r,a,raw)
    skill=game_food_skill(raw)
    !r.game.enabled || skill===nothing ? nothing :
        game_skill_forecast(get(get(r.game.skills,a,D()),skill,game_skill_mb()),skill)
end
function food_quality_audit!(r)
    for (a,entries) in r.game.inventory, (i,q) in entries
        1<=i<=length(r.inventory[a]) && q in (1,3,4) || error("quality inventory mismatch")
    end
    for (owner,entries) in r.game.stores
        counts=owner=="shared" ? r.shared : r.personal[owner]
        all(k in RDLBody.FOOD_KIND_IDS && q in (1,3,4) && n>0 for ((k,q),n) in entries) || error("quality stack invalid")
        all(sum(get(entries,(k,q),0) for q in (1,3,4))<=counts[k] for k in eachindex(counts)) || error("quality stock mismatch")
    end
end
function food_game_snapshot(r)
    D("freshness"=>deepcopy(r.game.freshness),"fishing"=>fishing_snapshot(r),"enabled"=>r.game.enabled,"rule"=>"logarithmic-v1","quality_labels"=>collect(GAME_QUALITY_LABELS),
      "skills"=>deepcopy(r.game.skills),"inventory_quality"=>deepcopy(r.game.inventory),
      "store_quality"=>D(a=>[D("kind"=>k,"quality"=>q,"count"=>n) for ((k,q),n) in sort!(collect(v);by=first)] for (a,v) in r.game.stores),
      "site_quality"=>copy(r.game.sites))
end

