# Replay the night captured by life_lighting_496.jl without changing the clock.
include("life_lighting_496.jl")
const full_scan=Ref(false)
const night_resume=Ref{Any}()
const light_field=Ref{Any}()

function install_light_replay(root,old)
    file=joinpath(root,"src/lw/perception/local_lighting.jl")
    original=read(old,String)
    # Dispatch on the field type once at the call site. No counter or
    # comparison branch is installed in either timed illumination routine.
    first_line=first(only(findall("function local_illumination(field::",original)))
    stop=first(only(findall("@inline local_visual_range",original)))
    previous=replace(original[first_line:stop-1],"::LocalLightingField"=>"::FullLighting")
    now=read(file,String)
    a=first(only(findall("function local_illumination(field::",now)))
    b=first(only(findall("@inline local_visual_range",now)))
    counted=replace(now[a:b-1],"function local_illumination("=>"function count_light_checks(",
        "brightest=Float64(ambient)"=>"rays=visits=0; brightest=Float64(ambient)",
        "for occluder in field.by_light[i]"=>"rays+=1; for occluder in field.by_light[i]",
        "hit=RDLMigrationProbe.ray_hit"=>"visits+=1; hit=RDLMigrationProbe.ray_hit",
        r"(?m)^    brightest\r?$"=>"    (brightest,rays,visits)")
    open(file,"a") do io
        println(io,"\nstruct FullLighting{C}\n    emitters::Vector{LocalLightEmitter}\n    occluders::Vector{LocalLightOccluder{C}}\nend")
        println(io,previous)
        println(io,counted)
    end
    instrument_life_copy(root,"for sec in start_sec:days*", """
        night=Main.night_resume[]
        @lw_restore night.state
        start_sec=night.sec
        focus_positions=night.focus_positions
        Main.light_field[]=local_lighting
        if Main.full_scan[]
            local_lighting=FullLighting(local_lighting.emitters,local_lighting.occluders)
        end
        """)
end

function replay_light!(saved,input,night,reference,baseline)
    full_scan[]=baseline
    night_resume[]=deserialize(night)
    (;state,sec)=night_resume[]
    (;run,model)=saved
    herd=run.trial.island_run.herd
    ground=Deer.ground_forage(model.forage)
    land=input.scene.landscape
    cells=[LW.island_cell_from_district(land,(f.x,f.z)) for f in input.scene.food]
    sites=LW.island_life_sites(ground,cells,input.scene.food,Deer)
    trace=Any[]
    opened=Ref(Base.gc_num())
    closed=Ref(Base.gc_num())
    started=Ref(UInt64(0))
    elapsed=Ref(0.)
    function record(stamp,w,previous,receipts,activity,cargo)
        @assert stamp.illumination==0. && isempty(receipts)
        push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if length(trace)==night_warm
            GC.gc()
            opened[]=Base.gc_num()
            started[]=time_ns()
        elseif length(trace)==night_warm+night_measure
            elapsed[]=(time_ns()-started[])/1e9
            closed[]=Base.gc_num()
            @test isequal(trace,reference.trace)
            @test isequal(map(a->LW.bodydict(w.bodies[a]),LW.IDS),reference.bodies)
            @test activity==reference.activity && cargo==reference.cargo && w.inventory==reference.inventory
            throw(NightEnd())
        end
    end
    joined_us=run.elapsed*input.clock.day_us
    life=(;run,ecology=Deer,settings=(metabolism=model,),deer_enabled=false,joined_us,cells,sites...,
        opening=sum(f->f.stock,input.scene.food),fruit_picked=Ref(0),fruit_lost=0,progress=nothing,
        observe_tick=record,phase_boundaries=input.clock.phase_boundaries_us,picked=Ref(0),
        unavailable=Ref(0),pending=Dict{String,Int}(),receipts=NamedTuple[],previous=Dict{Int,NamedTuple}(),
        nearby=Ref(0),humans=Ref{Any}())
    tick=herd.tick
    try
        herd.tick=joined_us÷1_000_000+sec
        @test_throws NightEnd LW.run_integrated(input;island_life=life)
    finally
        herd.tick=tick
    end
    @test elapsed[]>0 && length(trace)==length(reference.trace)
    gc=Base.GC_Diff(closed[],opened[])
    row=(;method=baseline ? "full" : "per_light",elapsed_s=elapsed[],gc_s=gc.total_time/1e9,allocated=gc.allocd)
    rng=Dict((a,k)=>v.rng for a in LW.IDS for (k,v) in state[:loops][a])
    (;row,rng,counts=state[:counts],events=state[:events],stock=state[:stock],stores=state[:stores])
end

function light_batch(field,samples)
    total=0.
    for (x,z,ambient,expected,_,_) in samples
        observed=LW.local_illumination(field,(x,z),ambient)
        observed===expected || error("illumination changed at $x, $z")
        total+=observed
    end
    total
end

function check_lights(field,samples)
    full=LW.FullLighting(field.emitters,field.occluders)
    old_visits=new_visits=rays=0
    for (x,z,ambient,expected,n,visits) in samples
        actual,count,checked=LW.count_light_checks(field,(x,z),ambient)
        @assert actual===expected && count==n
        old_visits+=visits
        new_visits+=checked
        rays+=n
    end
    @test 0<new_visits<old_visits
    @test light_batch(full,samples)===light_batch(field,samples)
    rows=NamedTuple[]
    for baseline in (true,false,false,true)
        f=baseline ? full : field
        elapsed_s=@elapsed light_batch(f,samples)
        push!(rows,(;method=baseline ? "full" : "per_light",elapsed_s))
    end
    (;queries=length(samples),rays,old_visits,new_visits,occluders=length(field.occluders),
        per_light=length.(field.by_light),rows)
end

function compare_lights(source,dir,capture,old,out)
    ispath(out) && error("use a new report")
    input_path=joinpath(dir,"input.json")
    night=joinpath(capture,"night.jls")
    reference=deserialize(joinpath(capture,"reference.jls"))
    @assert bytes2hex(open(sha256,source))==reference.source_sha
    @assert bytes2hex(open(sha256,old))==reference.old_sha
    @assert bytes2hex(open(sha256,input_path))==reference.input_sha
    input=JSON3.read(read(input_path,String))
    saved=deserialize(source)
    @assert saved.run.elapsed==495
    Deer.prepare_forage_day!(Deer.ground_forage(saved.model.forage),496;acorn_decay=saved.acorn_decay)
    rows=NamedTuple[]
    initial=nothing
    for baseline in (true,false,true,false,false,true)
        trial=replay_light!(saved,input,night,reference,baseline)
        if initial===nothing
            initial=trial
        else
            for key in (:rng,:counts,:events,:stock,:stores)
                @test isequal(trial[key],initial[key])
            end
            push!(rows,trial.row)
        end
        println(trial.row);flush(stdout)
    end
    popfirst!(rows) # Both field types have now been warmed and checked.
    lighting=check_lights(light_field[],reference.samples)
    report=(;reference.source_sha,reference.input_sha,reference.old_sha,day=496,seed=input.config.seed,
        night_start=night_resume[].sec,night_warm,night_measure,actors=LW.IDS,rows,lighting)
    life_write(out,report)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==5 || error("life_lighting_compare.jl EVE_JLS NO_DEER_DIR CAPTURE BEFORE_LIGHTING_JL REPORT")
    load_life_probe(Pair{String,String}[];before_load="install_light_replay(trial_root,ARGS[4])\n")
    include("life_summer.jl")
    @testset "Light blockers, day 496" compare_lights(ARGS...)
end
