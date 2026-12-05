# Experiment-only, additive daily-checkpoint migration. Include in the same
# module as the frozen native entry. The runner verifies checkpoint provenance.
# No recursive merge: only the declared roster containers receive a new slot.
using Serialization, SHA, JSON3

const NEWCOMER_WORLD_FIELDS=(:inventory,:bodies,:inbox,:hearing,:positions)
const NEWCOMER_FOOD_FIELDS=(:inventory,:personal,:progress,:work_ticks,:pleasure)
const NEWCOMER_GAME_FIELDS=(:skills,:inventory,:stores,:fishing)
const NEWCOMER_OLD_ACTORS=("npc_a","npc_b","npc_c","npc_d")

function newcomer_digest(value)
    buffer=IOBuffer();serialize(buffer,value);bytes2hex(sha256(take!(buffer)))
end

function newcomer_slot!(target,fresh,actor,paths,path;required=true)
    haskey(target,actor) && error("newcomer slot already exists: $path/$actor")
    if !haskey(fresh,actor)
        required && error("fresh newcomer slot missing: $path/$actor")
        return
    end
    target[actor]=fresh[actor] # Preserve aliases within the single fresh graph.
    push!(paths,"$path/$actor")
end

function newcomer_world_slots!(target,fresh,actor,paths,path)
    for field in NEWCOMER_WORLD_FIELDS
        newcomer_slot!(getfield(target,field),getfield(fresh,field),actor,paths,"$path/$field")
    end
end

function newcomer_food_slots!(target,fresh,actor,paths,path;day_offset=0)
    for field in NEWCOMER_FOOD_FIELDS
        newcomer_slot!(getfield(target,field),getfield(fresh,field),actor,paths,"$path/$field")
    end
    for field in NEWCOMER_GAME_FIELDS
        newcomer_slot!(getfield(target.game,field),getfield(fresh.game,field),actor,paths,"$path/game/$field";required=false)
    end
    for field in (:inventory,:stores)
        newcomer_slot!(getfield(target.game.age,field),getfield(fresh.game.age,field),actor,paths,"$path/game/age/$field";
            required=field==:inventory && target.game.age.enabled)
    end
    for prefix in ("inventory:","store:")
        key=prefix*actor
        newcomer_slot!(target.game.freshness,fresh.game.freshness,key,paths,"$path/game/freshness";required=false)
    end
    # Initial fresh lots were authored at day zero. Move only the newcomer lots;
    # global expiry clocks and every existing owner's deadline stay unchanged.
    deadline_shift(deadline)=deadline==typemax(Int) ? deadline : Base.checked_add(deadline,day_offset)
    if target.game.age.enabled
        deadlines=get(target.game.age.inventory,actor,nothing)
        deadlines===nothing || map!(deadline_shift,deadlines,deadlines)
        lots=get(target.game.age.stores,actor,nothing)
        if lots!==nothing && day_offset!=0
            shifted=Dict((kind,quality,deadline_shift(deadline))=>amount for ((kind,quality,deadline),amount) in lots)
            empty!(lots);merge!(lots,shifted)
        end
        freshness=get(target.game.freshness,"store:"*actor,nothing)
        if freshness!==nothing && day_offset!=0
            shifted=Dict((kind,quality,deadline_shift(deadline))=>entries for ((kind,quality,deadline),entries) in freshness)
            empty!(freshness);merge!(freshness,shifted)
        end
    end
end

function newcomer_food_owned(food,actor)
    food===nothing && return nothing
    projection=Dict{String,Any}(string(field)=>get(getfield(food,field),actor,nothing) for field in NEWCOMER_FOOD_FIELDS)
    for field in NEWCOMER_GAME_FIELDS
        projection["game/$field"]=get(getfield(food.game,field),actor,nothing)
    end
    for field in (:inventory,:stores)
        projection["age/$field"]=get(getfield(food.game.age,field),actor,nothing)
    end
    for prefix in ("inventory:","store:")
        projection["freshness/"*prefix]=get(food.game.freshness,prefix*actor,nothing)
    end
    projection
end

function newcomer_owned_projection(state,actor)
    projection=Dict{String,Any}(string(key)=>value[actor] for (key,value) in state if value isa AbstractDict && haskey(value,actor))
    projection["world"]=Dict(string(field)=>getfield(state[:w],field)[actor] for field in NEWCOMER_WORLD_FIELDS)
    projection["foods"]=newcomer_food_owned(state[:foods],actor)
    projection["item_notices"]=state[:items]===nothing ? nothing : get(state[:items]["notices"],actor,nothing)
    for name in ("home_activity","predictability_activity")
        observer=get(state[:storage_stats],name,nothing)
        observer===nothing && continue
        projection[name]=Dict(key=>value[actor] for (key,value) in observer if value isa AbstractDict && haskey(value,actor))
    end
    teacher=state[:processing_teacher]
    if teacher!==nothing
        projection["teacher_world"]=Dict(string(field)=>getfield(teacher["world"],field)[actor] for field in NEWCOMER_WORLD_FIELDS)
        projection["teacher_foods"]=newcomer_food_owned(teacher["foods"],actor)
        for name in ("stores","cargo","aroma_states")
            projection["teacher/"*name]=teacher[name][actor]
        end
    end
    projection
end

newcomer_world_globals(world)=Dict(string(field)=>getfield(world,field) for field in fieldnames(typeof(world)) if !(field in NEWCOMER_WORLD_FIELDS))
function newcomer_food_globals(food;arrival=false)
    food===nothing && return nothing
    excluded=(NEWCOMER_FOOD_FIELDS...,:game,:scratch,arrival ? :added : :scratch)
    projection=Dict{String,Any}(string(field)=>getfield(food,field) for field in fieldnames(typeof(food)) if !(field in excluded))
    game=food.game
    projection["game"]=Dict(string(field)=>getfield(game,field) for field in fieldnames(typeof(game))
        if !(field in (NEWCOMER_GAME_FIELDS...,:age,:freshness)))
    projection["fishing_settings"]=Dict(key=>value for (key,value) in game.fishing if !(key in IDS))
    projection["age"]=Dict("enabled"=>game.age.enabled,"sites"=>game.age.sites,
        "other_stores"=>Dict(key=>value for (key,value) in game.age.stores if !(key in IDS)))
    projection["other_freshness"]=Dict(key=>value for (key,value) in game.freshness
        if !any(actor->key in ("inventory:"*actor,"store:"*actor),IDS))
    projection
end

function newcomer_global_projection(state,actor_fields)
    excluded=(:w,:foods,:items,:processing_teacher,:storage_stats,:replenished,:replenishments)
    projection=Dict{String,Any}(string(key)=>value for (key,value) in state if !(key in excluded) && !(key in actor_fields))
    projection["world"]=newcomer_world_globals(state[:w])
    projection["foods"]=newcomer_food_globals(state[:foods];arrival=true)
    projection["items"]=state[:items]===nothing ? nothing : Dict(key=>value for (key,value) in state[:items] if key!="notices")
    storage=state[:storage_stats]
    projection["storage"]=Dict{String,Any}(key=>value for (key,value) in storage if !(key in ("home_activity","predictability_activity")))
    for name in ("home_activity","predictability_activity")
        observer=get(storage,name,nothing)
        observer===nothing && continue
        projection["storage"][name]=Dict(key=>value for (key,value) in observer
            if !(key in ("totals","actors","previous","inside","night")))
    end
    teacher=state[:processing_teacher]
    if teacher!==nothing
        projection["teacher"]=Dict{String,Any}(key=>value for (key,value) in teacher
            if !(key in ("world","foods","stores","cargo","aroma_states")))
        projection["teacher"]["world"]=newcomer_world_globals(teacher["world"])
        projection["teacher"]["foods"]=newcomer_food_globals(teacher["foods"])
    end
    projection
end

function newcomer_aliases(state,actors)
    aliases=Dict{String,Any}()
    for actor in actors
        body=state[:w].bodies[actor];gut=state[:guts]===nothing ? nothing : state[:guts][actor]
        body_alias=gut===nothing || gut.macro_body===nothing || body.nutrients===gut.macro_body.body
        body_alias || error("newcomer migration broke body alias: $actor")
        target_aliases=Dict{String,Bool}()
        channel=get(state[:incidental_items][actor],"symbol_mb_language",nothing)
        if channel!==nothing
            for (ref,payload) in channel["memory"]["targets"]
                payload isa AbstractDict && haskey(payload,"place_mb") || continue
                target_aliases[ref]=payload["place_mb"]===state[:mb_maps][actor]["place_mb"]
                target_aliases[ref] || error("newcomer migration broke place target alias: $actor/$ref")
            end
        end
        aliases[actor]=Dict("body_nutrients"=>body_alias,"place_targets"=>target_aliases)
    end
    aliases
end

function newcomer_language_empty(state)
    channel=get(state,"symbol_mb_language",nothing)
    if channel!==nothing
        for key in ("words","targets","compositions","phrase_nodes","observations","pending","completed","records")
            entry=get(channel["memory"],key,nothing)
            entry===nothing || isempty(entry) || return false
        end
    end
    alphabet=get(state,"alphabet_language",nothing)
    alphabet===nothing || all(isempty(get(alphabet,key,Dict())) for key in ("evidence","seen","teacher_samples","counters","records")) || return false
    training=get(state,"social_vocabulary_training",nothing)
    training===nothing || all(isempty(get(training,key,Dict())) for key in ("refs","seen","records")) || return false
    true
end

"""Add an untrained E to a trusted day-boundary state, preserving the old graph.

The frozen runner must keep E's starter/diary component seeding disabled on every
resume. `home` and `camp_radius` are world geometry, used only by observer metrics.
Returns the same `oldstate`; a second invocation is rejected before mutation.
"""
function newcomer_join_state(oldstate::AbstractDict,freshstate::AbstractDict;
        join_day=30,day_us,home,camp_radius,audit_path=nothing,actor="npc_e")
    actor=="npc_e" || error("this experiment adds npc_e only")
    collect(IDS)==[NEWCOMER_OLD_ACTORS...,actor] || error("five-actor frozen roster required")
    join_day isa Integer && join_day>0 && day_us isa Integer && day_us>0 || error("invalid newcomer join time")
    join_us=Base.checked_mul(join_day,day_us)
    Set(keys(oldstate))==Set(keys(freshstate))==Set(LW_CHECKPOINT_FIELDS) || error("newcomer checkpoint fields mismatch")
    Set(keys(oldstate[:w].positions))==Set(NEWCOMER_OLD_ACTORS) || error("source roster must contain only A-D")
    length(oldstate[:daily])==length(oldstate[:day_starts])==join_day || error("source day history mismatch")
    oldstate[:w].seconds==join_us/1_000_000 || error("source world clock mismatch")
    newcomer_language_empty(freshstate[:incidental_items][actor]) || error("newcomer language must start empty")
    isempty(freshstate[:relations][actor]["peers"]) || error("newcomer social history must start empty")
    isempty(get(freshstate[:mb_maps][actor],"food_taste_experiences",Dict())) || error("newcomer must not import taste experience")
    actor_fields=Symbol[key for (key,value) in freshstate if value isa AbstractDict && haskey(value,actor)]
    for key in actor_fields
        all(haskey(oldstate[key],oldactor) for oldactor in NEWCOMER_OLD_ACTORS) || error("unexpected actor container: $key")
    end
    original_owned=Dict(oldactor=>newcomer_digest(newcomer_owned_projection(oldstate,oldactor)) for oldactor in NEWCOMER_OLD_ACTORS)
    original_globals=newcomer_digest(newcomer_global_projection(oldstate,actor_fields))
    original_aliases=newcomer_aliases(oldstate,NEWCOMER_OLD_ACTORS)
    original_teacher=newcomer_digest(oldstate[:processing_teacher])
    original_added=copy(oldstate[:foods].added);original_replenished=oldstate[:replenished]
    original_ledger_length=length(oldstate[:replenishments]);original_ledger=newcomer_digest(oldstate[:replenishments])
    arrival_counts=copy(freshstate[:foods].personal[actor])
    for kind in freshstate[:foods].inventory[actor];arrival_counts[kind]+=1;end
    expected_counts=zeros(Int,length(arrival_counts));expected_counts[RDLBody.FRUIT_FOOD]=2;expected_counts[RDLBody.SALTED_FISH]=1
    arrival_counts==expected_counts || error("newcomer requires exactly two fruit and one salted fish")
    freshstate[:w].inventory[actor]==0 && freshstate[:stores][actor]==3 || error("newcomer provisions must be in personal storage")
    paths=String[]
    for key in actor_fields;newcomer_slot!(oldstate[key],freshstate[key],actor,paths,"state/$key");end
    newcomer_world_slots!(oldstate[:w],freshstate[:w],actor,paths,"state/w")
    newcomer_food_slots!(oldstate[:foods],freshstate[:foods],actor,paths,"state/foods";
        day_offset=join_day-freshstate[:foods].game.expiry_day)
    oldstate[:items]===nothing || newcomer_slot!(oldstate[:items]["notices"],freshstate[:items]["notices"],actor,paths,"state/items/notices")
    teacher=oldstate[:processing_teacher];fresh_teacher=freshstate[:processing_teacher]
    if teacher!==nothing
        newcomer_world_slots!(teacher["world"],fresh_teacher["world"],actor,paths,"state/processing_teacher/world")
        newcomer_food_slots!(teacher["foods"],fresh_teacher["foods"],actor,paths,"state/processing_teacher/foods")
        for name in ("stores","cargo","aroma_states")
            newcomer_slot!(teacher[name],fresh_teacher[name],actor,paths,"state/processing_teacher/$name")
        end
    end
    # These day-zero scaffolds were never experienced by the late arrival. Their
    # day-one expiry will not execute again; omit them without claiming success.
    omitted_courses=String[]
    for key in ("one_day_tasting","processing_teaching","processing_learning_goal")
        if haskey(oldstate[:mb_maps][actor],key)
            pop!(oldstate[:mb_maps][actor],key);push!(omitted_courses,key)
        end
    end
    oldstate[:relations][actor]["identity_observation"]=Dict{String,Any}(
        "names"=>Dict{String,Any}(),"features"=>Dict{String,Any}(),"counts"=>Dict{String,Any}(),
        "records"=>Any[],"current"=>Any[],"observations"=>0)
    observer=get(oldstate[:storage_stats],"home_activity",nothing)
    if observer!==nothing
        observer["totals"][actor]=merge(home_activity_counts(),D("inside"=>home_activity_inside(oldstate[:w].positions[actor],home)))
        push!(paths,"state/storage_stats/home_activity/totals/$actor")
    end
    observer=get(oldstate[:storage_stats],"predictability_activity",nothing)
    if observer!==nothing
        position=oldstate[:w].positions[actor]
        observer["previous"][actor]=position
        observer["inside"][actor]=hypot(position[1]-home[1],position[2]-home[2])<=camp_radius
        append!(paths,["state/storage_stats/predictability_activity/$key/$actor" for key in ("previous","inside")])
    end
    oldstate[:foods].added .+= arrival_counts
    oldstate[:replenished]+=sum(arrival_counts)
    push!(oldstate[:replenishments],D("source"=>"newcomer_arrival","actor"=>actor,"day"=>join_day,
        "us"=>join_us,"added"=>sum(arrival_counts),"food_counts"=>copy(arrival_counts)))
    food_audit!(oldstate[:foods],oldstate[:w],oldstate[:stock],oldstate[:shared],oldstate[:stores])
    food_age_audit!(oldstate[:foods])
    oldstate[:items]===nothing || item_audit!(oldstate[:items],oldstate[:w])
    teacher===nothing || configured_processing_teacher_audit!(teacher)
    oldstate[:shared]+sum(oldstate[:stock])+sum(values(oldstate[:w].inventory))+sum(values(oldstate[:stores]))+
        oldstate[:w].consumed+food_waste_total(oldstate[:foods])==oldstate[:initial]+oldstate[:replenished] || error("arrival resource conservation")
    final_owned=Dict(oldactor=>newcomer_digest(newcomer_owned_projection(oldstate,oldactor)) for oldactor in NEWCOMER_OLD_ACTORS)
    final_owned==original_owned || error("newcomer migration changed an existing actor")
    newcomer_digest(newcomer_global_projection(oldstate,actor_fields))==original_globals || error("newcomer migration changed existing global state")
    newcomer_digest(oldstate[:replenishments][1:original_ledger_length])==original_ledger || error("newcomer migration changed old supply ledger")
    oldstate[:foods].added==original_added+arrival_counts && oldstate[:replenished]==original_replenished+sum(arrival_counts) || error("arrival ledger delta mismatch")
    final_aliases=newcomer_aliases(oldstate,IDS)
    newcomer_language_empty(oldstate[:incidental_items][actor]) || error("newcomer language changed during joining")
    audit=Dict("schema"=>"newcomer-checkpoint-join-v1","join_day"=>join_day,"join_us"=>join_us,
        "added_actor"=>actor,"added_slots"=>paths,"original_owned_digest"=>original_owned,"joined_owned_digest"=>final_owned,
        "existing_owned_states_preserved"=>true,"existing_global_state_preserved"=>true,
        "historical_daily_roster_preserved"=>true,"existing_supply_ledger_preserved"=>true,
        "original_aliases"=>original_aliases,"joined_aliases"=>final_aliases,
        "teacher_structure_changed"=>newcomer_digest(teacher)!=original_teacher,
        "teacher_learning_preserved"=>true,"new_language_empty"=>true,"new_social_empty"=>true,
        "new_taste_experience_empty"=>true,"omitted_unexperienced_courses"=>omitted_courses,
        "arrival_food_counts"=>arrival_counts,"arrival_food_units"=>sum(arrival_counts),
        "food_expiry_day"=>oldstate[:foods].game.expiry_day,
        "arrival_lots"=>[Dict("kind"=>kind,"quality"=>quality,"deadline"=>deadline,"count"=>amount)
            for ((kind,quality,deadline),amount) in get(oldstate[:foods].game.age.stores,actor,Dict())])
    audit_path===nothing || write(audit_path,JSON3.write(audit))
    oldstate
end
