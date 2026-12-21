# Trusted six-zone checkpoint, stage 5. No external language service.
isdefined(@__MODULE__,:LW) || include("four_actors.jl")
@assert LW.IDS==("npc_a","npc_b","npc_c","npc_d")
include("window_391.jl")

const LIFE_CONFIG=(days=1,seed=20261007,learning="full",food="finite",hazards="off",
    ground="patches",ground_perception="on",ground_continuity="on",ground_wear="on",
    continuous_descent="on",rho_profile="home-distance",running="on",general_landmarks="on",
    mb_simulation="on",mb_sleep="on",mb_chunks="on",general_sleep="review",
    food_body="on",body_purpose="on",digestion="ordinary",stores="personal",home_observation="on")
const LIFE_COURSE=(configured_tasting_one_day=true,configured_processing_teaching=true,
    configured_camp_landmark=true,configured_camp_experience=true,
    configured_camp_guide=true,configured_camp_guide_heading=135.,
    food_aroma=true,macronutrient_body=true,sleep_external_gate=true)
# Local LW coordinates around the non-solid fire. Keep B/C in place and
# move A/D west so both the teacher and the workshop fit in near vision.
const LIFE_STARTS=((0.,6.85),(-.65,6.85),(-.65,5.15),(0.,5.15))

function island_first_life(source,output)
    ispath(output) && error("choose a new directory")
    mkpath(output)
    println("Day 390 end -> 391. Roster ",LW.IDS," positions ",LIFE_STARTS)
    println("Settings ",LIFE_CONFIG," fixed first-day course ",LIFE_COURSE)
    println("No initial supplies except lesson samples. Shared acorns and summer fruit. Existing sleep/collapse gates. ",
        "Basic food requests and replies enabled. No private renewal, negotiated trade, ",
        "assistance course, daily delivery or API. Fixed first-day robot guide: both practices, ",
        "assembly, six stops, return, remaining samples. Budget from departure: 1200s.")
    flush(stdout)
    input_sha=bytes2hex(open(sha256,source))
    saved=deserialize(source)
    @assert saved.version==VERSION && saved.run.elapsed==390 && saved.layout==:zones && saved.whole_herd
    (;run,model,acorn_decay,whole_herd,place_checks)=saved
    started=time_ns()
    function progress(stage,world_us)
        row=(;stage,world_us,elapsed_s=(time_ns()-started)/1e9)
        open(joinpath(output,"progress.jsonl"),"a") do io
            println(io,JSON3.write(row))
        end
        println(row)
        flush(stdout)
    end
    progress("loaded",run.trial.island_run.herd.tick*1_000_000)
    timed=@timed LW.island_life_day!(run,model;ecology=Deer,config=LIFE_CONFIG,
        positions=LIFE_STARTS,lessons=LIFE_COURSE,acorn_decay,whole_herd,place_checks,progress)
    (;island,input,state,cells,summary,simulation,local_food,deer_seconds)=timed.value
    timing=(elapsed_s=timed.time,gc_s=timed.gctime,bytes=timed.bytes)
    println((;timing,local_food,deer_seconds,alive=island.alive))
    flush(stdout)
    write(joinpath(output,"input.json"),JSON3.write(input))
    serialize(joinpath(output,"joined-391.jls"),(;saved,state,cells,input_sha,local_food,deer_seconds,island,timing))
    @testset "One native island day with four learners" begin
        @test island.day==391 && island.tick==391DAY
        @test simulation["world_checkpoint"]["next_us"]==391input.clock.day_us
        @test length(state[:daily])==length(state[:day_starts])==1
        @test sum(state[:stock])+local_food.unavailable+local_food.picked==local_food.opening
        @test island.acorns.picked==LW.island_acorns_picked(local_food)
        @test sum(f->sum(f.quantity),acorn_decay.falls)≈island.acorns.remaining
        @test allunique(cells)
        @test input_sha==bytes2hex(open(sha256,source))
        @test length(LW.IDS)==4
        for a in LW.IDS
            @test summary["agents"][a]["operations"]==DAY
            @test summary["agents"][a]["body"]["rule"]=="three-nutrient-human-v2"
            @test haskey(state[:mb_maps][a],"processing_teaching")
            println(a," ",state[:counts][a]," ",summary["agents"][a]["night_statuses"])
        end
    end
    write(joinpath(output,"completed.json"),JSON3.write((;day=island.day,input_sha,timing,local_food,deer_seconds)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_391.jl DAY_390_JLS NEW_OUTPUT")
    island_first_life(ARGS...)
end
