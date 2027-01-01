# A/B encounter in the four-house geometry. No day scheduler, food search
# or forced offer. Only personal scene features survive the first-day walk.
using JSON3, SHA, Test
include("../four_actors.jl")
include("camera.jl")
include("vision.jl")
const PairEyes=VillageEyes
const TradeD=LW.D
const PairIds=LW.IDS[1:2]
const SecondUs=1_000_000
const TrialTicks=12
const PairSeed=2
include("camp_place.jl")
include("camp_neighborhood.jl")

function pair_world(scene,geometry)
    village=LW.island_village(merge(scene,(village_geometry=geometry,)),"four_houses")
    houses=LW.personal_houses(village,LW.IDS)
    spec=merge(village,(positions=[h.entrance for h in houses],))
    layers=LW.village_obstacle_layers(spec,geometry)
    w=LW.moving_world(spec)
    w.obstacles=[LW.RDLMigrationProbe.Circle(o.x,o.z,o.radius) for o in vcat(layers.high,layers.low)]
    camp_radius=maximum([1.25;[hypot(h.x-spec.home[1],h.z-spec.home[2])+h.radius for h in houses]])
    (;w,camp_radius)
end

# Use the ordinary camp call fixture's asymmetric stocks, names and tastes.
function pair_start(world,home,roster,case,seed)
    w=deepcopy(world.w)
    yaw=Dict(a=>0. for a in LW.IDS)
    counts=Dict(Symbol(a)=>zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS)) for a in LW.IDS)
    for a in LW.IDS
        w.inventory[a]=0
        w.bodies[a]=LW.Body(10.,0.,100.,0.)
    end
    for (i,a) in enumerate(PairIds)
        w.positions[a]=home.+case.offsets[i]
        yaw[a]=case.yaws[i]
        counts[Symbol(a)][i==1 ? 7 : 1]=8
        @assert LW.item_at_home(w,home,a)
        @assert LW.movement_clear(w,w.positions[a],w.positions[a],p->1.)
    end
    stores=Dict(a=>sum(counts[Symbol(a)]) for a in LW.IDS)
    spec=(typed_food=true,initial_personal_food_counts=counts,portable_items=Any[])
    foods=LW.food_resources(spec,w,Any[],Int[],0,stores)
    items=LW.portable_items(spec,w)
    states=Dict(a=>LW.incidental_item_state(a,seed) for a in LW.IDS)
    relations=Dict(a=>TradeD("identity_observation"=>LW.configured_peer_identity_memory(a,roster)) for a in LW.IDS)
    maps=Dict(a=>TradeD() for a in LW.IDS)
    for a in PairIds,k in (1,7)
        LW.food_remember_taste!(maps[a],k,2,.5,0)
    end
    (;w,home,roster,foods,items,stores,states,maps,relations,yaw)
end

pair_stock(f)=[(fruit=f.foods.personal[a][1],fish=f.foods.personal[a][7]) for a in PairIds]
pair_range(w)=hypot((w.positions[PairIds[1]].-w.positions[PairIds[2]])...)
pair_wrap(yaw)=mod(yaw+180,360)-180

function pair_picture(mesh,f,a,now;omit_partner=false,neck=0.)
    (;w,yaw)=f
    parts=PairEyes.visible_parts([],Int[],w.positions,a)
    if omit_partner
        # Diagnostics only. visible_parts draws three spheres for each
        # other person, in roster order. A and B come first in this probe.
        @assert a in PairIds && length(parts)==3*(length(LW.IDS)-1)
        deleteat!(parts,1:3)
    end
    panel=PairEyes.PANEL
    images=ntuple(i->PairEyes.panel_image(nothing,mesh,i,w.positions[a],
        yaw[a]+neck+(i==1 ? -panel.yaw : panel.yaw),last(PairEyes.WIDTHS),parts),2)
    obs=PairEyes.decode(images)
    sight=PairEyes.social(obs,a,now)
    # Report bearings in the body frame even when the head turned.
    if !iszero(neck)
        for row in sight["peers"]
            row["angle"]=pair_wrap(neck+row["angle"])
        end
    end
    (;obs,sight,images)
end

# Audit the false detections against the same pixel mask as decode().
# Never pass the control images or these colours to the decision functions.
function pair_control_pixels(picture,peer)
    index=findfirst(==(peer),LW.IDS)
    colors=Dict{String,Int}()
    for (side,image) in enumerate(picture.images)
        optics=PairEyes.OPTICS[size(image.depth,2)][side]
        for i in eachindex(image.depth)
            depth=image.depth[i]
            depth>0 || continue
            x,y,z,ang,_=optics[i]
            (side==1 ? -90<=ang<0 : 0<=ang<=90) || continue
            hypot(x*depth,z*depth)<=12 || continue
            rgb=image.rgb[i]
            PairEyes.appearance(rgb,PairEyes.EYE+y*depth)==5+index || continue
            hex=string(rgb;base=16,pad=6)
            colors[hex]=get(colors,hex,0)+1
        end
    end
    colors
end

function pair_capture(mesh,f,a,now,focus,owner)
    (;w,yaw,states)=f
    (;obs,sight,images)=pair_picture(mesh,f,a,now)
    move=PairEyes.movement((;obs,visible=Any[],coverage="complete"),w,a,yaw[a],p->1.,p->1.,false)
    camp=PairEyes.camp(obs)
    # Preserve the ordinary forward image for obstacles and the hearth.
    # Only a missed partner can trigger another look. A prediction cannot
    # stand in for a current shirt detection, or reveal other bystanders.
    look=focus ? LW.camp_trade_look(states[a],now) : nothing
    tracking=look!==nothing && LW.camp_trade_peer(states[a],sight)===nothing && !iszero(look)
    camera_neck=tracking ? clamp(look,-90.,90.) : 0.
    if tracking
        aimed=pair_picture(mesh,f,a,now;neck=camera_neck)
        peer=LW.camp_trade_peer(states[a],aimed.sight)
        peer===nothing || push!(sight["peers"],peer)
    end
    home_seen=camp!==nothing && camp["distance"]<=LW.CAMP_TRADE_NEAR
    place=owner===nothing ? nothing : place_picture!(owner,camp,images)
    home_held=focus && owner===nothing && LW.camp_trade_place!(states[a],camp) && !home_seen
    (;obs,sight,rows=move["energy"]["rows"],camp,home_seen,home_held,tracking,camera_neck,look,place)
end

# Observe the *announced meeting partner* only. A call heard from behind
# is not a visual observation. Limit the neck, not the observed direction.
function pair_look(state,observed)
    meeting=LW.configured_camp_trade_state!(state)["meeting"]
    blank=(seen=false,neck=observed.camera_neck,down=0.,peer=nothing)
    meeting===nothing && return blank
    peer=meeting["peer"]
    row=LW.camp_trade_peer(state,observed.sight)
    row===nothing && return (;blank...,peer)
    (;seen=true,neck=clamp(row["angle"],-90.,90.),down=atand(PairEyes.EYE-.635,row["distance"]),peer)
end

function pair_plan(f,a,obs,now,day_us,at_home)
    (;states,maps,w,foods,home,yaw,relations,items)=f
    state=states[a]
    # Hearing one's name and recognising a peer don't require knowing
    # whether one is inside. No position estimate is created by a call.
    plan=LW.configured_meeting_call_local(state,relations[a],obs.sight,yaw[a],now,day_us)
    plan===nothing || return plan
    obs.place!==nothing && obs.place.record.state!="inside" && return nothing
    if obs.place===nothing
        plan=LW.configured_camp_trade_approach(state,home,w.positions[a],yaw[a],obs.rows;sight=obs.sight,look=obs.look)
    elseif LW.configured_camp_trade_state!(state)["meeting"]!==nothing && obs.place.bearing!==nothing
        direction=sign(obs.place.bearing)*obs.place.record.distance
        plan=LW.camp_trade_approach_from_bearing(state,imag(direction),real(direction),obs.place.record.distance,
            obs.rows;sight=obs.sight,look=obs.look)
    end
    if plan!==nothing
        if plan["action"]=="walk"
            target=plan["camp_trade_target"]
            barriers=PairEyes.lateral(obs.obs,"ob:$now:$a")
            LW.steer_structure!(plan,target,barriers,nothing,w,a,yaw,p->1.)
            if target["distance"]<=1.25
                plan["approach_angle"]=rad2deg(atan(target["right"],target["forward"]))
                plan["approach_span"]=min(.5,max(0.,target["distance"]-1.))
            end
        end
        return plan
    end
    # As in day.jl, calling a name and approaching are available anywhere
    # in camp. The branch to consider an offer is narrower.
    at_home || return nothing
    raw=LW.item_visible(items,w,home,a,yaw[a],now;foods)
    offer=LW.configured_camp_trade_view(state,raw,now)
    LW.configured_camp_trade_plan!(state,offer,w.bodies[a],nothing,foods.personal[a],now;map=maps[a])
end

function pair_execute!(f,a,plan,now)
    (;w,home,states,items,foods,stores,relations,roster,yaw)=f
    if plan===nothing
        w.bodies[a],_,_,_=LW.step(w.bodies[a],"rest",0)
        return (action="wait",method="idle",status="waiting")
    end
    action=plan["action"];method=get(plan,"method",action)
    if action=="scan"
        # Same body charge and scan turn as day.jl.
        w.bodies[a],_,_,_=LW.step(w.bodies[a],"rest",0)
        yaw[a]=pair_wrap(yaw[a]+get(plan,"scan_angle",60.))
        if haskey(plan,"identity_call_name") || get(plan,"identity_answer",false)
            LW.configured_identity_call_execute!(relations,w,a,plan,roster,now)
        end
        label=haskey(plan,"identity_call_name") ? "call" : get(plan,"identity_answer",false) ? "answer" : action
        return (;action=label,method,status="performed")
    elseif action=="walk"
        yaw[a]=pair_wrap(yaw[a]+get(plan,"approach_angle",LW.ANGLES[plan["direction"]+1]))
        heading=sincos(deg2rad(yaw[a]))
        p=w.positions[a]
        span=get(plan,"approach_span",LW.RDLBody.BODY_ACTION.walk_distance)
        clear=LW.movement_clear(w,p,p.+span.*heading,q->1.)
        w.bodies[a],status,d,_=LW.step(w.bodies[a],action,0,1.,clear)
        status=="performed" && (w.positions[a]=p.+min(span,d).*heading)
        return (;action,method,status)
    end
    @assert action in ("item_offer","item_counter","item_accept","item_decline")
    empty_food=zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS))
    receipt=LW.configured_negotiation_execute!(items,foods,w,stores,home,states,a,"pair:$a:$now",action,now;
        target=get(plan,"target",nothing),offer_id=get(plan,"offer_id",nothing),
        give_items=get(plan,"give_items",Int[]),want_items=get(plan,"want_items",Int[]),
        give_food=get(plan,"give_food",empty_food),want_food=get(plan,"want_food",empty_food))
    LW.configured_camp_trade_result!(states,a,receipt,now;items)
    LW.item_social_executed!(states[a],plan,receipt)
    w.bodies[a],_,_,_=LW.step(w.bodies[a],"rest",0)
    (;action=replace(action,"item_"=>""),method,status=receipt["status"],
        give=get(plan,"give_food",empty_food),want=get(plan,"want_food",empty_food))
end

function pair_trial(world,home,roster,mesh,case,day_us;seed=PairSeed,wait_scan=true,require_home=true,focus=false,
                    place_mode=nothing,memories=nothing)
    f=pair_start(world,home,roster,case,seed)
    (;w,states,maps,foods,yaw)=f
    a,b=PairIds
    if place_mode!==nothing
        @assert focus && require_home
        for id in PairIds
            maps[id]["camp_place"]=place_owner(memories===nothing ? nothing : memories[id])
        end
    end
    center=(w.positions[a].+w.positions[b])./2
    frames=NamedTuple[]
    stock0=pair_stock(f)
    announcement=nothing
    in_camp=id->id in PairIds && hypot((w.positions[id].-home)...)<=world.camp_radius
    for tick in 0:TrialTicks-1
        now=tick*SecondUs
        w.seconds=tick
        tick>0 && LW.configured_camp_trade_tick!(states,maps,w,foods,nothing,nothing,now,
            in_camp,id->false,id->false;items=f.items)
        observed=Dict(id=>pair_capture(mesh,f,id,now,focus,get(maps[id],"camp_place",nothing)) for id in PairIds)
        at_home=id->place_mode===nothing ? (!require_home || observed[id].home_seen || observed[id].home_held) :
            observed[id].place.record.near
        if tick==0 && at_home(a)
            announcement=LW.configured_camp_trade_call!(states[a],maps[a],w.bodies[a],nothing,foods.personal[a],0,day_us)
            focus && place_mode===nothing && announcement!==nothing && LW.camp_trade_place!(states[a],observed[a].camp)
        end
        people=map(LW.IDS) do id
            sight=id in PairIds ? observed[id].sight : TradeD("peers"=>Any[])
            camera=id in PairIds ? observed[id] : (;sight,camera_neck=0.,tracking=false,home_held=false)
            look=pair_look(states[id],camera)
            other=id==a ? b : a
            target=findfirst(p->p["ref"]==other,sight["peers"])
            visible=target!==nothing
            # A control render removes the partner, never an input to a plan.
            control=visible ? pair_picture(mesh,f,id,now;omit_partner=true,neck=camera.camera_neck) : nothing
            persists=visible && sight["peers"][target] in control.sight["peers"]
            home_seen=id in PairIds && observed[id].home_seen
            # Only diagnostics may consult the true pose for an angular error.
            bearing=atand((w.positions[other].-w.positions[id])...)
            error_deg=look.seen ? pair_wrap(bearing-yaw[id]-look.neck) : nothing
            in_front=id in PairIds && abs(pair_wrap(bearing-yaw[id]-camera.camera_neck))<=90
            pixels=persists && !in_front ? pair_control_pixels(control,other) : nothing
            extra=focus ? (;camera.home_held,camera.tracking,camera.camera_neck) : (;)
            if place_mode!==nothing && id in PairIds
                extra=(;extra...,place=camera.place.record)
            end
            (;pos=w.positions[id],yaw=yaw[id],look...,visible,error_deg,persists,in_front,home_seen,pixels,extra...)
        end
        distance=pair_range(w)
        contact=LW.item_trade_contact(w,home,a,b)
        plans=Dict{String,Any}()
        for id in PairIds
            plan=tick>0 && (place_mode!==nothing || in_camp(id)) ? pair_plan(f,id,observed[id],now,day_us,at_home(id)) : nothing
            if at_home(id) && plan===nothing && LW.configured_camp_trade_busy(states[id])
                if focus
                    plan=LW.configured_camp_trade_wait(states[id],observed[id].sight;look=observed[id].look)
                elseif wait_scan
                    # Historical control only, matching f93f00c4's default turn.
                    plan=TradeD("action"=>"scan","direction"=>0,"method"=>"camp_trade_wait","configured_observation"=>true)
                end
            end
            plans[id]=plan
        end
        # Decide for both before applying either movement, as in the day driver.
        moves=map(LW.IDS) do id
            id in PairIds ? pair_execute!(f,id,plans[id],now) : (action="wait",method="outside",status="idle")
        end
        after=pair_stock(f)
        @assert sum(s.fish for s in after)==8 && sum(s.fruit for s in after)==8
        actors=[(;people[i]...,moves[i]...,endPos=w.positions[id],endYaw=yaw[id]) for (i,id) in enumerate(LW.IDS)]
        if focus
            for (i,id) in enumerate(PairIds)
                p=actors[i]
                LW.camp_trade_motion!(states[id],observed[id].sight,now,(p.endPos.-p.pos)...,p.yaw,p.endYaw)
                if place_mode!==nothing
                    # Convert the executed displacement to an egocentric receipt
                    # here. No world pose or absolute heading goes into recall.
                    dx,dz=p.endPos.-p.pos
                    sn,cs=sincosd(p.yaw)
                    place_move!(maps[id]["camp_place"],now,dx*cs-dz*sn,dx*sn+dz*cs,pair_wrap(p.endYaw-p.yaw))
                end
            end
        end
        replied=LW.configured_camp_trade_state!(states[b])["replied"]
        push!(frames,(;t=tick,people=actors,distance,contact,stock=after,replied))
        announcement===nothing && break
        if any(m->m.status in ("exchanged","declined","expired","unavailable"),moves)
            for id in PairIds
                observation=LW.item_visible(f.items,w,home,id,yaw[id],now+SecondUs;foods)
                LW.item_social_observe!(states[id],observation)
            end
            break
        end
    end
    request=announcement===nothing ? nothing : announcement["kind"]
    old=(;name=case.name,seed,center,stock0,request,wait_scan,require_home,frames)
    place_mode!==nothing ? (;old...,focus,place_mode) : focus ? (;old...,focus) : old
end

function check_pair(trial)
    # Check invariants, not a prescribed number of acceptances.
    stock=trial.stock0
    for (i,frame) in enumerate(trial.frames)
        @test frame.t==i-1
        for (j,p) in enumerate(frame.people[1:2])
            @test !p.seen || (p.visible && p.peer==PairIds[3-j])
            @test p.seen || ((p.neck==0 || get(p,:tracking,false)) && p.error_deg===nothing)
            if get(trial,:focus,false)
                @test !(p.home_seen && p.home_held)
                @test abs(p.neck)<=90
                @test p.method!="camp_trade_wait" || p.seen || p.tracking || p.endYaw==p.yaw
            end
            if i>1
                prev=trial.frames[i-1].people[j]
                @test p.pos==prev.endPos && p.yaw==prev.endYaw
            end
            if p.action in ("offer","counter","accept","decline")
                @test hasproperty(p,:place) ? p.place.near : !trial.require_home || p.home_seen || get(p,:home_held,false)
            end
        end
        if any(p->p.status=="exchanged",frame.people)
            @test frame.contact
            @test frame.stock!=stock
        else
            @test frame.stock==stock
        end
        stock=frame.stock
    end
end

function read_walk(dir,start,source_sha,geometry_sha,mesh_sha)
    walk=JSON3.read(read(joinpath(dir,"walk-"*start*".json")))
    @assert (walk.start,walk.source_sha,walk.geometry_sha,walk.mesh_sha)==(start,source_sha,geometry_sha,mesh_sha)
    @assert Tuple(r.actor for r in walk.residents)==Tuple(LW.IDS)
    for r in walk.residents
        @assert sum(values(r.actions))==walk.seconds
        @assert any(k->startswith(String(k),"configured_observation/"),keys(r.actions))
        @assert 0<=r.flames<=r.associated<=r.views<=walk.seconds
        @assert (r.flames==0)==isnothing(r.first_us)==(r.associated==0)
        @assert r.associated>0 || isempty(r.surfaces)
    end
    # Reconstruct each personal scene MB once from the observed walk cells.
    # Neither the pose nor the action diary is available to the new trial.
    Dict(r.actor=>(memory=Dict{UInt32,Tuple{ComplexF64,Float64}}(
        UInt32(p.rgb)=>(complex(p.right,p.forward),p.height) for p in r.surfaces),
        neighborhood=place_layout(r.neighborhood)) for r in walk.residents if r.actor in PairIds)
end

include("camp_place_checks.jl")

function main(input,geometry_file,mesh_file,out,walkdir=@__DIR__)
    base=JSON3.read(read(input))
    geometry=JSON3.read(read(geometry_file))
    geometry_sha=bytes2hex(open(sha256,geometry_file))
    mesh_sha=bytes2hex(open(sha256,mesh_file))
    @assert split(read(mesh_file*".geometry",String))==[geometry_sha,mesh_sha]
    source_sha=bytes2hex(open(sha256,input))
    memories=Dict(mode=>read_walk(walkdir,start,source_sha,geometry_sha,mesh_sha)
        for (mode,start) in (("walk","input"),("doors","doors")))
    mesh=RGBDCamera.load_mesh(mesh_file)
    roster=JSON3.read(read(joinpath(@__DIR__,"../../trade_living/call_input.json"))).scene.peer_identity_roster
    world=pair_world(NamedTuple(base.scene),geometry)
    home=Tuple(base.scene.home)
    side=((-0.85,.80),(.85,.80))
    cases=[(name="turn",offsets=side,yaws=(55.,165.)),
           (name="face",offsets=side,yaws=(65.,-70.)),
           (name="mistake",offsets=side,yaws=(55.,65.)),
           (name="away",offsets=side,yaws=(-90.,90.)),
           (name="fire",offsets=((-1.,0.),(1.,0.)),yaws=(90.,-90.))]
    println((;home,cases,seed=PairSeed,seconds_limit=TrialTicks,stock="A 8 grilled fish, B 8 fruit",
        opportunity="A, tick 0",names=true,meeting_name_calls=true,wait_scan=(true,false),open_stores=false,actors=PairIds,
        require_home=(true,false),focus="plus 5 with place memory and gaze",collision="spacious",images="raised RGB-D CPU",panels=PairEyes.PANEL,width=last(PairEyes.WIDTHS),
        place="no memory / walk from doors / walk from input. Grouped surface relations give no centre distance",
        name_check="independent of inferred place",optics=PLACE_OPTICS,
        exterior="twice the subjective radius, 8 directions x facing inward/outward, clear positions only"))
    trials=NamedTuple[pair_trial(world,home,roster,mesh,case,base.clock.day_us;wait_scan,require_home)
        for require_home in (true,false) for wait_scan in (true,false) for case in cases]
    append!(trials,[pair_trial(world,home,roster,mesh,case,base.clock.day_us;wait_scan=false,focus=true) for case in cases])
    for place_mode in ("new","doors","walk"),case in cases
        push!(trials,pair_trial(world,home,roster,mesh,case,base.clock.day_us;wait_scan=false,focus=true,
            place_mode,memories=get(memories,place_mode,nothing)))
    end
    @testset "Trade poses, decision gates and transfers" begin
        foreach(check_pair,trials)
    end
    controls=check_place(world,home,mesh,memories,trials)
    mkpath(out)
    write(joinpath(out,"trade.json"),JSON3.write((;geometry_sha,layout=geometry.layout,home,trials,controls)))
    @assert length(trials)==length(cases)*8
    for trial in trials
        last_tick=last(trial.frames)
        println(trial.name," place=",get(trial,:place_mode,"previous")," focus=",get(trial,:focus,false)," home=",trial.require_home," scan=",trial.wait_scan," t=",last_tick.t,
                " ",last_tick.stock[1]," distance=",round(last_tick.distance;digits=2))
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    main(ARGS...)
end
