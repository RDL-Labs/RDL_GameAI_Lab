using Test
include("acorn_transfer.jl")

# Controlled local plots. A new tree differs in colour and position from the
# lesson. A second, slightly nearer, slender tree competes in both directions.
const GROVE_PLOTS=((2.,5.),(2.25,4.6),(1.8,5.6))
function grove_plot(x,z;stock=1,reverse_order=false)
    trees=[grove_tree((x,z);stock,bark=0x794b34),
        grove_tree((-sign(x)*2.,4.6);thin=true,bark=0x613a22)]
    grove_scene(reverse_order ? reverse(trees) : trees,(0.,0.))
end

function grove_probe(memory,x,z;stock=1,reverse_order=false,on_photo=nothing)
    # Every scene gets a fresh copy of the same personal memory. The
    # placement is used here only for the scene and post-run verification.
    scene=grove_plot(x,z;stock,reverse_order)
    pupil=deepcopy(memory)
    run=grove_run!(pupil,scene;on_photo)
    target=reverse_order ? 2 : 1
    distance=grove_norm(scene.world.positions[PUPIL].-(x,z))
    actions=[row.act for row in run.trace]
    (;x,z,stock,actions,first_nuts=first(run.trace).nuts,
        initial_range=hypot(x,z),distance,match=run.picked==target,
        inventory=run.inventory,remaining=scene.stock[target],run)
end

function grove_checks(;photos=nothing)
    println((;actor=PUPIL,teacher=MENTOR,configured_acorn_lesson=true,daylight=true,
        backend="CPU RGB-D",optics=GROVE_OPTICS,rules=GROVE_MATCH,plots=GROVE_PLOTS,
        choice="LW ranked",fixed=(:demonstration,:lesson_poses,:test_placement),
        reach=GROVE_REACH,stride=GROVE_STRIDE))
    blank=LW.mb_map_state(PUPIL)
    setup=configured_acorn_lesson(;enabled=true)
    memory=deepcopy(blank)
    capture=photos===nothing ? nothing : (key,photo)->(photos[string(key)]=collect(eachrow(photo.image.rgb)))
    lesson=grove_lesson!(memory,setup;on_photo=capture)
    demonstrated=deepcopy(memory)
    @testset "Witnessed gathering needs the point, ground, reach and result" begin
        @test configured_acorn_lesson()===nothing
        @test grove_lesson!(blank,nothing)===nothing
        @test first(lesson.frames).stems==2 && first(lesson.frames).fruits==0
        @test all(r->r.attending,lesson.frames)
        @test lesson.frames[2].fruits>0 && lesson.frames[3].reaching && last(lesson.frames).held
        @test lesson.teacher_count==1 && lesson.scene.stock==[1,0]
        @test isempty(lesson.scene.foods.inventory[PUPIL])
        relation=grove_relation(demonstrated)
        @test relation["demonstrations"]==1 && relation["self_successes"]==0
        @test keys(relation["tree_example"])==(:diameter,:color)
        for hide in setup.sequence
            partial=deepcopy(blank)
            masked=grove_lesson!(partial,setup;hide)
            @test masked.teacher_count==1
            @test grove_relation(partial)===nothing
            @test grove_probe(partial,first(GROVE_PLOTS)...).actions==["defer"]
        end
    end
    practice=grove_run!(memory,lesson.scene)
    @testset "Same tree, one remaining portion" begin
        @test practice.picked==1 && practice.stock==[0,0]
        @test practice.inventory==[ACORN_PRESET]
        @test grove_relation(memory)["self_successes"]==1
        @test practice.trial["status"]=="achieved"
        @test last(memory["acquisition"]["trials"])["evidence"]=="picked_up"
        @test grove_attempt!(lesson.scene,PUPIL,0.)===nothing
        @test lesson.scene.world.inventory[PUPIL]==1
    end
    checks=NamedTuple[]
    @testset "Independent mirrored transfer, no teacher or site labels" begin
        for (absx,z) in GROVE_PLOTS, sign_x in (-1,1)
            x=sign_x*absx
            untrained=grove_probe(blank,x,z)
            witness=grove_probe(demonstrated,x,z)
            fed=grove_probe(memory,x,z)
            depleted=grove_probe(memory,x,z;stock=0)
            swapped=grove_probe(memory,x,z;reverse_order=true)
            @test untrained.actions==["defer"] && untrained.remaining==1
            @test witness.match && fed.match && swapped.match
            @test fed.run.trace==swapped.run.trace
            @test first(fed.run.trace)==first(depleted.run.trace)
            @test first(fed.run.trace).stems==2 && fed.first_nuts==0
            @test fed.run.trial["id"]!=practice.trial["id"]
            @test fed.run.trial["status"]=="achieved" && fed.remaining==0
            @test fed.inventory==[ACORN_PRESET] && fed.distance<=GROVE_REACH
            @test first(fed.actions)=="walk" && fed.actions[end-1:end]==["look_down","pickup"]
            @test last(fed.run.trace).focused && last(fed.run.trace).nuts>0
            @test first(depleted.actions)=="walk" && "look_down" in depleted.actions
            @test !("pickup" in depleted.actions) && isempty(depleted.inventory)
            @test depleted.run.trial["inspection"]["H"]>0
            @test depleted.run.trial["status"]=="interrupted"
            push!(checks,(;x,z,fed.initial_range,fed.distance,walks=count(==("walk"),fed.actions),
                start=first(fed.run.trace).nuts,foot=last(fed.run.trace).nuts,
                untrained=only(untrained.actions),witness=witness.match,practice=fed.match,
                reordered=swapped.match,empty=last(depleted.actions),
                missing_H=depleted.run.trial["inspection"]["H"]))
        end
    end
    # Identical test images and equal distances. Change only the visible
    # bark in the lesson to distinguish transfer from a fixed tree preference.
    color_transfer=NamedTuple[]
    @testset "Changing only the teaching example reverses the choice" begin
        for (bark,expected) in ((0x754632,1),(0x633b22,2))
            learner=deepcopy(blank)
            grove_lesson!(learner,setup;bark)
            plot=grove_scene([grove_tree((-2.,5.);stock=1,bark=0x794b34),
                              grove_tree((2.,5.);stock=1,bark=0x613a22)],(0.,0.))
            run=grove_run!(learner,plot)
            @test first(run.trace).nuts==0 && first(run.trace).stems==2
            @test run.picked==expected
            @test sum(run.stock)==1 && run.inventory==[ACORN_PRESET]
            push!(color_transfer,(;bark,picked=run.picked,start_scores=first(run.trace).scores))
        end
    end
    @testset "Do not infer fruit from a tree or from missing image data" begin
        scene=grove_plot(first(GROVE_PLOTS)...)
        shot=grove_photo(GROVE_MESH,grove_balls(scene),(0.,0.),0.)
        blind=grove_read(merge(shot,(image=(rgb=shot.image.rgb,depth=zero(shot.image.depth)),)))
        @test isempty(blind.stems) && isempty(blind.fruits)
        episode=LW.D("inspection"=>LW.forecast_difference_state(),"look_expected"=>.5)
        @test !grove_inspect!(episode,lesson.indicated,blind,1)
        @test episode["inspection"]["H"]==0
        floor=merge(blind,(floor_pixels=GROVE_OPTICS.min_pixels,))
        @test grove_inspect!(episode,lesson.indicated,floor,2)
        @test !grove_inspect!(episode,lesson.indicated,floor,2)
        @test episode["inspection"]["H"]==.5
        @test grove_grasp!(scene,PUPIL,0.,(point=first(GROVE_PLOTS),))===nothing
        @test scene.stock==[1,0]
    end
    for row in checks
        println(row)
    end
    sample=grove_probe(memory,first(GROVE_PLOTS)...;on_photo=capture)
    (;teacher=lesson.frames,practice=[t.act for t in practice.trace],checks,color_transfer,
        sample=sample.run.trace)
end

if abspath(PROGRAM_FILE)==@__FILE__
    photos=isempty(ARGS) ? nothing : Dict{String,Any}()
    report=grove_checks(;photos)
    if !isempty(ARGS)
        path=only(ARGS)
        images=path*".rgb.json"
        (ispath(path) || ispath(images)) && error("use a fresh report path")
        write(images,JSON3.write(photos))
        open(path,"w") do io
            JSON3.pretty(io,report)
            println(io)
        end
    end
end
