# Replay from one trusted save to a prefix of another. Keep the visible items
# and the acquisition decision separate from the action finally executed.
include("life_probe_copy.jl")
load_life_probe("plan[\"purpose_family\"]=(get(plan,\"symbol_meeting\",false)",
    "Main.life_reach(a,now,moves[a],food_targets,mb_maps[a],returning)")
include("window_391.jl")

const reachable=NamedTuple[]
function life_reach(a,now,move,targets,map,returning)
    visible=move["visible"]
    isempty(visible) && return
    near=[(v["ref"],v["distance"]) for v in visible if v["distance"]<=1.25]
    isempty(near) && return
    decision=map["acquisition"]["choice"]
    choice=decision===nothing ? nothing : decision["method"]
    selected_us=decision===nothing ? nothing : decision["selected_us"]
    push!(reachable,(;actor=a,us=now,returning,near,choice,selected_us,
        targets=[(v["ref"],v["distance"]) for v in targets]))
end

struct EndOfReachProbe <: Exception end
function life_reach_probe(dir,source_day,day,seconds)
    @assert source_day<day && 0<seconds<=DAY
    joined=deserialize(joinpath(dir,"joined-$source_day.jls"))
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    elapsed=LW.island_life_check_resume(joined,input,Deer)
    origin=source_day-elapsed+1
    start_us=elapsed*DAY*1_000_000
    stop_us=((day-origin)*DAY+seconds)*1_000_000
    for d in source_day+1:day-1
        joined=LW.island_life_continue!(joined,input;ecology=Deer)
        @assert joined.island.day==d
        println("Replayed day ",d)
        flush(stdout)
    end
    function stop(stamp,args...)
        stamp.local_us==(seconds-1)*1_000_000 && throw(EndOfReachProbe())
    end
    @test_throws EndOfReachProbe LW.island_life_continue!(joined,input;ecology=Deer,observe_tick=stop)
    prefix(s)=[e for e in s[:events] if start_us<=e["us"]<stop_us]
    actual=prefix(joined.state)
    expected=prefix(deserialize(joinpath(dir,"joined-$day.jls")).state)
    @test !isempty(actual) && actual==expected
    println(length(actual)," action transitions. Reachable observations: ",length(reachable))
    for a in LW.IDS
        events=filter(e->e["actor"]==a,actual)
        times=[e["us"] for e in events]
        for row in reachable
            row.actor==a || continue
            e=events[searchsortedlast(times,row.us)]
            d=origin+fld(row.us,DAY*1_000_000)
            sec=row.us÷1_000_000%DAY
            println(JSON3.write(merge(row,(;day=d,sec,action=e["action"],method=e["method"],status=e["status"]))))
        end
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_reach_probe.jl OUTPUT_DIR SOURCE_DAY END_DAY SECONDS")
    life_reach_probe(ARGS[1],parse.(Int,ARGS[2:end])...)
end
