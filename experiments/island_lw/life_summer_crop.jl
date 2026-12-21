# Local diagnostic only. Never shrink a live cohort's map or rewrite its IDs.
# Share the phase timers in the disposable, four-person LW build.
include("life_perception_probe.jl")

function cropped_scene(input,side,content_side;stock_only=false,trim_far=false)
    scene=input.scene
    full=scene.landscape
    home_x,home_z=scene.home
    @assert 0<content_side<=side<=full.cell*full.n && iszero(side%(2full.cell))
    @assert all(o->o.food_index==0,scene.obstacles)
    n=side÷full.cell
    extent=(home_x-side/2,home_x+side/2,home_z-side/2,home_z+side/2)
    inside(o)= -content_side/2<=o.x-home_x<content_side/2 &&
               -content_side/2<=o.z-home_z<content_side/2
    span=(full.n-n)÷2 .+ (1:n)
    surface=vec(reshape(collect(full.surface),full.n,full.n)[span,span])
    obstacles=filter(inside,collect(scene.obstacles))
    if trim_far
        # Separate the cost of distant trunks from food, calendar and area.
        # This static cut is valid only for this prefix inside the clearing.
        linked=Set(c.tree for c in full.tree_crops)
        reach=LW.LANDMARK_SHAPE_RANGE+LW.ISLAND_DISTRICT.clearing
        filter!(o->o.kind!=LW.WorldFeatures.TREE || o.world_id in linked ||
            hypot(o.x-home_x,o.z-home_z)<=reach+o.radius,obstacles)
    end
    tree_ids=Set(o.world_id for o in obstacles)
    # Remove only empty *ground* sites in the sparse control. Keep the
    # original fruit site of every retained fruit tree, even when empty.
    keep=findall(f->inside(f) && (!stock_only || f.stock>0 ||
        f.food_kind==LW.RDLBody.FRUIT_FOOD),scene.food)
    site_index=Dict(k=>i for (i,k) in pairs(keep))
    production=full.production
    crops=[(tree=c.tree,fruit_site=c.fruit_site==0 ? 0 : site_index[c.fruit_site])
        for c in full.tree_crops if c.tree in tree_ids]
    land=merge(NamedTuple(full),(;n,extent,surface,tree_crops=crops,production=[production[i] for i in keep]))
    local_scene=merge(NamedTuple(scene),(;landscape=land,obstacles,food=[scene.food[i] for i in keep]))
    # Preserve the JSON array representation used by the ordinary runner.
    trial=JSON3.read(JSON3.write((;input.config,input.clock,scene=local_scene)))
    LW.validate_district(trial.scene,false,1,0)
    grid=trial.scene.landscape
    @assert all(eachindex(grid.surface)) do k
        p=LW.district_center(grid,k)
        LW.island_cell_from_district(grid,p)==LW.island_cell_from_district(full,p) &&
            LW.landscape_material(grid,p)==LW.landscape_material(full,p)
    end
    @assert all(grid.tree_crops) do c
        c.fruit_site==0 && return true
        f=trial.scene.food[c.fruit_site]
        LW.island_cell_from_district(grid,(f.x,f.z))==c.tree
    end
    trial
end

function measure_crop(saved,input,label,warm,measure)
    (;run,model)=saved
    herd=run.trial.island_run.herd
    ground=Deer.ground_forage(model.forage)
    land=input.scene.landscape
    food=input.scene.food
    cells=[LW.island_cell_from_district(land,(f.x,f.z)) for f in food]
    @assert allunique(cells)
    sites=LW.island_life_sites(ground,cells,food,Deer)
    @assert all(i->food[i].stock==(sites.exposed[i] ? LW.island_portions(sites.patches[i]) : 0),
        eachindex(sites.patches))
    # This comparison ends before any pickup. No island day is closed.
    started=Ref(UInt64(0))
    gc_open=Ref(Base.gc_num())
    gc_close=Ref(Base.gc_num())
    elapsed=Ref(0.)
    trace=Any[]
    bodies=LW.D()
    function record(stamp,w,previous,receipts,activity,cargo)
        phase_mark(0)
        @assert isempty(receipts)
        sec=stamp.local_us÷1_000_000+1
        push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if sec==warm
            fill!(durations,0)
            fill!(counts,0)
            GC.gc()
            gc_open[]=Base.gc_num()
            started[]=time_ns()
        elseif sec==warm+measure
            elapsed[]=(time_ns()-started[])/1e9
            gc_close[]=Base.gc_num()
            for a in LW.IDS
                bodies[a]=LW.bodydict(w.bodies[a])
            end
            throw(PerceptionEnd())
        end
    end
    life=(;run,ecology=Deer,settings=(metabolism=model,),deer_enabled=false,
        joined_us=run.elapsed*input.clock.day_us,cells,sites...,opening=sum(f->f.stock,food),
        fruit_picked=Ref(0),fruit_lost=0,progress=nothing,observe_tick=record,
        phase_boundaries=input.clock.phase_boundaries_us,picked=Ref(0),unavailable=Ref(0),
        pending=Dict{String,Int}(),receipts=NamedTuple[],previous=Dict{Int,NamedTuple}(),
        nearby=Ref(0),humans=Ref{Any}())
    start_tick=herd.tick
    try
        LW.run_integrated(input;island_life=life)
        error("missing measurement stop")
    catch err
        err isa PerceptionEnd || rethrow()
    finally
        herd.tick=start_tick
    end
    @assert length(trace)==warm+measure && life.picked[]==0
    gc=Base.GC_Diff(gc_close[],gc_open[])
    max_radius=maximum(hypot((p.-input.scene.home)...) for tick in trace for (p,_) in tick)
    @assert max_radius<=LW.ISLAND_DISTRICT.clearing
    report=(;label,side=land.n*land.cell,obstacles=length(input.scene.obstacles),sites=length(food),max_radius,
        stock=life.opening,elapsed_s=elapsed[],allocated=gc.allocd,gc_s=gc.total_time/1e9,
        views=counts[1],visible_food=counts[5],landmarks=counts[6],
        seconds=Dict(cuts[i].second=>durations[i]/1e9 for i in eachindex(cuts)))
    (;report,trace,bodies)
end

function summer_crop(source,dir,out;warm=180,measure=900)
    ispath(out) && error("choose a fresh result file")
    cache_grid[]=true
    header=JSON3.read(read(joinpath(dir,"started.json"),String))
    input_path=joinpath(dir,"input.json")
    input=JSON3.read(read(input_path,String))
    @assert !header.deer_enabled && header.source_sha==bytes2hex(open(sha256,source))
    saved=deserialize(source)
    @assert saved.version==VERSION && saved.run.elapsed+1==header.firstday==input.scene.landscape.first_day
    ground=Deer.ground_forage(saved.model.forage)
    Deer.prepare_forage_day!(ground,header.firstday;acorn_decay=saved.acorn_decay)
    full=input.scene.landscape.n*input.scene.landscape.cell
    half=full÷2
    variants=[("original",input),("live_sites",cropped_scene(input,full,full;stock_only=true)),
        ("far_trunks_removed",cropped_scene(input,full,full;trim_far=true)),
        ("inner",cropped_scene(input,full,half)),("crop",cropped_scene(input,half,half)),
        ("crop_live",cropped_scene(input,half,half;stock_only=true))]
    println("Day ",header.firstday," ",LW.IDS," seed ",input.config.seed,
        " no deer, same guided first-day course, no pickup. Warm ",warm," measure ",measure)
    flush(stdout)
    reference=measure_crop(saved,input,"warmup",warm,measure)
    actions=Dict{String,Int}()
    for tick in reference.trace[warm+1:end], (_,sig) in tick
        action=sig===nothing ? "none" : sig[3]
        actions[action]=get(actions,action,0)+1
    end
    rows=NamedTuple[]
    for (label,trial) in vcat(variants,reverse(variants))
        stats=measure_crop(saved,trial,label,warm,measure)
        different=findfirst(i->!isequal(stats.trace[i],reference.trace[i]),eachindex(reference.trace))
        row=(;stats.report...,first_difference=different,same_bodies=isequal(stats.bodies,reference.bodies))
        push!(rows,row)
        println(label," ",row.elapsed_s,"s sites ",row.sites," first divergence ",different)
        flush(stdout)
    end
    report=(;header.source_sha,input_sha=bytes2hex(open(sha256,input_path)),header.firstday,
        header.actors,input.config.seed,warm,measure,actions,rows)
    open(out,"w") do io
        JSON3.pretty(io,report)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_summer_crop.jl EVE_JLS NO_DEER_DIR NEW_RESULT_JSON")
    summer_crop(ARGS...)
end
