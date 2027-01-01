using Test, JSON3
include("../../../src/lw/LW.jl")
include("tree_plot.jl")
include("tree_landmarks.jl")

# Comparison plot, not a daily controller. Only the audit knows the planted
# order. Use the same daylight exposure for all trees and both resolutions.
const GROVE_ROW=(angles=(-28.,0.,28.), yaw=(-6.,6.), hearth=(-1.6,.45,2.8,.26,0xff7819),
    actor=first(LW.IDS), now=1_000_000)
const GROVE_OPEN=LW.D("energy"=>LW.D("rows"=>[
    LW.D("ref"=>string(i-1),"cost"=>1.) for i in eachindex(LW.ANGLES)]))

function row_picture(parts,width,yaw)
    hfov=GroveEye.PANEL.hfov
    down=TREE_PLOT.down
    image=GroveCam.capture(TREE_FLAT,(0.,0.),yaw,parts;width,hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    (;image,down,hfov)
end

function home_example(i;fire=true)
    memory=LW.mb_map_state(GROVE_ROW.actor)
    memory["navigation_mode"]="goal_cues"
    plant=GroveEye.plant_parts(merge(tree_site(i),(z=TREE_PLOT.distance,)))
    fire && push!(plant.bare,GroveCam.Ball(GROVE_ROW.hearth...))
    photo=row_picture(plant.bare,last(GroveEye.WIDTHS),0.)
    remember_landmark!(memory,photo,0)
    (;memory,photo)
end

function tree_row_parts(order;same_side=false)
    parts=GroveCam.Ball[]
    for (index,angle) in zip(order,GROVE_ROW.angles)
        x,z=(TREE_PLOT.distance+TREE_PLOT.backstep).*sincosd(angle)
        if same_side
            # Rotate each specimen in place so the viewer sees the side
            # recorded near the fire, even at the left and right of the row.
            sn,cs=sincosd(angle)
            for b in GroveEye.plant_parts(tree_site(index)).bare
                push!(parts,GroveCam.Ball(x+cs*b.x+sn*b.z,b.y,z+cs*b.z-sn*b.x,b.radius,b.color))
            end
        else
            append!(parts,GroveEye.plant_parts(merge(tree_site(index),(;x,z))).bare)
        end
    end
    parts
end

function projection(memory,attention,goal="home";move=GROVE_OPEN)
    copy_map=deepcopy(memory)
    rows=landmark_options!(copy_map,goal,attention,move,GROVE_ROW.now)
    @test copy_map["observations"]==memory["observations"]+1
    [r for r in rows if haskey(r,"mb_goal_cue")]
end

function trial(memory,parts,yaw;goal="home",cost=LANDMARK_LOOK.cost,move=GROVE_OPEN)
    log=Int[]
    function expose(width)
        push!(log,width)
        row_picture(parts,width,yaw)
    end
    decision=attend_landmarks(expose,memory,goal,move,GROVE_ROW.now;cost)
    plans=projection(memory,decision,goal;move)
    @test log==(decision.inspected ? collect(GroveEye.WIDTHS) : [first(GroveEye.WIDTHS)])
    (;decision,plans,log)
end

# The always-fine and coarse-only controls run independently. No control
# image exists while the adaptive observer decides whether to focus.
function fixed_view(memory,parts,yaw,width)
    refs=recall_landmarks(memory,"home")
    current=grove_landmarks(row_picture(parts,width,yaw))
    after=[landmark_comparison(r,current) for r in refs]
    projection(memory,(;actor=memory["actor"],goal="home",now=GROVE_ROW.now,refs,current,after))
end

function score_row(rows,target,yaw)
    isempty(rows) && return :defer
    angle=only(rows)["steering_angle"]+yaw
    # Used only after projection, never as a cue or an input to attention.
    abs(angle-GROVE_ROW.angles[target])<minimum(diff(collect(GROVE_ROW.angles)))/2 ? :correct : :wrong
end

function row_comparison(;same_side=false)
    results=NamedTuple[]
    for index in 1:TREE_PLOT.count
        example=home_example(index)
        memory=example.memory
        @test length(recall_landmarks(memory,"home"))==1
        group=collect(1:3).+3*((index-1)÷3)
        for shift in 0:2, yaw in GROVE_ROW.yaw
            order=circshift(group,shift)
            parts=tree_row_parts(order;same_side)
            adaptive=trial(memory,parts,yaw)
            choice=adaptive.decision
            low,high=GroveEye.WIDTHS
            coarse=fixed_view(memory,parts,yaw,low)
            fine=fixed_view(memory,parts,yaw,high)
            @test adaptive.plans==(choice.inspected ? fine : coarse)
            @test length(choice.current.trees)==3
            @test choice.current.hearth===nothing
            target=findfirst(==(index),order)
            score(rows)=score_row(rows,target,yaw)
            push!(results,(;index,order,yaw,coarse=score(coarse),adaptive=score(adaptive.plans),
                fine=score(fine),choice.inspected,choice.benefit,before=only(choice.before).status,
                after=only(choice.after).status,angle=isempty(adaptive.plans) ? nothing : only(adaptive.plans)["cue_angle"],
                gain=isempty(adaptive.plans) ? nothing : only(adaptive.plans)["mb_goal_cue"]["gain"]))
        end
    end
    results
end

function row_summary(results)
    function counts(key)
        Dict(k=>count(r->getproperty(r,key)==k,results) for k in (:correct,:wrong,:defer))
    end
    (;cases=length(results),coarse=counts(:coarse),adaptive=counts(:adaptive),fine=counts(:fine),
        inspected=count(r->r.inspected,results),
        resolved=count(r->r.inspected && r.adaptive==:correct,results),
        mistaken=count(r->r.inspected && r.adaptive==:wrong,results))
end

@testset "Current evidence, purpose, cost and feasible approach" begin
    example=home_example(20)
    memory=example.memory
    parts=tree_row_parts((20,21,19))
    decision=trial(memory,parts,6.)
    @test decision.decision.inspected
    @test only(decision.decision.before).status==:ambiguous
    @test only(decision.decision.after).status==:distinct
    approach=only(decision.plans)
    @test approach["action"]=="walk"
    @test approach["priority"]≈LW.SEARCH_ACTION_BASE.walk+approach["mb_goal_cue"]["gain"]
    @test approach["mb_goal_cue"]["node"]==only(keys(memory["nodes"]))
    @test approach["cue_angle"]<0
    @test trial(memory,reverse(parts),6.).plans==decision.plans
    @test !trial(memory,tree_row_parts((19,20,21)),-6.).decision.inspected
    @test_throws ArgumentError projection(memory,decision.decision,"food")
    @test_throws ArgumentError projection(LW.mb_map_state(last(LW.IDS)),decision.decision)
    @test_throws ArgumentError landmark_options!(memory,"home",decision.decision,GROVE_OPEN,GROVE_ROW.now+1)
    blocked=LW.D("energy"=>LW.D("rows"=>Any[]))
    @test isempty(projection(memory,decision.decision;move=blocked))
    for skip in (trial(memory,parts,6.;cost=1.),trial(memory,parts,6.;goal="food"),
                 trial(memory,parts,6.;move=blocked),trial(memory,GroveCam.Ball[],6.),
                 trial(home_example(20;fire=false).memory,parts,6.))
        @test skip.log==[first(GroveEye.WIDTHS)]
        @test isempty(skip.plans)
    end
    unresolved=trial(memory,tree_row_parts((21,19,20)),6.)
    @test unresolved.decision.inspected && isempty(unresolved.plans)
    @test only(unresolved.decision.after).status==:ambiguous
    @test memory["observations"]==1
end

function missing_target()
    results=NamedTuple[]
    for index in 1:TREE_PLOT.count
        memory=home_example(index).memory
        # Replace just the learned specimen, preserving the two distractors.
        group=collect(1:3).+3*((index-1)÷3)
        group[findfirst(==(index),group)]=index+TREE_PLOT.count
        for shift in 0:2, yaw in GROVE_ROW.yaw
            order=circshift(group,shift)
            parts=tree_row_parts(order)
            attempt=trial(memory,parts,yaw)
            low,high=GroveEye.WIDTHS
            coarse=fixed_view(memory,parts,yaw,low)
            fine=fixed_view(memory,parts,yaw,high)
            @test attempt.plans==(attempt.decision.inspected ? fine : coarse)
            push!(results,(;index,order,yaw,attempt.decision.inspected,
                false_link=!isempty(attempt.plans),coarse=!isempty(coarse),fine=!isempty(fine)))
        end
    end
    results
end

function row_examples(results,index)
    refs=home_example(index)
    pixels(photo)=vec(photo.image.rgb)
    examples=map(filter(r->r.index==index,results)) do r
        parts=tree_row_parts(r.order)
        lo=pixels(row_picture(parts,first(GroveEye.WIDTHS),r.yaw))
        hi=r.inspected ? pixels(row_picture(parts,last(GroveEye.WIDTHS),r.yaw)) : nothing
        (;r,lo,hi)
    end
    (;reference=pixels(refs.photo),examples,angles=GROVE_ROW.angles,hfov=GroveEye.PANEL.hfov)
end

function run_rows()
    results=row_comparison()
    control=row_comparison(same_side=true)
    for cases in (results,control)
        @test 0<count(r->r.inspected,cases)<length(cases)
        @test all(r->!r.inspected || r.before==:ambiguous,cases)
        @test any(r->r.inspected && r.adaptive==:correct,cases)
    end
    missing=missing_target()
    absent=(;cases=length(missing),inspected=count(r->r.inspected,missing),
        false_links=count(r->r.false_link,missing),coarse=count(r->r.coarse,missing),fine=count(r->r.fine,missing),
        after_inspection=count(r->r.inspected && r.false_link,missing))
    summary=(;ordinary=row_summary(results),same_side=row_summary(control),absent)
    println(JSON3.write(summary))
    if !isempty(ARGS)
        dir=only(ARGS)
        ispath(dir) && error("choose a new output directory")
        mkpath(dir)
        JSON3.write(joinpath(dir,"summary.json"),summary)
        JSON3.write(joinpath(dir,"details.json"),results)
        JSON3.write(joinpath(dir,"same_side.json"),control)
        JSON3.write(joinpath(dir,"missing.json"),missing)
        JSON3.write(joinpath(dir,"examples.json"),row_examples(results,20))
    end
end
@testset "Simultaneous landmarks and a home cue" run_rows()
