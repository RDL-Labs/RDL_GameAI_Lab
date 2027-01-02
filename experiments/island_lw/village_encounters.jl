# Compare active lines of sight in the normal LW loop. Observe a prefix of
# the original clock, without changing the day length or drawing extra choices.
using JSON3
include("life_probe_copy.jl")
function load_village_probe(hooks=();before_load="")
    load_life_probe((
    "tick_time=lw_tick_time(clock,world_offset+sec*1_000_000,world_offset)" =>
        "sec==Main.trial_seconds[] && throw(Main.EndOfSample())\n        ",
    "w.seconds=sec+1" =>
        "Main.village_frame!(sec,w,plans,social_views)\n        ",hooks...);before_load)
end

struct EndOfSample <: Exception end
const trial_seconds=Ref(0)
# Receipts and sight use the LW participant clock, while frames and
# steering use elapsed trial seconds. Most samples still start at dawn.
const village_window_us=Ref(0)
village_sample_us(sec)=village_window_us[]+sec*1_000_000
const frames=NamedTuple[]
const pairs4=[(i,j) for i in 1:4 for j in i+1:4]

function village_frame!(sec,w,plans,views)
    @assert sec==length(frames) && views!==nothing
    seen(a,b)=haskey(views,a) && any(p->p["ref"]==b,views[a]["peers"])
    action(a)=haskey(plans,a) ? get(plans[a],"action","other") : "inactive"
    push!(frames,(;sec,positions=[w.positions[a] for a in LW.IDS],
        active=[haskey(views,a) for a in LW.IDS],actions=action.(LW.IDS),
        sight=[Int(seen(LW.IDS[i],LW.IDS[j]))+2Int(seen(LW.IDS[j],LW.IDS[i])) for (i,j) in pairs4]))
end

function village_trial(base,layout,start,seed,seconds)
    scene=merge(NamedTuple(base.scene),(social_relationships=true,
        configured_tasting_one_day=false,configured_processing_teaching=false))
    if layout=="plots_only"
        scene=merge(scene,(personal_house_settings=(offsets=LW.ISLAND_VILLAGE.plots,),))
    else
        scene=LW.island_village(scene,layout)
    end
    houses=LW.personal_houses(scene,LW.IDS)
    if start=="doors"
        scene=merge(scene,(positions=[h.entrance for h in houses],))
    elseif start in ("return","loaded")
        # Same four starting points in every layout. D is at the north
        # entrance. Food in hand, no assigned route, gaze or social target.
        positions=[Tuple(scene.home).+p for p in ((-4.8,1.),(-2.,-4.5),(4.8,1.),(0.,4.2))]
        # The house-store control includes a meal and cargo left to carry.
        initial_fruit=start=="loaded" ? 3 : 1
        scene=merge(scene,(;positions,initial_inventory=fill(initial_fruit,length(houses))))
    elseif start!="input"
        throw(ArgumentError("unknown village start"))
    end
    # Keep the same world, residents and RNG across LW day boundaries.
    days=max(1,cld(seconds*1_000_000,base.clock.day_us))
    input=JSON3.read(JSON3.write((;scene,base.clock,config=merge(NamedTuple(base.config),(;seed,days)))))
    @assert LW.personal_houses(input.scene,LW.IDS)==houses
    trial_seconds[]=seconds
    empty!(frames)
    try
        LW.run_integrated(input)
    catch exception
        exception isa EndOfSample || rethrow()
    end
    @assert length(frames)==seconds
    copy(frames)
end

function village_compare(source,output,seconds,repeats)
    ispath(output) && error("use a fresh output directory")
    base=JSON3.read(read(source))
    @assert 0<seconds<base.clock.day_us÷1_000_000 && repeats>0
    @assert Tuple(base.scene.landscape.origin).+Tuple(base.scene.home)==(1748,86)
    mkpath(output)
    println("Four residents, ordinary coastal district, no deer, no training or trade, social sight on, native clock. ",
        seconds," ticks, ",repeats," matched seeds, own doors or village edge with one fruit each.")
    flush(stdout)
    for i in 1:repeats, start in ("return","doors"), layout in ("auto","plots_only","four_houses")
        seed=base.config.seed+i-1
        run=@timed village_trial(base,layout,start,seed,seconds)
        trace=run.value
        write(joinpath(output,"$start-$seed-$layout.json"),JSON3.write(trace))
        println((;start,seed,layout,seconds=run.time,
            active=sum(f->sum(f.active),trace),mutual=sum(f->count(==(3),f.sight),trace)))
        flush(stdout)
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    load_village_probe()
    village_compare(ARGS[1],ARGS[2],parse(Int,ARGS[3]),parse(Int,ARGS[4]))
end
