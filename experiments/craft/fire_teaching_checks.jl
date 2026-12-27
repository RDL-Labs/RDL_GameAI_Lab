using Test, Serialization
isdefined(@__MODULE__, :LW) || include("../../src/lw/LW.jl")

# 暫定固定の局所研修。指定するのは役割、視線、材料、授受と試行機会。
# 実演の成立、記憶、再現の成否は指定しない。通常LWの初期知識にはしない。
function fire_school(;relay_moisture=0.)
    a,b,c = LW.IDS[1:3]
    home = (0.,0.)
    world = LW.world(true)
    for actor in LW.IDS
        world.positions[actor] = home
        world.inventory[actor] = 0
    end
    world.positions[c] = (0.,.45)
    stores = Dict(actor=>0 for actor in LW.IDS)
    spec = (home=home, fire_starter_item_id=92,
            portable_items=[(id=92,kind=6,x=0.,z=.70)],
            item_kinds=[(id=6,label="fire_starter",color="brown")])
    items = LW.portable_items(spec,world)
    trees = LW.tree_landscape_scene(20261005).tree_resources
    pieces = [p for id in sort!(collect(keys(trees.trees))) for p in LW.tree_parts(trees,id,:branch,0)]
    function pile(x,z,i; moisture=0.)
        fire = LW.Hearth(x,z)
        @test LW.feed_branch!(fire,trees,pieces[i],0;moisture)
        fire
    end
    demo, exercise, damp = pile(0.,1.,1), pile(.4,.8,2), pile(.4,.8,3;moisture=1.)
    relay = pile(-.4,.8,4;moisture=relay_moisture)
    sample = LW.craft_item_appearance(LW.item_properties(only(spec.item_kinds),LW.item_kind_defaults(6)))
    settings = (concept_teacher=c, starter_appearance=sample)
    (;a,b,c,world,stores,spec,items,demo,exercise,damp,relay,settings)
end

fire_memory(m) = m["craft_mb:$(LW.FIRE_WORK)"]
fire_lesson(m) = only(values(fire_memory(m)["relations"]))
function fire_pass!(s, receiver)
    row = only(LW.item_inventory(s.items,s.c)["held"])
    result = LW.item_execute!(s.items,nothing,s.world,s.stores,s.spec.home,s.c,
        "hand","item_give",4_000_000;item_id=row["ref"],target=receiver)
    @test result["status"] == "given"
    @test LW.item_audit!(s.items,s.world) === nothing
    LW.advance_fire!(s.exercise,4)
    LW.advance_fire!(s.damp,4)
end

@testset "Fire lighting through a teacher and a witnessed transformation" begin
    s = fire_school()
    (;a,b,c,spec,items,world,settings,demo) = s
    teacher, watcher, missed = LW.mb_map_state.((c,b,a))
    teacher_view() = LW.fire_work_view(demo,world,items,c,0.)
    @test isempty(LW.configured_fire_plans!(settings,teacher,teacher_view(),0))
    @test !haskey(teacher,"craft_mb:fire_work")
    # Pick up an actual visible tool matching the prototype, not a gift of knowledge.
    visible = LW.item_visible(items,world,spec.home,c,0.,0;focus=:pickup,illumination=1.)["visible"]
    tool = only(r for r in visible if LW.craft_item_appearance(r) == settings.starter_appearance)
    @test LW.item_execute!(items,nothing,world,s.stores,spec.home,c,"take",
        "item_pickup",1_000_000;item_id=tool["ref"])["status"] == "picked_up"
    LW.advance_fire!(demo,1)
    @testset "Access is opt-in, personal and separate from learning" begin
        probe = deepcopy(teacher)
        @test isempty(LW.configured_fire_plans!((;),probe,teacher_view(),1_000_000))
        @test_throws ArgumentError LW.configured_fire_plans!(settings,watcher,teacher_view(),1_000_000)
        @test only(LW.configured_fire_plans!(settings,probe,teacher_view(),1_000_000)).source == :concept_network
        @test isempty(fire_memory(probe)["relations"])
        @test isempty(LW.configured_fire_plans!((;),probe,teacher_view(),1_000_000))
        @test LW.fire_phase(demo) == :out
        @test LW.fire_practice!(spec,items,world,demo,teacher,0.,2,3) === nothing
        @test demo.now_s == 1
        push!(world.obstacles,LW.RDLMigrationProbe.Circle(0.,.72,.08))
        @test teacher_view().appearance === nothing
        @test isempty(LW.configured_fire_plans!(settings,teacher,teacher_view(),1_000_000))
        empty!(world.obstacles)
    end

    @testset "A graph lookup alone cannot light wet branches or teach a success" begin
        failed_teacher, pupil = deepcopy(teacher), deepcopy(watcher)
        damp = deepcopy(s.damp)
        LW.advance_fire!(damp,1)
        failed = LW.fire_practice!(spec,items,world,damp,failed_teacher,0.,2,3;
            settings,witnesses=((memory=pupil,yaws=(0.,0.,0.)),))
        @test failed["status"] == "failed" && LW.fire_phase(damp) == :out
        @test fire_lesson(failed_teacher)["self_failures"] == 1
        @test isempty(LW.fire_craft_plans(failed_teacher,teacher_view()))
        @test isempty(fire_memory(pupil)["relations"])
    end
    witnesses = ((memory=watcher, yaws=(0.,0.,0.)), (memory=missed, yaws=(0.,180.,0.)))
    trial = LW.fire_practice!(spec,items,world,demo,teacher,0.,2,3;settings,witnesses)
    @test trial["status"] == "achieved" && LW.fire_phase(demo) == :flame
    @test [r["event"] for r in fire_memory(teacher)["records"]] == ["concept_lookup","fire_trial"]
    @test fire_lesson(teacher)["self_successes"] == 1
    @test fire_lesson(teacher)["demonstrations"] == 0
    @test isempty(fire_memory(missed)["relations"])
    @test LW.observe_fire_work!(watcher,demo,world,items,spec.home,c,0.,3_000_000) === nothing
    lesson = fire_lesson(watcher)
    @test lesson["teachers"] == LW.D(c=>1)
    @test lesson["demonstrations"] == 1 && lesson["self_successes"] == 0
    @test LW.processing_relation_forecast(lesson).probability == .5
    @test only(lesson["craft_inputs"]).items == (settings.starter_appearance,)
    @test only(lesson["craft_inputs"]).motion == LW.FIRE_START_MOTION
    @test !haskey(only(lesson["craft_inputs"]),:ref)
    @test !any(r -> r["event"] == "concept_lookup",fire_memory(watcher)["records"])
    @test all(m -> !haskey(m,"processing_mb"), (teacher,watcher,missed))
    @test isempty(LW.fire_craft_plans(watcher,LW.fire_work_view(s.exercise,world,items,b,0.)))
    # Even with the permission withdrawn the teacher can use actual experience.
    own = LW.fire_work_view(s.exercise,world,items,c,0.)
    @test only(LW.configured_fire_plans!((;),teacher,own,3_000_000)).source == :personal

    control = deepcopy(s)
    fire_pass!(control,a)
    @test LW.fire_practice!(spec,control.items,control.world,control.exercise,missed,0.,5,6;settings) === nothing
    @test LW.fire_phase(control.exercise) == :out && isempty(fire_memory(missed)["records"])
    fire_pass!(s,b)
    # Independent restored branches of B's state after watching C.
    io = IOBuffer()
    serialize(io,watcher)
    copy_watcher() = deserialize(seekstart(io))
    dry = LW.fire_work_view(s.exercise,world,items,b,0.)
    @test dry == LW.fire_work_view(s.damp,world,items,b,0.)
    @test only(LW.fire_craft_plans(copy_watcher(),dry)).source == :demonstration
    wet = copy_watcher()
    @test LW.fire_practice!(spec,items,world,s.damp,wet,0.,5,6)["status"] == "failed"
    @test LW.fire_phase(s.damp) == :out
    @test fire_lesson(wet)["self_failures"] == 1 && fire_lesson(wet)["self_successes"] == 0
    @test LW.processing_relation_forecast(fire_lesson(wet)).H == .5
    @test LW.processing_relation_forecast(fire_lesson(wet)).probability == 1/3
    @testset "Unseen result and a misleading appearance" begin
        interrupted = copy_watcher()
        plan = only(LW.fire_craft_plans(interrupted,dry))
        attempt = LW.fire_trial!(interrupted,plan,5_000_000)
        @test LW.finish_fire_trial!(interrupted,attempt,nothing,6_000_000)["status"] == "interrupted"
        @test LW.finish_fire_trial!(interrupted,attempt,LW.FIRE_GLOW,6_000_000) === nothing
        @test fire_lesson(interrupted) == lesson
        # Both objects look the same. The real starter is also in B's hand,
        # with a different handle from the one seen during the demonstration.
        alternate = (;spec..., fire_starter_item_id=94, portable_items=[
            (id=id,kind=6,x=0.,z=0.,location="held",owner=b) for id in (93,94)])
        tools = LW.portable_items(alternate,world)
        test_pile = deepcopy(s.exercise)
        @test LW.fire_practice!(alternate,tools,world,test_pile,copy_watcher(),0.,5,6) === nothing
        @test LW.fire_practice!(alternate,tools,world,test_pile,copy_watcher(),0.,5,6;
                                selected_ref=93)["status"] == "failed"
        @test LW.fire_phase(test_pile) == :out
        @test LW.fire_practice!(alternate,tools,world,deepcopy(s.exercise),copy_watcher(),0.,5,6;
                                selected_ref=94)["status"] == "achieved"
        @test LW.item_audit!(tools,world) === nothing
    end
    world.positions[b] = (0.,.20)
    result = LW.fire_practice!(spec,items,world,s.exercise,watcher,0.,5,6;
        witnesses=((memory=missed,yaws=(0.,0.,0.)),))
    @test result["status"] == "achieved" && LW.fire_phase(s.exercise) == :flame
    @test lesson["self_successes"] == 1 && lesson["demonstrations"] == 1
    @test LW.processing_relation_forecast(lesson).probability == 2/3
    @test last(fire_memory(watcher)["records"])["source"] == "demonstration"
    @test only(LW.fire_craft_plans(watcher,dry)).source == :personal
    @test LW.fire_practice!(spec,items,world,s.exercise,watcher,0.,7,8) === nothing
    @test LW.item_audit!(items,world) === nothing
    @test only(values(items["items"]))["owner"] == b
    @testset "B passes the skill to A with direct access disabled" begin
        @test fire_lesson(missed)["teachers"] == LW.D(b=>1)
        @test LW.item_execute!(items,nothing,world,s.stores,spec.home,b,
            "hand-again","item_give",7_000_000;item_id=tool["ref"],target=a)["status"] == "given"
        LW.advance_fire!(s.relay,7)
        relay = LW.fire_practice!(spec,items,world,s.relay,missed,0.,8,9)
        @test relay["status"] == "achieved" && LW.fire_phase(s.relay) == :flame
        @test relay["source"] == "demonstration"
        @test fire_lesson(missed)["self_successes"] == 1
        @test all(r -> r["event"] != "concept_lookup",fire_memory(missed)["records"])
        @test LW.item_audit!(items,world) === nothing
        @test only(values(items["items"]))["owner"] == a
    end
    println((;teacher=trial["status"], watcher=result["status"], missed=LW.fire_phase(control.exercise),
              relay=LW.fire_phase(s.relay), dry=LW.processing_relation_forecast(lesson),
              wet=LW.processing_relation_forecast(fire_lesson(wet))))
end
