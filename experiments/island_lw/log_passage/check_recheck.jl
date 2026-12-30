using Test
include("recheck.jl")
include("checks.jl")

function read_view(folder,name)
    frame=JSON3.read(read(joinpath(folder,name*".json"),String))
    @assert frame.scene.actor=="B" && frame.scene.trial=="return" && frame.scene.sec==7
    @assert frame.width==128 && frame.height==64
    merge((;frame...),(pixels=NTuple{5,Float64}[Tuple(p) for p in frame.pixels],))
end

new_walk(seed)=BasicLoop("walk_segment";probabilistic=true,seed)
function distribution(plan)
    loop=new_walk(TEST.seed)
    choice=passage_choices(loop,plan.options,plan.groups)
    @assert method_distribution(loop,choice.candidates)≈choice.probs
    choice.probs
end

# Only the audit knows the world geometry. Transform the actual post-step
# proposal back to B7, including the initial backward leg.
function audit_view(plan,radius,backstep)
    checks=map(plan.routes[4:5]) do route
        path=[(x,z-backstep) for (x,z) in route.points]
        backstep>0 && pushfirst!(path,(0.,0.))
        (;route.key,path,clearance(path,radius;sec=7)...)
    end
    (;plan.goal,plan.obstacle,plan.cut,plan.retry,plan.retreat,plan.options,
      probabilities=distribution(plan),checks)
end

function main(folder)
    rules=configured_passage_motion(BODY_ACTION)
    disabled=configured_passage_recheck(rules)
    config=configured_passage_recheck(rules;enabled=true)
    goal=TEST.goal-config.walked
    seed=TEST.seed+7
    at_us=7_000_000
    println("B return 7s | 128x64 | frozen scene, two prior walk steps clear | ",
        "goal from B5, remaining ",goal," | ",config," | ",rules)
    println("no learning | retry loss ×0.5/1/2 | seeds ",seed," onwards | n=",TEST.repetitions)
    frame=read_view(folder,"b7")
    @assert frame.backstep==0
    plan_with(cfg,rear=config.walked)=recheck_plan(frame,goal,rear,rules,cfg,at_us)
    direct=plan_with(disabled)
    plan=plan_with(config)
    first_probs=distribution(plan)
    sensitivity=map((.5,1.,2.)) do factor
        scaled=plan_with(merge(config,(retry_scale=config.retry_scale*factor,)))
        (;factor,probability=distribution(scaled)[end])
    end
    @testset "B7 | before any shifted view" begin
        @test !disabled.enabled && direct.retreat===nothing
        @test direct.options==plan.options[1:5]
        @test first_probs[1:5]./sum(first_probs[1:5])≈distribution(direct)
        @test 0<first_probs[end]<1
        @test plan.cut.now>plan.cut.back>=0
        @test plan.groups[end]===:inspect
        @test plan.retreat.cost≈config.backstep+TEST.seconds_price*plan.retreat.seconds+plan.retreat.reversal
        @test plan.options[end].score≈plan.retreat.best.score-plan.retreat.cost
        @test all(plan_with(config,r).retreat===nothing for r in (nothing,missing,true,0.,NaN))
        @test recheck_plan(frame,goal,config.walked,rules,config,at_us).options==plan.options
        @test recheck_plan(merge(frame,(pixels=empty(frame.pixels),)),goal,
                            config.walked,rules,config,at_us)===nothing
        @test issorted([row.probability for row in sensitivity])
        # At B5 the contour fits. No sixth candidate or change of the old scores.
        earlier=JSON3.read(read(joinpath(@__DIR__,"b5.json"),String))
        clear=recheck_plan(merge((;earlier...),(;frame.bottomDegrees)),TEST.goal,
                           config.walked,rules,config,B5_TIME_US)
        @test clear.cut.now==0 && clear.retreat===nothing
        @test [o.score for o in clear.options]≈[r.score for r in clear.routes]
        @test distribution(clear)≈passage_choices(new_walk(seed),clear.routes).probs
    end

    first_counts=zeros(Int,length(plan.options))
    next_counts=zeros(Int,length(direct.options))
    baseline=draw_passage!(new_walk(seed),direct,at_us)
    first_draw=example=follow=nothing
    shifted=nothing
    reads=0
    for i in 1:TEST.repetitions
        trial_seed=seed+i-1
        loop=new_walk(trial_seed)
        trial=try_passage!(loop,plan,rules,config,at_us) do backstep
            reads+=1
            if shifted===nothing
                shifted=read_view(folder,"b7-back")
                @assert shifted.backstep==backstep
                @assert shifted.eye.y≈frame.eye.y && shifted.eye.forward≈frame.eye.forward
                @assert shifted.eye.right≈frame.eye.right && shifted.bottomDegrees==frame.bottomDegrees
            end
            shifted
        end
        @assert loop.trial===nothing && isempty(loop.credit_path) && loop.H==0
        @assert all(n->n.H==n.reward==0,values(loop.methods))
        first_counts[findfirst(o->o.key==trial.first_choice,plan.options)]+=1
        i==1 && (first_draw=trial.first_choice)
        trial.first_choice=="recheck" || continue
        @assert loop.sequence==2 && trial.next_choice!==nothing
        if follow===nothing
            follow=trial.follow
            example=(;trial_seed,trial.first_choice,trial.next_choice)
        end
        next_counts[findfirst(o->o.key==trial.next_choice,follow.options)]+=1
    end
    before=audit_view(plan,frame.radius,0.)
    after=audit_view(follow,shifted.radius,config.backstep)
    @testset "B7 | actual second observation, same destination" begin
        @test sum(first_counts)==TEST.repetitions
        @test reads==first_counts[end]==sum(next_counts)
        @test maximum(abs.(first_counts./TEST.repetitions.-first_probs))<.04
        @test maximum(abs.(next_counts./reads.-after.probabilities))<.10
        @test after.goal-config.backstep≈before.goal
        @test after.cut.now<before.cut.now && after.retreat===nothing
        @test after.obstacle.depth>before.obstacle.depth
        @test after.obstacle.right-after.obstacle.left>before.obstacle.right-before.obstacle.left
        @test before.checks[1].seat<0<before.checks[2].seat
        @test all(c->c.seat>0 && c.hearth>0,after.checks)
        @test all(c->c.path[end]==(0.,goal),after.checks)
        # An unknown second observation is not authorization to proceed.
        failed_loop=new_walk(example.trial_seed)
        failed=try_passage!(_->nothing,failed_loop,plan,rules,config,at_us)
        @test failed.first_choice=="recheck" && failed.follow===failed.next_choice===nothing
        @test failed_loop.sequence==1 && failed_loop.H==0 && isempty(failed_loop.credit_path)
    end
    output=normpath(joinpath(@__DIR__,"../../../outputs/log-b7"))
    mkpath(output)
    report=(;config,seed,TEST.repetitions,baseline,first_draw,example,first_counts,next_counts,
             without_recheck=distribution(direct),before,after,sensitivity)
    write(joinpath(output,"recheck.json"),JSON3.write(report)*"\n")
    @show baseline first_draw first_counts next_counts example sensitivity
end

main(isempty(ARGS) ? joinpath(@__DIR__,"recheck") : ARGS[1])
