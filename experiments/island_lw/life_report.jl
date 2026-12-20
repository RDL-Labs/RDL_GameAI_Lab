# Reopen a trusted combined archive separately from the measured run.
include("life_391.jl")

function life_course_report(state,a,observation,mb)
    # Transition timestamps describe [start, next). Validate reconstructed
    # durations against the actual tick counters before reporting any totals.
    events=filter(e->get(e,"actor",nothing)==a,state[:events])
    totals=Dict{String,Int}()
    tasting_rest=0
    place_rest=0
    tour_actions=Dict{String,Int}()
    walk_status=Dict{String,Int}()
    first_blocked=nothing
    tour_start=nothing
    for (i,e) in pairs(events)
        sec=e["us"]÷1_000_000
        stop=i==length(events) ? DAY : events[i+1]["us"]÷1_000_000
        action=e["action"]
        totals[action]=get(totals,action,0)+stop-sec
        if get(e,"method",nothing)=="configured_camp_landmark_tour"
            tour_start===nothing && (tour_start=sec)
            tour_actions[action]=get(tour_actions,action,0)+stop-sec
            if action=="walk"
                status=e["status"]
                walk_status[status]=get(walk_status,status,0)+stop-sec
                status=="blocked" && first_blocked===nothing && (first_blocked=sec)
            end
        elseif action=="rest" && get(e,"configured_rule",nothing) in ("one_day_tasting","processing_teaching_taste")
            tasting_rest+=stop-sec
        elseif action=="rest" && get(e,"method",nothing)=="configured_camp_place_rest"
            place_rest+=stop-sec
        end
    end
    @test totals==state[:counts][a]
    landmark=observation["camp_landmark"]
    place=mb["place_mb"]
    views=[(;stage=r["stage"],sec=r["sec"]) for r in landmark["records"]
        if r["kind"] in ("entrance_view","exterior_camp_view")]
    tastings=[(;kind=LW.RDLBody.FOOD_KIND_LABELS[r["kind"]],finished_s=r["us"]/1e6)
        for r in mb["one_day_tasting"]["records"]]
    (;tour_start_s=tour_start,tour_actions,walk_status,first_blocked_s=first_blocked,
        views,tasting_rest_s=tasting_rest,tastings,
        place_rest_s=place_rest,place_complete=place["complete"],place_members=length(place["members"]),
        place_links=length(place["links"]),place_rewards=place["reward_count"],
        place_reward_s=[r["us"]/1e6 for r in place["records"] if r["kind"]=="configured_episode_reward"])
end

function life_actor_report(state,a)
    day=only(state[:daily])
    start=only(state[:day_starts])[a]
    finish=day["physical"][a]
    mb=state[:mb_maps][a]
    lesson=mb["processing_teaching"]
    tasting=mb["one_day_tasting"]
    observation=state[:observation_states][a]
    night=day["sleep"][a]["sleep"]
    gate=get(night,"external_gate",LW.D())
    meals=filter(m->m.actor==a,state[:foods].meals)
    actions=state[:counts][a]
    teacher=day["processing_teacher"]["position"]
    initial_range=hypot((start["position"].-teacher)...)
    home=LW.ISLAND_DISTRICT.local_home
    @test sum(values(actions))==DAY
    @test observation["completed"]
    @test finish["body"]==LW.bodydict(state[:w].bodies[a])
    @test finish["inventory"]==length(state[:foods].inventory[a])
    @test finish["personal_stock"]==sum(state[:foods].personal[a])
    (;actor=a,actions,body_start=start["body"],body_end=finish["body"],
        start=start["position"],finish=finish["position"],distance=state[:distance][a],
        max_radius=state[:max_radius][a],inventory=finish["inventory"],
        stored=finish["personal_stock"],meals=[LW.RDLBody.FOOD_KIND_LABELS[m.kind] for m in meals],
        tasting_finished_s=tasting["completed_us"]===nothing ? nothing : tasting["completed_us"]/1e6,
        processing_stage=lesson["stage"],processing_seen=lesson["lessons"],
        teacher_start_range=initial_range,teacher_visible_ticks=lesson["visible_ticks"],
        teacher_missing_ticks=lesson["missing_ticks"],
        processing_events=[(;sec=e["us"]/1e6,method=get(e,"method",nothing),status=e["status"])
            for e in state[:events] if get(e,"actor",nothing)==a && get(e,"action",nothing)=="process_food"],
        practice_inputs=[LW.RDLBody.FOOD_KIND_LABELS[r["food_kind"]] for r in lesson["records"]
            if r["event"]=="practice_result"],
        processing_finished_s=lesson["completed_us"]===nothing ? nothing : lesson["completed_us"]/1e6,
        processing_reason=get(lesson,"reason",nothing),
        practice_reviews=[(;sec=r["us"]/1e6,event=r["event"],reason=r["reason"])
            for r in lesson["records"] if r["event"] in ("practice_held","practice_reconsidered")],
        practiced=[r["status"] for r in lesson["records"] if r["event"]=="practice_result"],
        observed_seconds=observation["valid_views"],memory=observation["map_at_end"],
        course=life_course_report(state,a,observation,mb),
        tour_completed=observation["camp_landmark"]["tour_completed"],
        tour_stage=observation["camp_landmark"]["stage"],home_end_range=hypot((finish["position"].-home)...),
        camp_recognized=observation["camp_landmark"]["learned"],
        status=night["cycle"]["status"],sleep_gate_seconds=get(gate,"blocked_ticks",0),
        sleep_completed_us=get(night["cycle"],"completed_us",nothing),
        sleep_enter_us=get(gate,"entered_us",nothing),sleep_gate_home=get(gate,"at_home",false))
end

function life_report(dir)
    (;saved,state,cells,input_sha,local_food,deer_seconds,island,timing)=deserialize(joinpath(dir,"joined-391.jls"))
    (;run,model)=saved
    herd=run.trial.island_run.herd
    ground=model.forage.ground
    foods=state[:foods]
    baseline=JSON3.read(read(joinpath(@__DIR__,"clock_391.json"),String))
    @test input_sha==baseline.input_sha
    @test run.elapsed==island.day==391 && island.tick==herd.tick==391DAY
    @test ground.world===herd.world && ground.acorns.day==ground.vegetation.day==391
    @test length(foods.meals)==sum(foods.consumed)==state[:w].consumed
    @test all(i->state[:stock][i]==LW.island_portions(ground.acorns.patches[cells[i]]),eachindex(cells))
    @test allunique(cells) && sum(state[:stock])==local_food.remaining
    @test LW.food_audit!(foods,state[:w],state[:stock],state[:shared],state[:stores];
        unavailable_acorns=local_food.unavailable)===nothing
    @test Deer.acorn_balance(ground.acorns;picked=island.acorns.picked).remaining≈island.acorns.remaining
    matches=baseline.alive==island.alive && all(k->isapprox(baseline.acorns[k],island.acorns[k]),
        (:fallen,:lost,:eaten,:remaining))
    teacher=only(state[:daily])["processing_teacher"]
    # The event log records action transitions. Keep the action counts above
    # separate from this trace, including unsuccessful replies.
    food_messages=[(;sec=e["us"]/1e6,actor=e["actor"],target=get(e,"target",nothing),
        action=e["action"],status=e["status"]) for e in state[:events]
        if get(e,"action",nothing) in ("request","give","refuse","assist_feed")]
    population=[life_actor_report(state,a) for a in LW.IDS]
    (;input_sha,timing,day=island.day,tick=island.tick,deer=island.alive,deer_seconds,
        matches_deer_only_totals=matches,acorns=island.acorns,local_food,
        supplied=foods.added,processed_inputs=foods.processed,consumed=foods.consumed,
        food_labels=LW.RDLBody.FOOD_KIND_LABELS,teacher=teacher["status"],
        teacher_position=teacher["position"],food_messages,population)
end

if abspath(PROGRAM_FILE)==@__FILE__
    dir=only(ARGS)
    result=Ref{NamedTuple}()
    @testset "Reopen the island and cohort together" begin
        result[]=life_report(dir)
    end
    open(joinpath(dir,"life_391.json"),"w") do io
        JSON3.pretty(io,result[])
    end
    for actor in result[].population
        println(actor.actor," ",actor.processing_stage," ",actor.meals," ",
            actor.status," ",actor.sleep_gate_seconds," s, energy ",actor.body_end["energy"])
    end
end
