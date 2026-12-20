# Common day 393 checks. Load the observation hook into the disposable build first.
include("window_391.jl")

const WARM_SECONDS=180
const MEASURE_SECONDS=240
struct ViewReplayStop <: Exception end
function replay_views(dir,frames)
    empty!(frames)
    input=JSON3.read(read(joinpath(dir,"input.json"),String))
    joined=deserialize(joinpath(dir,"joined-392.jls"))
    @test LW.island_life_check_resume(joined,input,Deer)==2
    function observe_tick(stamp,args...)
        stamp.local_us+1_000_000==(WARM_SECONDS+MEASURE_SECONDS)*1_000_000 && throw(ViewReplayStop())
    end
    @test_throws ViewReplayStop LW.island_life_continue!(joined,input;ecology=Deer,observe_tick)
    @test length(frames)==length(LW.IDS)*MEASURE_SECONDS
end

function check_view_runs(output)
    readrun(name)=deserialize(joinpath(output,"$name.jls"))
    reference=readrun("base1")
    for name in ("circle1","circle2","base2")
        current=readrun(name)
        @test keys(reference)==keys(current)
        for key in keys(reference)
            @test isequal(reference[key],current[key])
        end
    end
end
