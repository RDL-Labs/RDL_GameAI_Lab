# First full human day. The heavy state and absolute cell keys stay outside
# actor memory. Shared nuts and berry patches debit the deer forage ledger.
include("../world/island_tree_crops.jl")
island_portions(patch)=floor(Int,patch.remaining/ISLAND_ACORN_PICKUP.portion)
island_acorns_picked(totals)=(totals.picked-get(totals,:fruit_picked,0)-
    get(totals,:shellfish_picked,0)-get(totals,:berry_picked,0))*ISLAND_ACORN_PICKUP.portion

function island_life_scene(window,ground,ecology,positions,lessons;berry_patches=nothing)
    land=window.landscape
    obstacles=district_obstacles(land,window;origin=(0.,0.))
    sites=NamedTuple[]
    cells=Int[]
    for i in eachindex(window.cells)
        k=window.cells[i].world_id
        patch=get(ground.acorns.patches,k,nothing)
        patch===nothing && continue
        # Include presently empty fall sites so a summer entry can see
        # the autumn crop without renumbering the human map.
        stock=ecology.snow_cover(ground.vegetation.cells[k].snow)<1 ? island_portions(patch) : 0
        stock>0 || patch.annual>0 || continue
        x,z=district_center(land,i)
        district_free(land,obstacles,sites,x,z,0.,ISLAND_DISTRICT.clearance) || continue
        push!(sites,(;x,z,stock,renewable=false,food_kind=RDLBody.RAW_ACORN,
            appearance="brown_capped_ovoid"))
        push!(cells,k)
    end
    production=fill(zeros(Int,ecology.ISLAND_YEAR.days),length(cells))
    tree_crops=island_tree_crops!(sites,cells,production,land,ground,obstacles)
    shellfish=district_shellfish!(sites,land,obstacles;cells,production)
    island_berry_sites!(sites,cells,production,window,obstacles,berry_patches)
    @assert allunique(cells)
    (;facilities,fire)=district_camp_features(;shellfish)
    length(positions)==length(IDS) || throw(ArgumentError("one position per person"))
    placed=NamedTuple[]
    for (x,z) in positions
        district_free(land,obstacles,placed,x,z,2HUMAN_COLLISION_RADIUS,HUMAN_COLLISION_RADIUS) &&
            all(d->hypot(d.x-x,d.z-z)>HUMAN_COLLISION_RADIUS+ecology.H.WILDLIFE_BOUNDARY.body_margin,window.deer) ||
            throw(ArgumentError("occupied island spawn"))
        push!(placed,(;x,z))
    end
    scene=(;lessons...,name="lw_seasonal_island_life",landscape=merge(land,(;production,tree_crops)),
        home=collect(ISLAND_DISTRICT.local_home),positions,hearing=true,personal_houses=true,
        visual_landmarks=[fire],obstacles,low_obstacles=NamedTuple[],ground_patches=NamedTuple[],
        hazards=NamedTuple[],tree_visual_seed=land.seed,food=sites,typed_food=true,
        food_processing=true,food_facilities=facilities,food_batch_expiry=true,
        initial_inventory=zeros(Int,length(IDS)),reserve=fill(ISLAND_DISTRICT.initial_energy,length(IDS)))
    (;scene=island_village(scene,get(lessons,:village_layout,"auto")),cells)
end

function island_life_motion!(samples,life,land,stamp)
    herd=life.run.trial.island_run.herd
    @assert stamp.world_us==herd.tick*1_000_000
    if life.progress!==nothing && (stamp.opens_day || stamp.local_us in life.phase_boundaries)
        life.progress(stamp.phase,stamp.world_us)
    end
    life.deer_enabled || return
    for d in district_deer(land,herd.animals,herd.alive)
        p=(d.x,d.z)
        prior=get(life.previous,d.id,nothing)
        vx,vz=prior!==nothing && prior.tick+1==herd.tick ? p.-prior.point : (0.,0.)
        life.previous[d.id]=(tick=herd.tick,point=p)
        push!(samples,(;actor="",d.x,d.z,vx,vz,visibility=1.,ISLAND_SILHOUETTES.deer...))
    end
    life.nearby[]+=length(samples)
end

# At ordinary LW reach a person can pick up from an adjacent cell. Resolve
# the selected site's world key, never the cell underneath the person.
function island_life_claims(life,w,food,plans)
    claims=nothing
    for a in IDS
        plan=get(plans,a,nothing)
        plan!==nothing && plan["action"]=="pickup" || continue
        j=plan["food_ref"]+1
        p=w.positions[a]
        site=food[j]
        q=(Float64(site.x),Float64(site.z))
        hypot((q.-p)...)<=1.25 && !any(o->segment_hit(p,q,o,0.),w.obstacles) || continue
        claims===nothing && (claims=Dict{Int,Vector{String}}())
        push!(get!(Vector{String},claims,life.cells[j]),a)
    end
    claims
end

function island_life_step!(life,stamp,w,food,stock,plans)
    (;ecology,run,settings,receipts)=life
    herd=run.trial.island_run.herd
    tick=herd.tick
    @assert stamp.world_us==tick*1_000_000
    claims=island_life_claims(life,w,food,plans)
    empty!(receipts)
    if claims!==nothing && !isempty(life.fruit_sites)
        island_pick_fruit!(life,claims,stock,tick)
    end
    if claims!==nothing && !isempty(claims) && !isempty(life.shellfish_sites)
        island_pick_local!(life,claims,stock,tick,life.shellfish_sites,RDLBody.RAW_SHELLFISH)
    end
    if !life.deer_enabled
        # The island clock lives on the herd even when no deer participate.
        if claims!==nothing && !isempty(claims)
            allocate_island_shared!(life,(;tick,claims),nothing,settings.metabolism.forage)
        end
        herd.tick+=1
    elseif claims===nothing || isempty(claims)
        ecology.breeding_second!(run;settings...,light=stamp.illumination)
    else
        batch=(;tick,claims)
        settle=(h,f)->allocate_island_shared!(life,batch,h,f)
        ecology.breeding_second!(run;settings...,light=stamp.illumination,allocate_meal! = settle)
    end
    @assert herd.tick==tick+1
    island_life_refresh!(life,stock)
end

function island_life_refresh!(life,stock)
    # A fractional deer bite can make a whole portion unavailable. This
    # integer is used only for the human ledger, never for deer consumption.
    removed=0
    for j in get(life,:active_acorns,eachindex(life.patches))
        current=haskey(life,:exposed) && !life.exposed[j] ? 0 : island_portions(life.patches[j])
        @assert 0<=current<=stock[j]
        removed+=stock[j]-current
        stock[j]=current
    end
    berry_removed=0
    for (j,patch) in get(life,:active_berries,())
        current=island_portions(patch)
        @assert 0<=current<=stock[j]
        berry_removed+=stock[j]-current
        stock[j]=current
    end
    for r in life.receipts
        r.status=="picked_up" || continue
        life.pending[r.actor]=r.cell
        if get(r,:berry,false)
            berry_removed-=1
        elseif get(r,:food_kind,RDLBody.RAW_ACORN)==RDLBody.RAW_ACORN
            removed-=1
        end
    end
    @assert removed>=0 && berry_removed>=0
    berry_removed>0 && (life.berry_lost[]+=berry_removed)
    life.unavailable[]+=removed+berry_removed
end

function island_life_receive!(life,actor,index)
    get(life.pending,actor,nothing)==life.cells[index] || return false
    delete!(life.pending,actor)
    life.picked[]+=1
    if index>length(life.patches)
        if hasproperty(life,:berry_sites) && haskey(life.berry_sites,life.cells[index])
            life.berry_picked[]+=1
        elseif haskey(life.fruit_sites,life.cells[index])
            life.fruit_picked[]+=1
        else
            life.shellfish_picked[]+=1
        end
    end
    true
end

function island_life_audit!(life,stock)
    @assert isempty(life.pending)
    @assert sum(stock)+life.unavailable[]+life.picked[]==life.opening
    life.unavailable[]
end

"""Join a fresh cohort for one native day, with training flags supplied by
the caller. The returned human state belongs with this advanced island."""
function island_life_day!(run,model;config,positions,lessons=(;),ecology=LWGrazing.DeerHerd,
        acorn_decay,whole_herd=false,place_checks=nothing,progress=nothing,observe_tick=nothing,
        deer_enabled::Bool=true,anchor=ISLAND_DISTRICT.anchor)
    config.days==1 && config.food=="finite" || throw(ArgumentError("one finite entry day"))
    day=run.elapsed+1
    ground=ecology.ground_forage(model.forage)
    # A new cohort begins with no past human debits. Reject a used island
    # before simulating a day and losing the previous cohort's pickup ledger.
    try
        ecology.acorn_balance(ground.acorns)
    catch err
        err isa AssertionError || rethrow()
        throw(ArgumentError("acorns unbalanced before entry; use island_life_continue! for a previously joined cohort"))
    end
    window=island_observation_window(run.trial.island_run,model.forage;anchor,deer_enabled)
    progress===nothing || progress("window",window.tick*1_000_000)
    result=Ref{Any}()
    function human_day(settings,clock,joined_us)
        berry_patches=model.forage isa ecology.BerryForage ? model.forage.patches : nothing
        (;scene,cells)=island_life_scene(window,ground,ecology,positions,lessons;berry_patches)
        sites=island_life_sites(ground,cells,scene.food,ecology;berry_patches)
        opening=sum(f->f.stock,scene.food;init=0)
        island_life=(;run,ecology,settings,deer_enabled,joined_us,cells,sites...,opening,progress,observe_tick,
            fruit_picked=Ref(0),fruit_lost=0,
            phase_boundaries=clock.phase_boundaries_us,
            picked=Ref(0),unavailable=Ref(0),pending=Dict{String,Int}(),receipts=NamedTuple[],
            previous=Dict{Int,NamedTuple}(),nearby=Ref(0),humans=Ref{Any}())
        input=JSON3.read(JSON3.write((;config,clock,scene)))
        progress===nothing || progress("before_lw",joined_us)
        simulation,summary=run_integrated(input;island_life)
        progress===nothing || progress("after_lw",run.trial.island_run.herd.tick*1_000_000)
        state=island_life.humans[]
        island_life_audit!(island_life,state[:stock])
        remaining=sum(state[:stock])
        local_food=(;sites=length(cells),opening,remaining,
            fruit_picked=island_life.fruit_picked[],fruit_lost=island_life.berry_lost[],
            berry_picked=island_life.berry_picked[],shellfish_picked=island_life.shellfish_picked[],
            picked=island_life.picked[],unavailable=island_life.unavailable[])
        result[]=(;input,simulation,summary,state,cells,local_food,deer_seconds=island_life.nearby[])
        island_acorns_picked(local_food)
    end
    island=island_day!(run,model;day,ecology,acorn_decay,whole_herd,place_checks,joined_day=day,human_day,deer_enabled)
    (;island,result[]...)
end

# Keep site indices stable for the human map. Dawn ageing, snow and later
# exposure change the count of accessible whole portions, never the physical
# stock. The island's fractional ledger is charged only for actual pickups.
function island_life_dawn!(state,prior,patches,exposed;land=nothing,day=nothing,berries=())
    stock=state[:stock]
    @assert length(stock)==prior.sites && length(patches)==length(exposed)<=length(stock)
    @assert sum(stock)==prior.remaining==prior.opening-prior.picked-prior.unavailable
    gained=lost=0
    for j in eachindex(patches)
        visible=exposed[j] ? island_portions(patches[j]) : 0
        gained+=max(0,visible-stock[j])
        lost+=max(0,stock[j]-visible)
        stock[j]=visible
    end
    state[:foods].added[RDLBody.RAW_ACORN]+=gained
    fruit_lost=get(prior,:fruit_lost,0)
    for (j,patch) in berries
        visible=island_portions(patch)
        added=max(0,visible-stock[j])
        removed=max(0,stock[j]-visible)
        gained+=added
        lost+=removed
        fruit_lost+=removed
        state[:foods].added[RDLBody.FRUIT_FOOD]+=added
        stock[j]=visible
    end
    for j in length(patches)+1:length(stock)
        !isempty(berries) && get(state[:food][j],:berry,false) && continue
        d=mod1(day,length(land.production[j]))
        kind=state[:foods].site_kinds[j]
        if kind==RDLBody.FRUIT_FOOD && d==TREE_CROP.fruit_end_day+1
            fruit_lost+=stock[j]
            lost+=stock[j]
            stock[j]=0
        else
            capacity=kind==RDLBody.RAW_SHELLFISH ? ISLAND_DISTRICT.shellfish_stock : ISLAND_DISTRICT.fruit_stock
            added=min(capacity-stock[j],land.production[j][d])
            stock[j]+=added
            gained+=added
            state[:foods].added[kind]+=added
        end
    end
    state[:replenished]+=gained
    (;opening=prior.opening+gained,unavailable=prior.unavailable+lost,gained,lost,fruit_lost)
end

function island_life_check_resume(joined,input,ecology)
    (;saved,state,cells,island,local_food)=joined
    elapsed=length(state[:daily])
    saved.version==VERSION && Set(keys(state))==Set(LW_CHECKPOINT_FIELDS) ||
        throw(ArgumentError("incompatible island cohort checkpoint"))
    input.config.food=="finite" && input.clock.day_us==ecology.ISLAND_YEAR.seconds*1_000_000 &&
        0<elapsed==length(state[:day_starts])<180 &&
        input.scene.landscape.first_day+elapsed-1==saved.run.elapsed==island.day &&
        island.tick==saved.run.trial.island_run.herd.tick==island.day*ecology.ISLAND_YEAR.seconds ||
        throw(ArgumentError("island, cohort and calendar disagree"))
    w=state[:w]
    issetequal(keys(w.positions),IDS) && all(a->sum(values(state[:counts][a]))==elapsed*ecology.ISLAND_YEAR.seconds,IDS) ||
        throw(ArgumentError("cohort roster or operation count mismatch"))
    n=length(cells)
    n==length(state[:food])==length(input.scene.food)==length(state[:stock]) && allunique(cells) &&
        all(eachindex(cells)) do j
            f=state[:food][j];p=(f.x,f.z)
            f.food_kind==input.scene.food[j].food_kind &&
                f.food_kind in (RDLBody.RAW_ACORN,RDLBody.FRUIT_FOOD,RDLBody.RAW_SHELLFISH) &&
                p==(input.scene.food[j].x,input.scene.food[j].z) &&
                island_cell_from_district(input.scene.landscape,p)==cells[j]
        end || throw(ArgumentError("island food sites changed"))
    sum(state[:stock])==local_food.remaining &&
        island_acorns_picked(local_food)==island.acorns.picked ||
        throw(ArgumentError("ground ledger mismatch"))
    unavailable_fruit=get(local_food,:fruit_lost,0)
    food_restore_kinds!(state[:foods])
    food_audit!(state[:foods],w,state[:stock],state[:shared],state[:stores];
        unavailable_acorns=local_food.unavailable-unavailable_fruit,unavailable_fruit)
    elapsed
end

"""Advance a trusted joint archive by one day in place. Keep the original
input and cell mapping alongside each successor. Pickup totals are cumulative."""
function island_life_continue!(joined,input;ecology=LWGrazing.DeerHerd,progress=nothing,observe_tick=nothing)
    elapsed=island_life_check_resume(joined,input,ecology)
    (;saved,cells,local_food)=joined
    (;run,model,acorn_decay,whole_herd,place_checks)=saved
    deer_enabled=get(joined.island,:deer_enabled,true)
    day=run.elapsed+1
    ground=ecology.ground_forage(model.forage)
    previous=get(joined,:previous,Dict{Int,NamedTuple}())
    updated=Ref{Any}()
    function human_day(settings,clock,joined_us)
        berry_patches=model.forage isa ecology.BerryForage ? model.forage.patches : nothing
        sites=island_life_sites(ground,cells,input.scene.food,ecology;berry_patches)
        dawn=island_life_dawn!(joined.state,local_food,sites.patches,sites.exposed;
            land=input.scene.landscape,day,berries=sites.berries)
        life=(;run,ecology,settings,deer_enabled,joined_us,cells,sites...,opening=dawn.opening,
            fruit_picked=Ref(get(local_food,:fruit_picked,0)),fruit_lost=dawn.fruit_lost,
            progress,observe_tick,phase_boundaries=clock.phase_boundaries_us,previous,
            picked=Ref(local_food.picked),unavailable=Ref(dawn.unavailable),
            pending=Dict{String,Int}(),receipts=NamedTuple[],nearby=Ref(0),
            prior=joined.state,humans=Ref{Any}())
        config=merge(NamedTuple(input.config),(days=elapsed+1,))
        state=run_integrated((;config,clock=input.clock,scene=input.scene);island_life=life)
        @assert length(state[:daily])==elapsed+1 && state[:w]===joined.state[:w]
        island_life_audit!(life,state[:stock])
        totals=(;sites=length(cells),opening=dawn.opening,remaining=sum(state[:stock]),
            fruit_picked=life.fruit_picked[],fruit_lost=life.fruit_lost+life.berry_lost[],
            berry_picked=get(local_food,:berry_picked,0)+life.berry_picked[],
            shellfish_picked=get(local_food,:shellfish_picked,0)+life.shellfish_picked[],
            picked=life.picked[],unavailable=life.unavailable[])
        updated[]=(;state,local_food=totals,deer_seconds=life.nearby[],dawn)
        island_acorns_picked(totals)
    end
    island=island_day!(run,model;day,ecology,acorn_decay,whole_herd,place_checks,
        joined_day=day-elapsed,human_day,deer_enabled)
    (;saved,cells,island,previous,input_sha=joined.input_sha,updated[]...)
end
