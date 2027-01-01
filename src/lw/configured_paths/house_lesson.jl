# 暫定固定: scene.house_lesson_actors=[] が既定。壁付き局所村で
# house_entry_focus が有効な本人だけ、本試行の前に日中の自宅見学を行う。
# 同じ帰宅場面を比較するため、教官が世界の玄関側を使って集合位置を用意し、
# 案内・室内休息・退出・振り返り・単独練習の順を指定する。自宅と保管の
# 帰属は教示。通行と入口の方向は本人の観測・行動結果による。
# mb_map.house_lesson に経過、house_entry_memory に本人の経験を記録。
# 将来は生活時間内の教え合いと、自分で選ぶ再確認に置き換える。

function configured_house_lesson_roster(spec,enabled)
    actors=get(spec,:house_lesson_actors,())
    check((actors isa Tuple || actors isa AbstractVector) && allunique(actors) &&
        (isempty(actors) || (enabled && all(a->a in IDS,actors))),"house_lesson_requires_unique_village_residents")
    actors
end

function configured_house_lesson!(learner,house,world,ground,objects,high,day_us;illumination=1.)
    actor=learner["actor"]
    check(actor==house.owner==house.storage_owner,"house_lesson_requires_own_house")
    # An interrupted visit may be repeated. Never replace a completed
    # learner's observations or later mismatch by running setup again.
    haskey(learner,"house_entry_memory") && return false
    # Only the instructor places the class. Never pass the authored entrance
    # or the teacher's position through to the independent practice planner.
    home=(;house.id,house.x,house.z,house.radius)
    center=(home.x,home.z)
    stride=RDLBody.BODY_ACTION.walk_distance
    nominal=home.radius+RHO_DEFAULT_CLEARANCE-HUMAN_COLLISION_RADIUS
    outside=nominal
    staging(distance)=center.+(house.entrance.-center).*(distance/home.radius)
    # 暫定固定（上記の自宅研修のみ）。教官の集合場所から玄関までに
    # 木などがあるとき、身体の通れる手前の地点を歩幅単位で探す。
    # 退出して一歩先で振り返る余地は残す。玄関自体が塞がれた場合は
    # 従来位置での失敗を残し、壁の内側から始めたり経路を教えたりしない。
    for distance in nominal:-stride:(home.radius+stride)
        if movement_clear(world,staging(distance),house.entrance,ground)
            outside=distance
            break
        end
    end
    start=staging(outside)
    teacher=D("actor"=>"teacher_robot","position"=>start,"internal_actor"=>actor,"world"=>world)
    w=(positions=copy(world.positions),bodies=copy(world.bodies),inventory=world.inventory,
        obstacles=world.obstacles,seconds=0)
    w.positions[actor]=start
    lesson=learner["house_lesson"]=D("teacher"=>teacher["actor"],"status"=>"started",
        "guided"=>0,"exit"=>0,"practice"=>0,"observations"=>Any[])
    stop(reason)=(lesson["status"]=reason; false)
    movement_clear(w,start,start,ground) || return stop("outside_blocked")
    outside!=nominal && (lesson["adjusted_start_distance"]=outside)
    arrival=home.radius*HOUSE_IDLE_RULES.arrival_fraction
    function advance!(stage,heading,span)
        p=w.positions[actor]
        unit=sincosd(heading)
        drag=ground(p.+(span/2).*unit)
        body,status,travel,_=step(w.bodies[actor],"walk",w.inventory[actor],drag,true)
        status=="performed" && travel>0 || return false
        q=p.+min(travel,span).*unit
        movement_clear(w,p,q,ground) || return false
        w.positions[actor]=q
        w.bodies[actor]=body
        lesson[stage]+=1
        true
    end
    context=(world=w,actor=actor,ground=ground,resistance=ground,objects=objects,
        window=nothing,source="house_lesson:guide:"*actor,illumination=illumination,lighting=nothing)
    # Record a sighting, not a successful entry. Credit follows passage only.
    function observe(depth_view,opening,target,yaw,stage)
        opening===nothing && return nothing
        trace=configured_entry_trace(depth_view,opening,target,yaw)
        trace===nothing && return nothing
        push!(lesson["observations"],(;stage,distance=target["distance"],opening.lo,opening.hi,trace))
        trace
    end
    heading=atand((center.-start)...)
    target=D("distance"=>outside,"forward"=>outside,"right"=>0.)
    focus=configured_house_focus(context,target,home.radius,start,heading)
    focus.choice===nothing && return stop("no_opening")
    guided=observe(focus.view,focus.choice.candidate,target,heading,"guided")
    guided===nothing && return stop("partial_opening")
    # A projected demonstration, one stride ahead. The learner only gets
    # the quantized visual bearing of the teacher, not the waypoint.
    outward=Tuple{Float64,Float64}[]
    for tick in 1:ceil(Int,outside/stride)
        before=w.positions[actor]
        next=center.+max(0.,1-tick*stride/outside).*(start.-center)
        movement_clear(w,teacher["position"],next,ground) || return stop("guided_blocked")
        teacher["position"]=next
        sight=social_sight(configured_teacher_projection(teacher,w),actor,heading,
            lesson["guided"]*1_000_000;visual_obstacles=high,illumination,peer_ids=(teacher["actor"],))
        isempty(sight["peers"]) && return stop("teacher_not_visible")
        turn=only(sight["peers"])["angle"]
        if tick==1 && !(focus.choice.candidate.lo<=turn<=focus.choice.candidate.hi)
            return stop("guide_outside_observed_opening")
        end
        heading+=turn
        advance!("guided",heading,stride) || return stop("guided_blocked")
        push!(outward,before)
        hypot((center.-w.positions[actor])...)<=arrival && break
    end
    hypot((center.-w.positions[actor])...)<=arrival || return stop("guided_incomplete")
    rested,status,_,_=step(w.bodies[actor],"rest",w.inventory[actor])
    status=="rested" || return stop("rest_failed")
    w.bodies[actor]=rested
    # Named associations are taught. Sleep, safety and the store are not
    # fabricated as events. The trial's actual store access is separate.
    memory=D("house"=>house.id,"owner"=>actor,
        "taught"=>(camp=true,shelter=true,sleep=true,storage_owner=house.storage_owner),
        "rested"=>true,"mouth"=>guided,"passages"=>1,"H"=>0.)
    # A shortened approach may leave no second view of both jambs one
    # stride closer. Retrace it to the observed start, still without a
    # teacher on re-entry. The normal course keeps its separate viewpoint.
    retreat=outside==nominal ? outward[2:end] : outward
    for prior in Iterators.reverse(retreat)
        back=prior.-w.positions[actor]
        heading=atand(back...)
        advance!("exit",heading,hypot(back...)) || return stop("exit_blocked")
    end
    hypot((center.-w.positions[actor])...)>home.radius || return stop("exit_incomplete")
    heading+=180
    solo=merge(context,(source="house_lesson:solo:"*actor,entry_memory=memory))
    state=configured_house_state()
    second=nothing
    # One rehearsal, bounded by the number of steps used on the way out
    # plus the final partial stride. No teacher projection during this leg.
    for tick in 0:lesson["exit"]+1
        p=w.positions[actor]
        rows=map(enumerate(ANGLES)) do (i,angle)
            clear=movement_clear(w,p,p.+sincosd(heading+angle),ground)
            D("cost"=>clear ? 1. : nothing,"clear"=>clear,"ref"=>string(i-1))
        end
        plan=configured_house_plan!(state,home,p,heading,tick*1_000_000,day_us,rows;
            eligible=true,entry_context=solo)
        plan===nothing && return stop("practice_blocked")
        if plan["action"]=="rest"
            second===nothing && return stop("practice_unconfirmed")
            memory["mouth"]=(dx=(guided.dx+second.dx)/2,dz=(guided.dz+second.dz)/2)
            memory["passages"]+=1
            learner["house_entry_memory"]=memory
            lesson["status"]="complete"
            return true
        end
        goal=plan["house_target"]
        if tick==0
            second=observe(plan["entry_view"],plan["entry_focus"].opening,goal,heading,"solo")
            second===nothing && return stop("practice_unseen")
        end
        if !haskey(plan,"approach_angle") && goal["distance"]<=HOUSE_IDLE_RULES.direct_range
            configured_house_approach!(plan,goal,home,w,actor,heading,ground,true)
        end
        heading+=get(plan,"approach_angle",ANGLES[plan["direction"]+1])
        advance!("practice",heading,get(plan,"approach_span",stride)) || return stop("practice_blocked")
    end
    stop("practice_incomplete")
end
