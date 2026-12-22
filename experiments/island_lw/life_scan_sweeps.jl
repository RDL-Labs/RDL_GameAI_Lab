# Count the repeated filters without changing their order. Run separately
# from the two-day scan probe. Only the disposable copy is instrumented.
using Test
include("life_probe_copy.jl")

const sweep_names=(:ground_methods,:mb_methods,
    :island_and_world_balance,:typed_food_audit,:stock_by_kind,:outlook_build,
    :outlook_edge_index,:outlook_home_nodes,:outlook_search,:queue_grew,:queue_unchanged,
    :ground_expired_lookups,:ground_cleanup)
const sweep_totals=zeros(Int,4,length(sweep_names))
const light_ranges=NamedTuple[]
function survey_lights(field)
    # No filtering in the replay. A light ray ending inside an emitter's
    # illumination disc can only hit a circle intersecting that disc.
    for emitter in field.emitters
        radius=sqrt(emitter.radius_squared)
        overlaps=count(field.occluders) do o
            o.object_index==emitter.object_index && return false
            d=hypot(o.circle.x-emitter.position[1],o.circle.z-emitter.position[2])
            d<=(radius+o.circle.radius)*(1+sqrt(eps(Float64)))
        end
        push!(light_ranges,(;emitter.object_index,radius,occluders=length(field.occluders),overlaps))
    end
end
function finish_sweep!(key,before,after,started)
    elapsed=Int(time_ns()-started)
    sweep_totals[1,key]+=1
    sweep_totals[2,key]+=before
    sweep_totals[3,key]+=before-after
    sweep_totals[4,key]+=elapsed
end

function instrument_sweeps(root)
    # Section 1 still counts full table scans. Section 12 counts targeted
    # lookups. Both are nested within the actor-level cleanup in section 13.
    function measure_methods!(lines,key,anchor,table)
        index=only(findall(line->startswith(strip(line),anchor),lines))
        lines[index]="sweep_size=length($table); sweep_start=time_ns()\n"*lines[index]*
            "\nMain.finish_sweep!($key,sweep_size,length($table),sweep_start)"
    end
    file=joinpath(root,"src/lw/perception/ground_continuity.jl")
    lines=readlines(file)
    measure_methods!(lines,1,"filter!(kv->!startswith(first(kv),\"ground_\")","loop.methods")
    index=only(findall(line->strip(line)=="delete!(loop.methods,ref)",lines))
    lines[index]="size_before=length(loop.methods); lookup_start=time_ns()\n"*lines[index]*
        "\nMain.finish_sweep!(12,1,1+length(loop.methods)-size_before,lookup_start)"
    write(file,join(lines,"\n")*"\n")
    file=joinpath(root,"src/lw/simulation/day.jl")
    lines=readlines(file)
    measure_methods!(lines,2,"mb_prune_methods!(s.methods,mb_maps[a])","s.methods")
    index=only(findall(line->startswith(strip(line),"prune_ground_methods!("),lines))
    lines[index]="cleanup_start=time_ns()\n"*lines[index]*"\nMain.finish_sweep!(13,1,1,cleanup_start)"
    function wrap(key,first_anchor,last_anchor)
        i=only(findall(line->startswith(strip(line),first_anchor),lines))
        j=only(findall(line->startswith(strip(line),last_anchor),lines))
        @assert i<=j
        lines[i]="sweep_start=time_ns()\n"*lines[i]
        lines[j]*="\nMain.finish_sweep!($key,length(stock),length(stock),sweep_start)"
    end
    wrap(3,"unavailable=island_life===nothing","@assert shared+sum(stock)")
    wrap(4,"foods!==nothing && food_audit!","foods!==nothing && food_audit!")
    write(file,join(lines,"\n")*"\n")
    instrument_life_copy(root,"tree_resources=get(spec,:tree_resources,nothing)","Main.survey_lights(local_lighting)")
    file=joinpath(root,"src/lw/world/food_resources.jl")
    lines=readlines(file)
    wrap(5,"for i in eachindex(stock);r.scratch","for i in eachindex(stock);r.scratch")
    write(file,join(lines,"\n")*"\n")
    file=joinpath(root,"src/lw/learning/mb_return_outlook.jl")
    write(file,instrument_outlook(readlines(file)))
end

function instrument_outlook(lines)
    start=only(findall(line->startswith(strip(line),"state[\"next_us\"]=now+"),lines))
    stop=only(findall(line->startswith(strip(line),"state[\"paths\"]=paths;state[\"outgoing\"]=outgoing"),lines))
    homes=only(findall(line->startswith(strip(line),"queue="),lines))
    search=only(findall(line->strip(line)=="expanded=0",lines))
    expand=only(findall(line->startswith(strip(line),"for key in get(incoming,item.node,"),lines))
    order=only(findall(line->startswith(strip(line),"sort!(queue,by=") ||
        startswith(strip(line),"mb_order_return_queue!(queue,"),lines))
    @assert start<homes<search<expand<order<stop
    lines[start]="sweep_size=length(s[\"edges\"]); sweep_start=time_ns()\n"*lines[start]
    lines[homes]="Main.finish_sweep!(7,sweep_size,sweep_size,sweep_start); home_start=time_ns()\n"*lines[homes]
    lines[search]="n_home_candidates=length(s[\"nodes\"]); Main.finish_sweep!(8,n_home_candidates,n_home_candidates,home_start); search_start=time_ns()\n"*lines[search]
    lines[expand]="n_pending=length(queue)\n"*lines[expand]
    # Time the same boundary in both versions, including truncation.
    lines[order]="n_sort=length(queue); sort_start=time_ns()\n"*lines[order]*
        "\nMain.finish_sweep!(n_sort>n_pending ? 10 : 11,n_sort,length(queue),sort_start)"
    lines[stop]="Main.finish_sweep!(9,expanded,expanded,search_start)\n"*lines[stop]*
        "\nMain.finish_sweep!(6,sweep_size,sweep_size,sweep_start)"
    join(lines,"\n")*"\n"
end
struct SweepEnd <: Exception end

function measure_sweeps(dir,out;warm=180,measure=600)
    ispath(out) && error("use a new report")
    completed=JSON3.read(read(joinpath(dir,"completed.json"),String))
    @assert !completed.deer_enabled
    path=joinpath(dir,"joined-$(completed.lastday).jls")
    joined=deserialize(path)
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    @test LW.island_life_check_resume(joined,input,Deer)==completed.days
    @test !joined.island.deer_enabled && input.scene.typed_food
    @test input.config.ground_continuity=="on" && input.config.mb_simulation=="on"
    graph=map(LW.IDS) do actor
        mem=joined.state[:mb_maps][actor]
        (;actor,nodes=length(mem["nodes"]),edges=length(mem["edges"]),chunks=length(mem["chunks"]),
            methods=Dict(k=>length(v.methods) for (k,v) in joined.state[:loops][actor]))
    end
    started=Ref(UInt64(0))
    elapsed=Ref(0.)
    warm_builds=Ref(0)
    function record(stamp,args...)
        sec=stamp.local_us÷1_000_000+1
        if sec==warm
            warm_builds[]=sweep_totals[1,6]
            GC.gc()
            fill!(sweep_totals,0)
            started[]=time_ns()
        elseif sec==warm+measure
            elapsed[]=(time_ns()-started[])/1e9
            throw(SweepEnd())
        end
    end
    @test_throws SweepEnd LW.island_life_continue!(joined,input;ecology=Deer,observe_tick=record)
    @test sweep_totals[1,3]==sweep_totals[1,4]==measure
    @test sweep_totals[1,5]==measure
    @test sweep_totals[1,2]<=sweep_totals[1,13]
    @test 0<=sweep_totals[3,12]<=sweep_totals[2,12]
    @test sweep_totals[4,1]+sweep_totals[4,12]<=sweep_totals[4,13]
    @test all(sweep_totals[1,6:9].==sweep_totals[1,6])
    @test sweep_totals[2,7]==sweep_totals[2,6]
    @test sum(sweep_totals[4,10:11])<=sweep_totals[4,9]
    summary=map(eachindex(sweep_names)) do i
        calls,entries,removed,ns=sweep_totals[:,i]
        (;section=sweep_names[i],calls,entries,removed,seconds=ns/1e9)
    end
    report=(;source_sha=bytes2hex(open(sha256,path)),day=completed.lastday+1,warm,measure,
        elapsed_s=elapsed[],warm_builds=warm_builds[],graph,light_ranges,summary)
    println(summary)
    life_write(out,report)
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_scan_sweeps.jl NO_DEER_DIR NEW_OUTPUT_JSON")
    load_life_probe(Pair{String,String}[];before_load="instrument_sweeps(trial_root)\n")
    include("life_summer.jl")
    @testset "Method filters and inventory audits, no save" measure_sweeps(ARGS...)
end
