using Test, Serialization, JSON3

# Short-clock integration fixture, not a native-day survival/performance test.
# Four actors share one ground item at a taught home; no item actions are
# scheduled. The normal runtime must fetch it and return it through executors.
# A copied source has an explicit four-actor roster without changing the repo's
# default roster, matching the ordinary experiment runners.
module FishingRodRuntimeChecks
using Test, Serialization, JSON3
const SOURCE=mktempdir(;prefix="rdl-fishing-rod-runtime-")
cp(normpath(joinpath(@__DIR__,"../../src")),joinpath(SOURCE,"src"))
write(joinpath(SOURCE,"src/data/lw_actor_ids.jl"),
    "const IDS=(\"npc_a\",\"npc_b\",\"npc_c\",\"npc_d\")\n")
include(joinpath(SOURCE,"src/lw/LW.jl"))

const CLOCK=merge(LW.native_clock(),(day_us=1_200_000_000,
    phase_boundaries_us=[0,900_000_000,1_050_000_000,1_200_000_000],
    quiet_night_us=1_140_000_000,sleep_rest_us=60_000_000))
const KWARGS=(basic_loop=true,landmark_routes=true,mb_simulation=true,
    choice_seed=97,shared_stores=false)
const EVIDENCE=Dict{String,Any}()
function save_evidence!()
    isempty(ARGS) && return
    output=abspath(ARGS[1]);mkpath(dirname(output))
    write(output,JSON3.write(EVIDENCE))
end

function scene(;training=false)
    ids=LW.IDS
    merge(LW.native_scene(97),(
        name="shared_fishing_rod_short_runtime",home=[0.,4.],
        positions=[[.2*(index-2),4.] for index in eachindex(ids)],
        reserve=fill(100.,length(ids)),initial_inventory=fill(0,length(ids)),
        initial_personal_stock=fill(training ? 1 : 0,length(ids)),
        initial_personal_food_counts=NamedTuple{Tuple(Symbol.(ids))}(
            Tuple([0,0,0,0,training ? 1 : 0,0,0,0] for _ in ids)),
        typed_food=true,food_processing=true,game_proficiency=true,
        configured_fishing_training=training,
        configured_salt_tasting=false,configured_salted_fish_sample=false,
        personal_houses=false,personal_house_idle=false,post_return_idle=false,
        post_return_meal=false,sleep_external_gate=false,
        incidental_items=false,item_exchange=false,item_attention=false,
        food_security_provision=false,food_desire=false,
        food=Any[(x=0.,z=8.,stock=100,renewable=false,food_kind=5,
            appearance="fishing_water",acquisition="fishing")],
        obstacles=Any[],low_obstacles=Any[],ground_patches=Any[],hazards=Any[],
        food_facilities=[(id=1,x=0.,z=4.,height=1.,radius=.25,
            work_radius=2.,color="brown",processing_kinds=[3,5])],
        fishing_rod_item_id=91,
        portable_items=Any[(id=91,kind=5,x=0.,z=4.3)],
        item_kinds=[(id=5,label="fishing_rod",color="brown",size=.8,mass=.5)]))
end

function summarize(result)
    fishing=result["food_resources"]["game_proficiency"]["fishing"]
    tools=Dict(actor=>LW.configured_fishing_tool_snapshot(result["mb_map"][actor]) for actor in LW.IDS)
    Dict("attempts"=>sum((get(state,"attempts",0) for state in values(fishing));init=0),
        "caught"=>sum((get(state,"caught",0) for state in values(fishing));init=0),
        "fishing"=>fishing,"item_counts"=>result["portable_items"]["counts"],
        "tools"=>tools,"counts"=>result["counts"],
        "final_items"=>result["portable_items"]["items"],
        "events"=>[event for event in result["events"] if
            get(event,"action",nothing) in ("fish","item_pickup","item_drop","item_retrieve")])
end

const RESULT=@testset "shared fishing rod normal LW integration" begin
    @test length(LW.IDS)==4
    for training in (false,true)
        name=training ? "teaching" : "ordinary"
        mktempdir() do checkpoints
            timed=@timed LW.lw_day(scene(;training),CLOCK;KWARGS...,days=1,
                checkpoint_dir=checkpoints)
            result=timed.value;summary=summarize(result)
            summary["elapsed_seconds"]=timed.time
            summary["allocated_bytes"]=timed.bytes
            summary["gc_seconds"]=timed.gctime
            EVIDENCE[name]=summary
            save_evidence!()
            saved=deserialize(joinpath(checkpoints,"day-001.jls")).state
            @test length(result["daily"])==1
            @test Set(keys(result["final_agents"]))==Set(LW.IDS)
            @test length(result["portable_items"]["items"])==1
            @test result["portable_items"]["items"][1]["id"]==91
            @test LW.item_audit!(saved[:items],saved[:w])===nothing
            @test LW.food_audit!(saved[:foods],saved[:w],saved[:stock],saved[:shared],saved[:stores])===nothing
            @test get(summary["item_counts"],"picked_up",0)>0
            @test summary["attempts"]>0
            @test get(summary["item_counts"],"dropped",0)>0
            @test all(length(tool["records"])<=LW.CONFIGURED_FISHING_TOOL_RULES.record_limit for tool in values(summary["tools"]))
            # Shared contention is observed rather than resolved by revealing
            # another actor's unobserved inventory or by cloning the tool.
            @test any(any(get(row,"availability",nothing)=="observed_busy" for row in tool["records"])
                for tool in values(summary["tools"]))
            # Preparing an item is not a fish catch.
            @test all(get(event,"status",nothing)!="picked_up" for event in summary["events"]
                if event["action"] in ("item_pickup","item_retrieve"))
        end
    end
    @testset "communal return before private-house idle" begin
        # Explicit return-period fixture: an actor reaches camp with the rod.
        # No scheduled drop or forced idle action; ordinary house scheduling
        # and the tool adapter must settle the loan before entering idle mode.
        # This reaches the house at night; daytime-only idle_ticks are not an
        # assertion about the night's separate sleep/quiet-rest mechanism.
        house_scene=merge(scene(),(personal_houses=true,personal_house_idle=true,
            food=Any[],initial_personal_stock=fill(20,length(LW.IDS)),
            initial_personal_food_counts=NamedTuple{Tuple(Symbol.(LW.IDS))}(
                Tuple([0,0,0,20,0,0,0,0] for _ in LW.IDS)),
            portable_items=Any[(id=91,kind=5,x=0.,z=4.,location="held",owner=first(LW.IDS))]))
        house_clock=merge(CLOCK,(day_us=60_000_000,
            phase_boundaries_us=[0,0,40_000_000,60_000_000],
            quiet_night_us=55_000_000,sleep_rest_us=5_000_000))
        result=LW.lw_day(house_scene,house_clock;KWARGS...,days=1)
        rod=only(result["portable_items"]["items"])
        house=result["mb_map"][first(LW.IDS)]["configured_house"]
        EVIDENCE["house_idle"]=Dict("item_counts"=>result["portable_items"]["counts"],
            "rod"=>rod,"house"=>house,"tool"=>LW.configured_fishing_tool_snapshot(result["mb_map"][first(LW.IDS)]))
        save_evidence!()
        @test rod["owner"]===nothing
        @test rod["location"]==Int(LW.ITEM_GROUND)
        @test result["portable_items"]["counts"]["dropped"]==1
        @test house["entries"]>0
        @test house["mode"]=="idle"
        first_idle=first(filter(row->row["to"]=="idle",house["records"]))["us"]
        drop=only(filter(row->row["action"]=="item_drop",rod["history"]))
        @test drop["us"]<first_idle
    end
end

save_evidence!()
println("FISHING_ROD_RUNTIME ",JSON3.write(Dict(name=>Dict(
    "attempts"=>row["attempts"],"caught"=>row["caught"],"items"=>row["item_counts"],
    "seconds"=>row["elapsed_seconds"]) for (name,row) in EVIDENCE if haskey(row,"elapsed_seconds"))))
end
