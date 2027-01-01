include("acorn_lesson.jl")

# Local perceptual calibration. Bark error in RGB units, thickness in
# relative units. A few pixels support detection before precise pointing.
const GROVE_MATCH=(color_scale=20.,diameter_scale=.45,aim_pixels=32,
    horizon=24)

function grove_relation(memory)
    state=LW.processing_observation_state!(memory,GATHER)
    for relation in values(state["relations"])
        haskey(relation,"tree_example") && relation["output"]=="held_nut" &&
            any(v->LW.craft_motion(v)==(:reach,),relation["craft_inputs"]) && return relation
    end
    nothing
end

function grove_prediction(memory,stem)
    relation=grove_relation(memory)
    relation===nothing && return 0.
    example=relation["tree_example"]
    mismatch=GroveEye.rgbdiff(stem.color,example.color)/GROVE_MATCH.color_scale^2 +
        (log(stem.diameter/example.diameter)/GROVE_MATCH.diameter_scale)^2
    LW.processing_relation_forecast(relation).probability*exp(-mismatch/2)
end

grove_nearby(stem,reading)=filter(f->grove_norm(f.point.-stem.point)<=GROVE_REACH,reading.fruits)
grove_extra_strides(distance)=max(0.,(distance-GROVE_REACH)/GROVE_STRIDE)

include("acorn_look_around.jl")

# A fresh inspection tests the local food hypothesis only. An occluded
# view is unknown. A miss is not a failed pickup or evidence of zero stock.
function grove_inspect!(episode,projected,reading,now)
    get(episode,"inspection_us",nothing)==now && return false
    episode["inspection_us"]=now
    found=!isempty(grove_nearby(projected,reading))
    found || reading.floor_pixels>=GROVE_OPTICS.min_pixels || return false
    LW.forecast_difference!(episode["inspection"],episode["look_expected"],found ? 1. : 0.)
end

# World positions, type and stock are absent. Different trees can compete
# even if neither has visible fruit. The current view may also suffice to
# pick directly. Inspecting has value only for the remaining uncertainty.
function grove_options(memory,reading,stems,focused,episode)
    rows=LW.D[LW.D("method"=>"defer","question"=>"food","priority"=>0.,"act"=>"defer")]
    for (ref,stem) in stems
        distance=grove_norm(stem.point)
        expected=grove_prediction(memory,stem)
        local_fruits=grove_nearby(stem,reading)
        fruit=isempty(local_fruits) ? nothing : first(local_fruits)
        precision=fruit===nothing ? 0. : fruit.pixels/(fruit.pixels+GROVE_MATCH.aim_pixels)
        local_H=episode===nothing ? 0. : episode["inspection"]["H"]
        support=fruit===nothing ? max(0.,expected-local_H) : 1.
        step_count=grove_extra_strides(distance)
        # The centre of the uncertainty band is the estimated arm's reach.
        # A stride beyond it is evidence for walking, not for grasping now.
        near=clamp(.5+(GROVE_REACH-distance)/GROVE_STRIDE,0.,1.)
        function offer(act,benefit,seconds)
            score=LW.acquisition_value(memory,act,ref,seconds,0.,0.;yield_units=benefit).score
            push!(rows,LW.D("method"=>"$act:$ref","question"=>"food","priority"=>score,
                "act"=>act,"ref"=>ref,"stem"=>stem,"expected"=>expected,
                "fruit"=>fruit,"seconds"=>seconds))
        end
        offer("walk",support*(1-near),1+step_count)
        relation=grove_relation(memory)
        gaze_known=relation!==nothing && relation["view"].down>GroveEye.PANEL.down
        !focused && (gaze_known || fruit!==nothing) && offer("look_down",support*near*(1-precision),2.)
        fruit!==nothing && grove_norm(fruit.point)<=GROVE_REACH &&
            offer("pickup",near*precision,1.)
    end
    rows
end

function grove_walk!(scene,heading)
    w=scene.world
    p=w.positions[scene.pupil]
    body=w.bodies[scene.pupil]
    loaded=w.inventory[scene.pupil]
    endpoint=p.+GROVE_STRIDE.*grove_axis(heading)
    clear=LW.movement_clear(w,p,endpoint,nothing)
    updated,status,distance,_=LW.step(body,"walk",loaded,1.,clear)
    w.bodies[scene.pupil]=updated
    w.positions[scene.pupil]=p.+distance.*grove_axis(heading)
    (;status,distance,energy=max(0.,LW.body_energy(body)-LW.body_energy(updated)))
end

# One encounter. The trial holds the first observed tree track across
# self-motion. No known site coordinates, no redraw on a declined attempt.
function grove_run!(memory,scene;on_photo=nothing,foveated=false,look_around=false)
    look_around && !foveated && error("Peripheral inspection requires a foveated image")
    episodes=get!(() -> Any[],memory,"tree_encounters")
    serial=length(episodes)+1
    trial=nothing
    trace=NamedTuple[]
    heading=0.
    focused=false
    projected=nothing
    bound_ref=nothing
    picked=nothing
    loop=LW.BasicLoop("find_food")
    for tick in 1:GROVE_MATCH.horizon
        now=max(round(Int,scene.world.seconds*GROVE_SECOND),get(memory,"grove_us",0))+GROVE_SECOND
        memory["grove_us"]=now
        scene.world.seconds+=1
        position=scene.world.positions[scene.pupil]
        parts=grove_balls(scene)
        photo=grove_photo(GROVE_MESH,parts,position,heading;focus=focused,foveated)
        reading=grove_read(photo)
        on_photo===nothing || on_photo(tick,photo)
        if projected===nothing
            # The encounter ordinal is private to this observer, not a world site.
            stems=[("tree:$serial:$i",stem) for (i,stem) in enumerate(reading.stems)]
        elseif focused
            # At the feet the crown and trunk can be out of frame. No new
            # stem observation is recorded from a carried projection.
            if look_around
                scan=grove_look_around(photo,reading,projected,trial["look_expected"],
                        trial["inspection"]["H"]) do offset
                    GroveCam.capture(GROVE_MESH,position,heading,parts;offset,
                        width=GROVE_FOVEA.width,hfov=photo.hfov,down=photo.down,
                        eye=GroveEye.EYE,far=GroveEye.PANEL.far)
                end
                trial["gaze_shifts"]=scan.shifts
                reading=scan.reading
            end
            if !grove_inspect!(trial,projected,reading,now)
                LW.action_trial_close!(trial,"interrupted","unknown_floor")
                break
            end
            stems=[(bound_ref,projected)]
        else
            gap(stem)=grove_norm(stem.point.-projected.point)
            matches=filter(stem->gap(stem)<GROVE_OPTICS.stem_span,reading.stems)
            if isempty(matches)
                LW.action_trial_close!(trial,"interrupted","lost_stem")
                break
            end
            stems=[(bound_ref,argmin(gap,matches))]
        end
        rows=grove_options(memory,reading,stems,focused,trial)
        source="ob:$now:$(scene.pupil)"
        choice=LW.choose_method!(loop,rows,source)
        act=choice["act"]
        stem=get(choice,"stem",nothing)
        # Observation-only diagnostics. Pose never enters the comparison above.
        push!(trace,(;tick,position,heading,focused,stems=length(reading.stems),
            nuts=length(reading.fruits),act,ref=get(choice,"ref",nothing),
            range=stem===nothing ? nothing : grove_norm(stem.point),
            aim=get(choice,"fruit",nothing)===nothing ? nothing : choice["fruit"].point,
            scores=Dict(r["method"]=>LW.method_score_parts(loop,r).score for r in rows)))
        if act=="defer"
            LW.resolve_method!(loop,source,nothing,nothing;creditable=false)
            trial===nothing || LW.action_trial_close!(trial,"interrupted","deferred")
            break
        end
        if trial===nothing
            bound_ref=choice["ref"]
            trial=LW.action_trial(serial,bound_ref,"acquired_food",choice["seconds"]+1)
            trial["expected"]=choice["expected"]
            trial["inspection"]=LW.forecast_difference_state()
            push!(episodes,trial)
        end
        @assert bound_ref==choice["ref"]
        travelled=0.
        energy=0.
        local_ok=nothing
        if act=="walk"
            heading+=grove_angle(stem.point)
            step=grove_walk!(scene,heading)
            travelled=step.distance
            energy=step.energy
            local_ok=step.status=="performed"
        elseif act=="look_down"
            heading+=grove_angle(stem.point)
            trial["look_expected"]=choice["expected"]
        elseif act=="pickup"
            picked=grove_grasp!(scene,scene.pupil,heading,choice["fruit"])
            local_ok=picked!==nothing
            LW.acquisition_result!(memory,"pickup",bound_ref,choice["seconds"],1.,local_ok;now)
            local_ok || LW.acquisition_finish!(memory,"failed","not_found")
            relation=grove_relation(memory)
            if relation!==nothing
                if local_ok
                    LW.processing_self_success!(relation,1.)
                else
                    relation["self_failures"]+=1
                end
            end
        end
        LW.action_trial_step!(trial,1.,energy;now)
        LW.resolve_method!(loop,source,local_ok,act=="pickup" ? local_ok : nothing;
            creditable=false,goal_H_increment=0.)
        if act=="pickup"
            LW.action_trial_close!(trial,local_ok ? "achieved" : "failed",local_ok ? "picked_up" : "not_found")
            break
        elseif act=="walk" && local_ok===false
            LW.action_trial_close!(trial,"interrupted","blocked")
            break
        end
        projected=merge(stem,(point=(0.,grove_norm(stem.point)-travelled),))
        focused=act=="look_down"
    end
    trial===nothing || LW.action_trial_close!(trial,"interrupted","end_of_sample")
    LW.food_audit!(scene.foods,scene.world,scene.stock,0,scene.stores)
    (;trace,trial,picked,stock=copy(scene.stock),inventory=copy(scene.foods.inventory[scene.pupil]))
end
