include("tree_scene_plot.jl")

# These three runs see the same scene. Each asks for images independently.
# Keep the old exposure choice in the middle arm to isolate the effect of
# spatial recall from the effect of rechecking two disagreeing hypotheses.
recheck_conflict(reference,reading)=scene_comparison(reference,reading;recheck=true)

function audit_tree(trial,slot,yaw,present)
    (;attention,plans)=trial
    status=score_row(plans,slot,yaw)
    outcome=present || status==:defer ? status : status==:correct ? :replacement : :neighbour
    before=only(attention.before)
    after=only(attention.after)
    context=get(after,:context,nothing)
    (;outcome,attention.inspected,before=before.status,after=after.status,
        angle=isempty(plans) ? nothing : only(plans)["cue_angle"],
        links=context===nothing ? 0 : context.links,
        support=context===nothing ? 0. : context.support)
end

function scene_matrix()
    rows=NamedTuple[]
    for index in 1:TREE_PLOT.count
        group=collect(1:3).+3*((index-1)÷3)
        prior=home_example(index).memory
        for shift in 0:2
            original=circshift(group,shift)
            slot=findfirst(==(index),original)
            lesson=scene_lesson(original,slot)
            memory=lesson.memory
            ref=only(recall_landmarks(memory,"home"))
            @test length(ref.scene.layout.centers)==5
            # Parts of the roof can be occluded. Verify independent
            # objects, not a constant number of visible materials.
            @test haskey(ref.scene.anchors,SCENE_ROCK.color)
            @test haskey(ref.scene.anchors,first(SCENE_HOUSE.faces).color)
            @test ref.profile!==nothing
            @test memory["observations"]==1
            for yaw in GROVE_ROW.yaw, condition in (:present,:replaced,:removed)
                order=copy(original)
                condition==:replaced && (order[slot]+=TREE_PLOT.count)
                condition==:removed && (order[slot]=0)
                parts=push!(tree_row_parts(order),SCENE_ROCK)
                shape=scene_trial(memory,parts,yaw;compare=landmark_comparison)
                paired=scene_trial(memory,parts,yaw)
                combined=scene_trial(memory,parts,yaw;compare=recheck_conflict)
                @test shape.attention.inspected==paired.attention.inspected
                @test isequal(shape.attention.current.trees,paired.attention.current.trees)
                @test combined.attention.current.hearth===nothing
                @test length(combined.attention.current.trees)==(condition==:removed ? 2 : 3)
                # Independent single-tree lesson and original bare background.
                # Audit how much changing the lesson and backdrop matters.
                control=trial(prior,parts[1:end-1],yaw)
                baseline=score_row(control.plans,slot,yaw)
                @test baseline==score_row(shape.plans,slot,yaw)
                @test control.decision.inspected==shape.attention.inspected
                audit(r)=audit_tree(r,slot,yaw,condition==:present)
                push!(rows,(;index,order,slot,yaw,condition,baseline,original_focus=control.decision.inspected,
                    shape=audit(shape),paired=audit(paired),combined=audit(combined)))
            end
        end
    end
    rows
end

function scene_totals(rows)
    function condition_totals(condition)
        cases=filter(r->r.condition==condition,rows)
        function counts(key)
            outcomes=[getproperty(r,key) for r in cases]
            n(status)=count(o->o.outcome==status,outcomes)
            (;correct=n(:correct),wrong=n(:wrong),replacement=n(:replacement),neighbour=n(:neighbour),
                defer=n(:defer),inspected=count(o->o.inspected,outcomes),
                with_support=count(o->o.support>0,outcomes),
                extra_looks=count(r->!r.shape.inspected && getproperty(r,key).inspected,cases),
                withheld=count(r->r.shape.outcome!=:defer && getproperty(r,key).outcome==:defer,cases),
                added=count(r->r.shape.outcome==:defer && getproperty(r,key).outcome!=:defer,cases))
        end
        function same(r)
            old=r.baseline
            new=r.shape.outcome
            r.original_focus==r.shape.inspected && (condition==:present ? old==new :
                old==:correct ? new==:replacement : old==:wrong ? new==:neighbour : new==:defer)
        end
        (;cases=length(cases),same_control=count(same,cases),shape=counts(:shape),paired=counts(:paired),
            combined=counts(:combined))
    end
    (;present=condition_totals(:present),replaced=condition_totals(:replaced),removed=condition_totals(:removed))
end

@testset "Relative pose, repeated material and missing context" begin
    order=[21,19,20]
    lesson=scene_lesson(order,3)
    memory=lesson.memory
    ref=only(recall_landmarks(memory,"home"))
    @test isempty(recall_landmarks(memory,"food"))
    parts=push!(tree_row_parts(order),SCENE_ROCK)
    width=last(GroveEye.WIDTHS)
    reading=tree_scene(scene_picture(parts,width,6.))
    association=scene_comparison(ref,reading)
    @test association.status==:distinct
    @test association.context.links==10 # five separate objects
    @test reading.trees[association.index].bearing>0
    # The same geometry with the observation list in reverse order.
    flipped=merge(reading,(trees=reverse(reading.trees),groups=reverse(reading.groups)))
    again=scene_comparison(ref,flipped)
    @test again.index!=association.index
    @test flipped.trees[again.index]==reading.trees[association.index]
    @test again.confidence≈association.confidence
    # Removing one other tree weakens the support from the same rock
    # and house. Shape evidence alone remains the fallback without them.
    fewer=tree_scene(scene_picture(push!(tree_row_parts((0,19,20)),SCENE_ROCK),width,6.))
    reduced=tree_scene_support(ref.scene,fewer)
    @test reduced.links==6
    @test 0<reduced.support<association.context.support
    for plain in (tree_scene(row_picture(parts,width,6.)),
                  tree_scene(scene_picture(parts[1:end-1],width,6.)),
                  tree_scene(row_picture(parts[1:end-1],width,6.)))
        @test tree_scene_support(ref.scene,plain)===nothing
        @test scene_comparison(ref,plain)==(;landmark_comparison(ref,plain)...,context=nothing)
    end
    @test isempty(scene_trial(memory,[SCENE_ROCK],6.).plans)
    @test scene_trial(memory,parts,6.).plans==scene_trial(memory,reverse(parts),6.).plans
    @test memory["observations"]==1
end

# Re-render only after all decisions. The lesson does not see a later
# removal or substitution. Keep the actual resolution used for scoring.
function scene_examples(rows)
    examples=filter(r->r.index==20 && r.yaw==6 && (r.slot==3 ||
        (r.slot==2 && r.condition==:replaced)),rows)
    map(examples) do r
        known=copy(r.order)
        known[r.slot]=r.index
        lesson=scene_lesson(known,r.slot)
        width=r.paired.inspected ? last(GroveEye.WIDTHS) : first(GroveEye.WIDTHS)
        current=scene_picture(push!(tree_row_parts(r.order),SCENE_ROCK),width,r.yaw)
        (;r,lesson=vec(lesson.photo.image.rgb),current=vec(current.image.rgb))
    end
end

@testset "Tree, neighbours and the home direction" begin
    rows=scene_matrix()
    summary=scene_totals(rows)
    for trials in values(summary)
        @test trials.cases==trials.same_control==144
        @test trials.shape.inspected==trials.paired.inspected
        for arm in (trials.shape,trials.paired,trials.combined)
            @test arm.correct+arm.wrong+arm.replacement+arm.neighbour+arm.defer==trials.cases
        end
    end
    @test summary.present.paired.correct>summary.present.shape.correct
    @test summary.present.paired.wrong<summary.present.shape.wrong
    @test summary.replaced.paired.defer>summary.replaced.shape.defer
    @test summary.removed.paired.defer==summary.removed.cases
    println(JSON3.write(summary))
    if !isempty(ARGS)
        dir=only(ARGS)
        ispath(dir) && error("choose a new output directory")
        mkpath(dir)
        JSON3.write(joinpath(dir,"summary.json"),summary)
        JSON3.write(joinpath(dir,"details.json"),rows)
        JSON3.write(joinpath(dir,"examples.json"),scene_examples(rows))
    end
end
