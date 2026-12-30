# A local child action for the same walk_segment. No scene queries here.
include("continuity.jl")

# Among columns of this connected patch in the body corridor, only a column
# touching the bottom can supply evidence of loss through the lower frame.
# Reproject those samples with the same gaze. This is a proxy for uncertainty,
# not an observed frequency of accidents or a reconstruction of hidden pixels.
function lower_frame_loss(frame,patch,backstep)
    (;eye,radius,lower,bottomDegrees)=frame
    band=patch.shape.height-lower
    band>0 || return nothing
    slope=tand(bottomDegrees)
    columns=Set{Int}()
    clipped=0
    present=projected=0.
    for (col,row,x,_,z) in patch.cluster
        abs(x)<=radius || continue
        push!(columns,Int(col))
        row==frame.height-1 || continue
        clipped+=1
        cut=eye.y-(z-eye.forward)*slope-lower
        present+=clamp(cut/band,0.,1.)
        projected+=clamp((cut-backstep*slope)/band,0.,1.)
    end
    isempty(columns) && return nothing
    n=length(columns)
    (;columns=n,clipped,now=present/n,back=projected/n)
end

# A mistaken footprint can cost a fresh attempt at the remaining segment.
# This replaces the within-maneuver shortfall on that branch. Never charge
# both for the same missed progress, or give a bonus just for observing.
function passage_risk(route,uncertainty,retry,at_us)
    costs=(energy=route.total_energy,time=TEST.seconds_price*route.seconds)
    branches=(OutcomeBranch(:interpretable,1-uncertainty;losses=(short=route.progress_loss,)),
              OutcomeBranch(:misread,uncertainty;losses=(retry=retry,)))
    prediction=OutcomeForecast("B",at_us,TEST.horizon,:walk_equivalent,branches;costs)
    estimate=outcome_value(prediction)
    (;key=route.key,score=estimate.net,loss=estimate.loss)
end

function recheck_plan(frame,goal,rear,rules,config,at_us)
    (;backstep,enabled,retry_scale)=config
    0<goal<=frame.reach && backstep>0 && retry_scale>=0 || throw(ArgumentError("passage scope"))
    patch=observe_barrier(frame.pixels,frame.radius,goal;with_pixels=true)
    patch===nothing && return nothing
    obstacle=patch.shape
    pad=frame.radius+TEST.margin
    0<obstacle.near-pad<obstacle.far+pad<goal || return nothing
    cut=lower_frame_loss(frame,patch,backstep)
    cut===nothing && return nothing
    retry=goal*(1+TEST.seconds_price)*retry_scale
    transition=(key,points)->passage_transition(rules,rules.walk,key,points)
    routes=passage_estimates(obstacle,frame.radius;goal,transition,at_us)
    options=[passage_risk(r,cut.now,retry,at_us) for r in routes]
    groups=[r.span>0 ? :over : :around for r in routes]
    retreat=nothing
    if enabled && rear isa Real && !(rear isa Bool) && isfinite(rear) && rear>=backstep &&
            goal+backstep<=frame.reach && cut.back<cut.now
        # Translate only what is visible now. The destination stays put.
        # The extra forward step is already included in the longer paths.
        shifted=merge(obstacle,(near=obstacle.near+backstep,far=obstacle.far+backstep,
                                front=obstacle.front+backstep))
        follow=passage_estimates(shifted,frame.radius;goal=goal+backstep,transition,at_us)
        next_retry=(goal+backstep)*(1+TEST.seconds_price)*retry_scale
        prospects=[passage_risk(r,cut.back,next_retry,at_us) for r in follow]
        best=argmax(p->p.score,prospects)
        # Walk -> reverse -> walk, with no extra reward for the child action.
        reversal=rules.weight*turn_effort([(0.,0.),(0.,-backstep)],rules.walk,rules.walk)
        seconds=backstep/rules.walk
        cost=backstep+seconds*TEST.seconds_price+reversal
        retreat=(;backstep,seconds,reversal,cost,best)
        push!(options,(key="recheck",score=best.score-cost,loss=best.loss))
        push!(groups,:inspect)
    end
    (;goal,rear,obstacle,cut,retry,routes,options,groups,retreat)
end

function draw_passage!(loop,plan,source)
    choice=passage_choices(loop,plan.options,plan.groups)
    selected=choose_method!(loop,choice.candidates,source)
    resolve_method!(loop,source,nothing,nothing;creditable=false)
    selected["method"]
end

# Only the selected branch has access to another observation. A failed
# inspection cannot complete the parent goal or reuse the earlier footprint.
function try_passage!(observe_again,loop,plan,rules,config,at_us)
    first_choice=draw_passage!(loop,plan,at_us)
    first_choice=="recheck" || return (;first_choice,follow=nothing,next_choice=nothing)
    (;backstep,seconds)=plan.retreat
    next_us=at_us+round(Int,seconds*1_000_000)
    observation=observe_again(backstep)
    follow=observation===nothing ? nothing :
        recheck_plan(observation,plan.goal+backstep,plan.rear-backstep,rules,config,next_us)
    next_choice=follow===nothing ? nothing : draw_passage!(loop,follow,next_us)
    (;first_choice,follow,next_choice)
end
