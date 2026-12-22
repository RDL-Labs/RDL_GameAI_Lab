# Offline audit. Only the four-person experiment's disposable source copy
# gets counters. No candidate reordering, extra ray casts or random draws.
include("life_probe_copy.jl")
mutable struct ScanStat
    calls::Int
    entries::Int
    tested::Int
    elapsed_ns::UInt64
end
const scan_stats=Dict{Symbol,ScanStat}()
function scan_note(key,n,visited=n,elapsed=UInt64(0))
    stat=get!(() -> ScanStat(0,0,0,0),scan_stats,key)
    stat.calls+=1
    stat.entries+=n
    stat.tested+=visited
    stat.elapsed_ns+=elapsed
    nothing
end

# Track the number tested before a short-circuit. Times include predicate
# execution and counting; they are diagnostics, not speed comparisons.
function scan_any(key,predicate,circles)
    started=time_ns()
    checked=0
    for circle in circles
        checked+=1
        if predicate(circle)
            scan_note(key,length(circles),checked,time_ns()-started)
            return true
        end
    end
    scan_note(key,length(circles),checked,time_ns()-started)
    false
end

function install_scan_probes(root)
    function change(file,anchor,edit;expected=1)
        path=joinpath(root,"src/lw",file*".jl")
        src=replace(read(path,String),"\r\n"=>"\n")
        length(findall(anchor,src))==expected || error("lost anchor in $file: $anchor")
        write(path,replace(src,anchor=>edit))
    end
    before(file,anchor,extra;expected=1)=change(file,anchor,extra*"\n"*anchor;expected)
    movement="perception/movement"
    before(movement,"for j in eachindex(food)","scan_start=time_ns(); scan_inside=0")
    before(movement,"forward,right=dx*s+dz*c","scan_inside+=1")
    before(movement,"coverage=length(visible)", "Main.scan_note(:food,length(food),scan_inside,time_ns()-scan_start)")
    change(movement,"any(o->segment_hit(origin,point,o,0.),visual_obstacles)",
        "Main.scan_any(:food_shadow,o->segment_hit(origin,point,o,0.),visual_obstacles)";expected=2)
    change("world/moving_world","any(o->segment_hit(origin,endpoint,o,margin),obstacles)",
        "Main.scan_any(obstacles===w.obstacles ? :actual_move : :forecast_move,o->segment_hit(origin,endpoint,o,margin),obstacles)")
    change("simulation/day","any(o->segment_hit(p,(Float64(home[1]),Float64(home[2])),o,0.),visual_obstacles)",
        "Main.scan_any(:home,o->segment_hit(p,(Float64(home[1]),Float64(home[2])),o,0.),visual_obstacles)")
    change("perception/social_sight","any(o->segment_hit(p,q,o,0.),visual_obstacles)",
        "Main.scan_any(:social,o->segment_hit(p,q,o,0.),visual_obstacles)")
    before("perception/skyline","for (oi,o) in enumerate(objects)","Main.scan_note(:skyline,length(objects))")
    before("perception/landmark_shapes","for (j,circle) in blockers",
        "Main.scan_note(blockers===shapes ? :beacon_local : :beacon_full,length(blockers),0)")
    before("perception/landmark_shapes","j==i && continue",
        "Main.scan_stats[blockers===shapes ? :beacon_local : :beacon_full].tested+=1")
    lighting="perception/local_lighting"
    before(lighting,"for (i,emitter) in enumerate(field.emitters)","scan_start=time_ns(); scan_sources=0; scan_blockers=0; scan_rays=0; scan_entries=0")
    before(lighting,"dx,dz=x-emitter.position","scan_sources+=1")
    before(lighting,"for occluder in field.by_light[i]","scan_rays+=1; scan_entries+=length(field.by_light[i])")
    before(lighting,"hit=RDLMigrationProbe.ray_hit","scan_blockers+=1")
    before(lighting,"    brightest\nend","Main.scan_note(:lighting,length(field.emitters),scan_sources,time_ns()-scan_start); Main.scan_occlusion(scan_rays,scan_entries,scan_blockers)")
    before("world/island_district","foreach(district_material,land.surface)","Main.scan_note(:district_validation,length(land.surface))")
    before("learning/mb_return_outlook","for key in sort(collect(keys(s[\"edges\"])))",
        "Main.scan_note(:outlook_edges,length(s[\"edges\"])); Main.scan_note(:outlook_nodes,length(s[\"nodes\"]))")
    before("learning/mb_goal_activation","for key in keys(s[\"nodes\"])","Main.scan_note(:goal_nodes,length(s[\"nodes\"]))")
    before("learning/mb_goal_activation","for (key,edge) in s[\"edges\"]","Main.scan_note(:goal_edges,length(s[\"edges\"]))")
    before("learning/mb_map","for (key,e) in s[\"edges\"]","Main.scan_note(:outgoing,length(s[\"edges\"]))")
    before("learning/mb_place","for (k,e) in map[\"edges\"]","Main.scan_note(:camp_learning,length(map[\"edges\"]))")
    before("learning/mb_chunks","for id in sort(collect(keys(s[\"chunks\"])))",
        "Main.scan_note(:chunks,length(s[\"chunks\"]))";expected=2)
    before("decision/food_goal","for c in values(get(map,\"chunks\",D()))","Main.scan_note(:food_chunks,length(get(map,\"chunks\",())))")
    before("learning/landmark_routes","for key in sort(collect(keys(m[\"routes\"])))",
        "Main.scan_note(:routes,length(m[\"routes\"]))")
    before("learning/mb_exploration_relations","targets=unique([l[\"source\"]",
        "Main.scan_note(:exploration_links,length(r[\"links\"]))")
    before("learning/mb_sleep","matches=mb_correspondences(s,[h[\"from\"]",
        "Main.scan_note(:sleep_hypotheses,length(state[\"hypotheses\"]))")
end
function scan_occlusion(rays,entries,visited)
    stat=get!(() -> ScanStat(0,0,0,0),scan_stats,:lighting_shadow)
    stat.calls+=rays
    stat.entries+=entries
    stat.tested+=visited
end
load_life_probe(Pair{String,String}[];before_load="install_scan_probes(trial_root)\n")
function finish_scan(output,day)
    counts=Dict(k=>(;s.calls,s.entries,visited=s.tested,timed_s=s.elapsed_ns==0 ? nothing : s.elapsed_ns/1e9) for (k,s) in scan_stats)
    life_write(joinpath(output,"scan-$day.json"),counts)
    empty!(scan_stats)
end

# Stop after the second complete daily log, before making an extra checkpoint.
let path=joinpath(@__DIR__,"life_summer.jl")
    hook="stop=isfile(joinpath(output,\"STOP\"))"
    src=read(path,String)
    @assert length(findall(hook,src))==1
    include_string(Main,replace(src,hook=>"finish_scan(output,day); day==firstday+1 && break\n"*hook),path)
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_scan_audit.jl EVE_JLS NO_DEER_DIR NEW_OUTPUT")
    source,reference,output=ARGS
    header=JSON3.read(read(joinpath(reference,"started.json"),String))
    @assert !header.deer_enabled && header.source_sha==bytes2hex(open(sha256,source))
    summer_life(source,output;deer_enabled=false)
    @testset "Same two days with counters" begin
        for file in ("started.json","input.json")
            @test open(sha256,joinpath(output,file))==open(sha256,joinpath(reference,file))
        end
        for day in header.firstday:header.firstday+1
            function row(dir)
                daily=JSON3.read(read(joinpath(dir,"day-$day.json"),String),Dict{String,Any})
                pop!(daily,"elapsed_s")
                daily
            end
            @test isequal(row(output),row(reference))
        end
    end
end
