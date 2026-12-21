# Matched, full-size scenes. Reuse the crop probe's timers and early stop.
include("life_summer_crop.jl")

function compare_windows(source,dir,out;warm=180,measure=900)
    ispath(out) && error("choose a fresh report")
    cache_grid[]=true
    header=JSON3.read(read(joinpath(dir,"started.json"),String))
    path=joinpath(dir,"input.json")
    input=JSON3.read(read(path,String))
    @assert !header.deer_enabled && header.source_sha==bytes2hex(open(sha256,source))
    @assert !haskey(input.scene,:district_windows)
    saved=deserialize(source)
    @assert saved.version==VERSION && saved.run.elapsed+1==header.firstday==input.scene.landscape.first_day
    ground=Deer.ground_forage(saved.model.forage)
    Deer.prepare_forage_day!(ground,header.firstday;acorn_decay=saved.acorn_decay)
    # Do not renumber sites or obstacles, even empty sites outside the view.
    scene=merge(NamedTuple(input.scene),(district_windows=false,))
    off=JSON3.read(JSON3.write((;input.config,input.clock,scene)))
    @test merge(NamedTuple(input.scene),(district_windows=false,))==NamedTuple(off.scene)
    println("Full district day ",header.firstday," seed ",input.config.seed," ",LW.IDS,
        ". Same first-day course, no deer. Warm ",warm," measure ",measure)
    flush(stdout)
    reference=measure_crop(saved,off,"warmup",warm,measure)
    actions=Dict{String,Int}()
    for tick in reference.trace[warm+1:end], (_,sig) in tick
        action=sig===nothing ? "none" : sig[3]
        actions[action]=get(actions,action,0)+1
    end
    rows=NamedTuple[]
    for label in ("warmup","off","on","on","off")
        trial=measure_crop(saved,label=="off" ? off : input,label,warm,measure)
        @test isequal(trial.trace,reference.trace)
        @test isequal(trial.bodies,reference.bodies)
        for k in (:views,:landmarks,:visible_food,:sites,:stock,:obstacles)
            @test trial.report[k]==reference.report[k]
        end
        label=="warmup" && continue
        push!(rows,trial.report)
        println(label," ",trial.report.elapsed_s,"s ",trial.report.allocated," bytes")
        flush(stdout)
    end
    report=(;header.source_sha,input_sha=bytes2hex(open(sha256,path)),header.firstday,
        header.actors,input.config.seed,warm,measure,actions,rows)
    open(out,"w") do io
        JSON3.pretty(io,report)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_window_compare.jl EVE_JLS NO_DEER_DIR NEW_RESULT_JSON")
    @testset "Full district with and without nearby windows" compare_windows(ARGS...)
end
