# Isolate viewing geometry in the open camp. Actual turns, lighting and
# practice decisions are checked separately in the full day report.
include("life_391.jl")

function island_teacher_sight(starts)
    camp=LW.district_camp_features()
    spec=(home=LW.ISLAND_DISTRICT.local_home,food_batch_expiry=true,food_aroma=true)
    teacher=LW.configured_processing_teacher_for_camp(spec,camp.facilities;day_us=DAY*1_000_000)
    class_world=LW.world(true)
    maps=Dict(a=>LW.mb_map_state(a) for a in LW.IDS)
    for (a,p) in zip(LW.IDS,starts)
        class_world.positions[a]=p
        LW.configured_processing_teaching_begin!(maps[a],0)
    end
    LW.configured_processing_teacher_start!(teacher,0)
    for sec in 0:DAY-1
        now=sec*1_000_000
        LW.configured_processing_teacher_tick!(teacher,now)
        finished=teacher["status"]=="complete"
        for a in LW.IDS
            offset=teacher["position"].-class_world.positions[a]
            packet=LW.configured_processing_teacher_view(teacher,class_world,a,atand(offset...),now;
                visual_obstacles=(),illumination=1.)
            LW.configured_processing_teaching_observe!(maps[a],packet,now;finished)
        end
        finished && break
    end
    @test teacher["status"]=="complete"
    [maps[a]["processing_teaching"] for a in LW.IDS]
end

@testset "Island workshop viewed from four starts" begin
    prior=JSON3.read(read(joinpath(@__DIR__,"life_391.json"),String)).population
    @test [p.actor for p in prior]==collect(LW.IDS)
    original=island_teacher_sight([Tuple(p.start) for p in prior])
    revised=island_teacher_sight(LIFE_STARTS)
    @test [l["visible_ticks"] for l in original]==[p.teacher_visible_ticks for p in prior]
    @test all(l->l["visible_ticks"]>0 && l["lessons"]==original[2]["lessons"],revised)
    @test length(original[2]["lessons"])==length(LW.PROCESSING_TEACHER_STATION_RULES.kinds)
    for (a,before,after) in zip(LW.IDS,original,revised)
        println(a," visible ",before["visible_ticks"]," -> ",after["visible_ticks"],
            ", learned ",length(before["lessons"])," -> ",length(after["lessons"]))
    end
end
