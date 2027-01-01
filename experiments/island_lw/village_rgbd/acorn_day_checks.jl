using Test
include("acorn_day.jl")

@testset "Lesson belongs to the observer, never to the village inventory" begin
    maps=Dict(a=>LW.mb_map_state(a) for a in LW.IDS)
    acorn_reset!()
    acorn_prepare!(maps)
    for a in LW.IDS
        @test maps[a]["actor"]==a
        state=LW.processing_observation_state!(maps[a],GATHER)
        @test state["last_us"]===state["trace"]===nothing
        @test isempty(state["records"]) && !haskey(maps[a],"tree_encounters")
        relation=grove_relation(maps[a])
        @test relation["teachers"]==Dict("instructor"=>1)
        @test relation["self_successes"]==1
    end
    @test !ACORN_DETOUR[]
    @testset "Optional observed pickup leaves the return parent intact" begin
        a=last(LW.IDS)
        map=deepcopy(maps[a])
        map["goal_arrival"]=LW.D(g=>LW.goal_arrival_state() for g in ("home","food"))
        home=LW.D("right"=>0.,"forward"=>12.,"distance"=>12.)
        parent=map["parent_mb"]
        LW.mb_parent_begin!(map,LW.D(),"home",home,0)
        active=parent["active"]["home"]
        active["last_source"]="home-before-detour"
        before=deepcopy(map["goal_arrival"])
        ref=0
        cue(d)=acorn_reach_estimate!(LW.D("ref"=>ref,"appearance"=>GroveEye.APP[2],
            "distance"=>d,"right"=>0.,"forward"=>d))
        view=(range=GroveEye.SURFACE_RANGE,surface=GroveEye.approach_surface())
        function offer(visible,sec=1)
            acorn_detour_plan!(a,map,LW.D("visible"=>visible,"food_route_view"=>view),home,
                LW.Body(10.,0.,100.,0.),1,0.,sec*GROVE_SECOND,sec,nothing,nothing,nothing)
        end
        @test acorn_extra_work((0.,10.),(0.,1.),1.,.5,1.)==1.
        @test acorn_extra_work((0.,-10.),(0.,1.),1.,.5,1.)==5.
        @test acorn_extra_work(nothing,(0.,1.),1.,.5,1.)==5.
        missed=acorn_detour_forecast(map,0,ref,3.,0.,0.)
        @test missed.gain==0 && missed.expected<0
        @test acorn_detour_forecast(map,0,ref,3.,.8,0.).expected>0
        @test acorn_detour_forecast(map,0,ref,300.,.8,0.).expected<0
        @test acorn_detour_forecast(map,0,ref,3.,.8,10.).expected<0
        @test offer([])===nothing
        plan=offer([cue(1.6)])
        @test plan["food_detour"] && haskey(plan,"food_stride")
        @test map["goal_arrival"]==before
        plan["purpose_family"]="home"
        acorn_detour_commit!(map,plan,home,GROVE_SECOND)
        LW.mb_parent_record!(map,plan,.2,GROVE_SECOND)
        acorn_detour_step!(a,map,1,GROVE_SECOND,plan,"performed",.2)
        @test offer([],2)===nothing
        acorn_detour_close!(a,2,"interrupted","unseen_or_not_selected")
        @test !haskey(ACORN_EYES[a],"detour") && only(ACORN_STATS[a]["detour_results"]).trial["status"]=="interrupted"
        site=LW.acquisition_key("pickup",ref)
        map["acquisition"]["sites"][site]=LW.D("H"=>10.)
        @test offer([cue(1.)],3)===nothing
        @test !haskey(ACORN_EYES[a],"detour")
        delete!(map["acquisition"]["sites"],site)
        pickup=offer([cue(1.)],4)
        @test pickup["food_detour"] && pickup["action"]=="pickup"
        pickup["purpose_family"]="home"
        acorn_detour_commit!(map,pickup,home,4GROVE_SECOND)
        LW.mb_parent_record!(map,pickup,.1,4GROVE_SECOND)
        acorn_detour_step!(a,map,4,4GROVE_SECOND,pickup,"picked_up",.1)
        @test last(ACORN_STATS[a]["detour_results"]).trial["status"]=="achieved"
        @test parent["last_goal"]=="home" && parent["active"]["home"]===active && !haskey(parent["active"],"food")
        @test active["actions"]==2 && active["energy"]≈.3 && active["last_source"]=="home-before-detour"
        @test parent["successes"]==0 && map["goal_arrival"]==before
        # First return tick: the previous parent is still food and the
        # usual home navigation proposal has not yet been selected.
        first_return=deepcopy(maps[a])
        first_return["goal_arrival"]=deepcopy(before)
        previous=first_return["parent_mb"]
        LW.mb_parent_begin!(first_return,LW.D(),"food",cue(2.),0)
        preview=acorn_detour_forecast(first_return,5GROVE_SECOND,ref,2.,.6,0.;home)
        @test previous["last_goal"]=="food" && !haskey(previous["active"],"home")
        acorn_detour_commit!(first_return,plan,home,5GROVE_SECOND)
        opened=previous["active"]["home"]
        @test opened["estimate"]["time_forecast"]["upper_seconds"]==preview.upper
        LW.mb_parent_record!(first_return,plan,.2,5GROVE_SECOND)
        acorn_detour_commit!(first_return,pickup,home,6GROVE_SECOND)
        LW.mb_parent_record!(first_return,pickup,.1,6GROVE_SECOND)
        @test previous["last_goal"]=="home" && previous["active"]["home"]===opened
        @test opened["actions"]==2 && opened["energy"]≈.3 && previous["successes"]==0
        @test LW.configured_near_food(true,cue(1.),LW.D())===nothing
        @test LW.configured_near_food(false,cue(1.),Dict(1=>true))["action"]=="recover"
        @test LW.configured_food_contact(cue(LW.FOOD_PICKUP_REACH))["action"]=="pickup"
        @test LW.configured_food_contact(cue(nextfloat(LW.FOOD_PICKUP_REACH)))===nothing
    end
    LW.processing_self_success!(grove_relation(maps[first(LW.IDS)]),1.)
    @test grove_relation(maps[last(LW.IDS)])["self_successes"]==1
    @test acorn_report().actors[first(LW.IDS)]["practice_picks"]==1
end

@testset "Return detours from observed foods, without borrowing nut training" begin
    @test !FOOD_DETOUR[]
    a=last(LW.IDS)
    p=(0.,0.)
    body=LW.Body(10.,0.,100.,0.)
    home=LW.D("right"=>0.,"forward"=>12.,"distance"=>12.)
    view=(range=GroveEye.SURFACE_RANGE,surface=GroveEye.approach_surface())
    decide(map,cues,t)=acorn_detour_plan!(a,map,LW.D("visible"=>cues,"food_route_view"=>view),
        home,body,1,0.,t*GROVE_SECOND,t,nothing,nothing,nothing)
    try
        for k in (1,3,4)
            FOOD_DETOUR[]=false
            acorn_reset!()
            ACORN_EYES[a]=LW.D()
            ACORN_STATS[a]=LW.D()
            map=LW.mb_map_state(a)
            map["goal_arrival"]=LW.D(g=>LW.goal_arrival_state() for g in ("home","food"))
            @test grove_relation(map)===nothing
            # A small, separate CPU exposure. The camera reads only the balls.
            appearance=GroveEye.APP[k]
            kind=k==4 ? LW.RDLBody.RAW_SHELLFISH : LW.RDLBody.FRUIT_FOOD
            site=(;x=0.,z=1.1,appearance,food_kind=kind,stock=1,renewable=false)
            plant=GroveEye.plant_parts(site)
            down=food_pitch(k,(site.x,site.z))
            hfov=GroveEye.PANEL.hfov
            photo=(;image=GroveCam.capture(GROVE_MESH,p,0.,vcat(plant.bare,plant.crop);
                width=last(GroveEye.WIDTHS),hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far),down,hfov)
            tracks=GroveEye.Tracks()
            frame=GroveEye.edibles!(tracks,food_look_clusters(photo,k,0.),p,0.)
            cue=first(frame.visible)
            @test cue["appearance"]==appearance && cue["distance"]<=LW.FOOD_PICKUP_REACH
            @test decide(map,[cue],0)===nothing
            FOOD_DETOUR[]=true
            @test decide(map,[merge(cue,LW.D("acquisition"=>"fishing"))],0)===nothing
            @test decide(map,[merge(cue,LW.D("distance"=>view.range+1))],0)===nothing
            far=merge(cue,LW.D("right"=>0.,"forward"=>1.5,"distance"=>1.5))
            plan=decide(map,[far],1)
            @test plan["food_detour"] && plan["action"]=="walk"
            @test !haskey(far,"reach_seconds") && !haskey(cue,"reach_seconds")
            plan["purpose_family"]="home"
            acorn_detour_commit!(map,plan,home,GROVE_SECOND)
            parent=map["parent_mb"]["active"]["home"]
            LW.mb_parent_record!(map,plan,.2,GROVE_SECOND)
            acorn_detour_step!(a,map,1,GROVE_SECOND,plan,"performed",.2)
            pickup=decide(map,[cue],2)
            @test pickup["action"]=="pickup" && pickup["food_ref"]==cue["ref"]
            pickup["purpose_family"]="home"
            acorn_detour_commit!(map,pickup,home,2GROVE_SECOND)
            world=LW.world(true)
            world.positions[a]=p
            for id in LW.IDS
                world.inventory[id]=0
            end
            stock=[1]
            foods=LW.food_resources((typed_food=true,initial_inventory_kinds=[Int[] for _ in LW.IDS]),
                world,[site],stock,0,Dict(id=>0 for id in LW.IDS))
            scene=(;world,sites=[site],stock,foods)
            aim=(point=tracks.seen[pickup["food_ref"]],)
            @test grove_grasp!(scene,a,0.,aim)==1
            @test grove_grasp!(scene,a,0.,aim)===nothing && stock==[0]
            @test only(foods.inventory[a])==kind && world.inventory[a]==1
            LW.mb_parent_record!(map,pickup,.1,2GROVE_SECOND)
            acorn_detour_step!(a,map,2,2GROVE_SECOND,pickup,"picked_up",.1)
            @test map["parent_mb"]["active"]["home"]===parent && parent["actions"]==2
            @test map["parent_mb"]["successes"]==0 && parent["energy"]≈.3
            @test only(ACORN_STATS[a]["detour_results"]).trial["status"]=="achieved"
            ledger=map["acquisition"]
            @test ledger["active"]===ledger["choice"]===nothing
            @test ledger["methods"]["pickup"]["completed"]==1
            @test ledger["sites"][LW.acquisition_key("pickup",cue["ref"])]["elapsed"]==2.
            @test grove_relation(map)===nothing

            # Fresh pixels can show a crop on its own low support. No body
            # corridor to the support is needed once the hand is in range.
            # A competing observation still participates, and site H alone
            # can favor a different pickup or the direct return.
            other=merge(cue,LW.D("ref"=>1,"appearance"=>GroveEye.APP[k==1 ? 4 : 1]))
            nearby=LW.acquisition_key("pickup",cue["ref"])
            rival=LW.acquisition_key("pickup",1)
            ledger["sites"][rival]=LW.acquisition_episode(1.)
            ledger["sites"][rival]["H"]=10.
            push!(view.surface.low,(cue["right"]/2,cue["forward"]/2))
            @test decide(map,[other,cue],3)["food_ref"]==cue["ref"]
            @test last(ACORN_STATS[a]["detour_offers"]).chance>=.5
            ledger["sites"][nearby]["H"]=10.
            @test decide(map,[other,cue],3)===nothing
            ledger["sites"][rival]["H"]=0.
            miss=decide(map,[cue,other],3)
            @test miss["food_ref"]==1
            miss["purpose_family"]="home"
            LW.mb_parent_record!(map,miss,.1,3GROVE_SECOND)
            acorn_detour_step!(a,map,3,3GROVE_SECOND,miss,"not_found",.1)
            @test ledger["sites"][rival]["status"]=="failed"
            @test ledger["sites"][rival]["completed"]==0
            @test ledger["sites"][nearby]["completed"]==ledger["methods"]["pickup"]["completed"]==1
            @test ledger["methods"]["pickup"]["elapsed"]==3.
            @test map["parent_mb"]["active"]["home"]===parent && parent["actions"]==3
            empty!(view.surface.low)
        end
    finally
        FOOD_DETOUR[]=false
        acorn_reset!()
    end
end

@testset "Hypotheses steer search but cannot authorize a pickup" begin
    a=first(LW.IDS)
    blank=LW.mb_map_state(a)
    maps=Dict(id=>LW.mb_map_state(id) for id in LW.IDS)
    acorn_reset!()
    acorn_prepare!(maps)
    eye=ACORN_EYES[a]
    # Real two-panel projection, with no fruit on the tree.
    tree=grove_tree((2.,4.))
    heading=0.
    images=ntuple(i->grove_photo(GROVE_MESH,tree.bare,(0.,0.),i==1 ? -45. : 45.).image,2)
    obs=GroveEye.decode(images)
    push!(obs.clusters,GroveEye.Cluster(2,0.,1.,1,1.))
    acorn_capture!(a,images,obs,(0.,0.),heading)
    ids=(a,"npc_b","npc_c","npc_d")
    gaze=acorn_gaze(ids,Dict(a=>true))
    @test gaze[1]==(yaw=heading,down=GroveEye.PANEL.down,width=size(images[1].depth,2),foot=nothing)
    @test all(isnothing,gaze[2:end])
    @test all(isnothing,acorn_gaze(ids,Dict()))
    @test !any(c->c.kind==2,obs.clusters)
    @test isempty(eye["reading"].fruits) && !isempty(eye["reading"].stems)
    @test acorn_interest!(eye,blank,heading)===nothing && eye["walk"]===nothing
    @test acorn_interest!(eye,maps[a],heading)===nothing && eye["walk"]!==nothing
    steps=[LW.D("action"=>"walk","direction"=>j-1,"priority"=>1.) for j in eachindex(LW.ANGLES)]
    acorn_directions!(a,steps)
    @test length(steps)==length(LW.ANGLES)
    @test LW.ANGLES[argmax(c["priority"] for c in steps)]>0
    @test all(c->!haskey(c,"food_ref"),steps)
    @test acorn_track!(eye["trees"],grove_turn(only(eye["reading"].stems).point,-40.),40.)==1
    @test length(eye["trees"])==1
end

@testset "Head-on stem at B's first failed reach survives the seam" begin
    a=first(LW.IDS)
    tree=grove_tree((0.,1.358);stock=1)
    parts=vcat(tree.bare,tree.crop)
    images=ntuple(i->grove_photo(GROVE_MESH,parts,(0.,0.),i==1 ? -45. : 45.).image,2)
    obs=GroveEye.decode(images)
    acorn_capture!(a,images,obs,(0.,0.),0.)
    reading=ACORN_EYES[a]["reading"]
    @test length(reading.stems)==1 && !isempty(reading.fruits)
    @test grove_norm(only(reading.stems).point)>GROVE_REACH
    tracks=GroveEye.Tracks()
    frame=GroveEye.edibles!(tracks,obs,(0.,0.),0.)
    cue=only(acorn_visible!(frame,tracks,reading,0.).visible)
    @test cue["distance"]>GROVE_REACH
    @test grove_norm(tracks.seen[cue["ref"]])<GROVE_REACH
    @test LW.configured_near_food(false,cue,Dict())===nothing
    @testset "Selected nut, not the trunk, determines reach" begin
        @test !GroveEye.ACORN_CONTACT[]
        trial_tracks=GroveEye.Tracks()
        observed=only(acorn_visible!(frame,trial_tracks,reading,0.;contact=true).visible)
        @test observed["ref"]==cue["ref"]
        @test observed["distance"]≈grove_norm(trial_tracks.seen[observed["ref"]])
        @test observed["distance"]<=LW.FOOD_PICKUP_REACH
        plan=LW.configured_near_food(false,observed,Dict())
        @test plan["action"]=="pickup" && plan["configured_rule"]=="near_food_work"
        @test LW.configured_near_food(true,observed,Dict())===nothing
        @test LW.configured_near_food(false,observed,Dict();enabled=false)===nothing
        ref=plan["food_ref"]
        scene=grove_scene([tree],(0.,0.))
        resolve()=GroveEye.acorn_contact_site(trial_tracks,(0.,0.),ref,
            scene.sites,scene.trees,scene.stock,scene.world.obstacles)
        @test resolve()==1 && scene.stock==[1]
        @info "B's observed reach in LW" support=cue["distance"] nut=observed["distance"]
        midpoint=trial_tracks.seen[ref]./2
        push!(scene.world.obstacles,LW.RDLMigrationProbe.Circle(midpoint...,.1))
        @test resolve()==0
        pop!(scene.world.obstacles)
        scene.stock[1]=0
        @test resolve()==0
        scene.stock[1]=1
        empty!(trial_tracks.seen)
        @test resolve()==0
    end
    # After the body turns away, independently aim at the nut. An
    # unrelated berry in the new forward field must survive refocusing.
    ref=cue["ref"]
    held=LW.D("camera"=>(yaw=0.,),"delta"=>(0.,0.))
    food_fixate!(held,tracks,0,1,ref)
    @test held["camera"].pursuit.north==tracks.seen[ref][2]
    frame=GroveEye.edibles!(tracks,(clusters=[GroveEye.Cluster(1,0.,2.,5,2.)],),(0.,0.),180.)
    berry=only(frame.visible)["ref"]
    arrival=LW.D("mode"=>"approach","entries"=>1,"target"=>ref)
    look=food_look_request!(held,tracks,arrival,1,180.)
    down=look.down
    hfov=GroveEye.PANEL.hfov
    image=GroveCam.capture(GROVE_MESH,(0.,0.),look.yaw,parts;
        width=last(GroveEye.WIDTHS),hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
    found=food_look_merge!(frame,tracks,(;image,down,hfov),look,180.)
    @test Set(v["ref"] for v in found.visible)==Set([ref,berry])
    @test tracks.seen[berry]==(0.,-2.)
    @test tracks.seen[ref][2]>0
    @test only(v for v in found.visible if v["ref"]==ref)["forward"]<0
    @test !food_in_panels((0.,.1),2,0.) # straight ahead but below the panels
    @test food_in_panels((0.,1.),2,0.)
end

@testset "Local aim and support are distinct, exposures share odometry only once" begin
    tracks=GroveEye.Tracks()
    # Keep a regular edible visible when adding two images of the same nut.
    frame=GroveEye.edibles!(tracks,(clusters=[GroveEye.Cluster(1,.5,2.,5,2.)],),(0.,0.),90.)
    fresh=(point=(0.,.32),pixels=20)
    stem=(point=(0.,1.1),)
    @test acorn_visible!(frame,tracks,(stems=[stem],fruits=[]),90.)===frame
    merged=acorn_visible!(frame,tracks,(stems=[stem],fruits=[fresh,fresh]),90.)
    @test length(merged.visible)==2
    nut,berry=merged.visible
    @test nut["ref"]!=berry["ref"] && nut["distance"]==1.1
    @test tracks.seen[nut["ref"]]==(.32,0.)
    @test tracks.seen[berry["ref"]]==(2.,-.5)
    empty=GroveEye.edibles!(tracks,(clusters=GroveEye.Cluster[],),(.5,0.),90.)
    @test isempty(empty.visible) && isempty(tracks.seen)
    @test tracks.points[1]==(1,1.5,-.5)
    acorn_reset!()
    @test isempty(ACORN_STATS) && isempty(ACORN_EYES)
end

@testset "Only a current nut inside the inclusive limit triggers fixed pickup" begin
    threshold=LW.FOOD_PICKUP_REACH
    @test threshold==LW.FOOD_AREA_RULES.reach_lw
    stem=(point=(0.,1.),)
    function observe(distances)
        tracks=GroveEye.Tracks()
        frame=(visible=Any[],coverage="complete")
        fruits=[(point=(0.,d),pixels=9) for d in distances]
        acorn_visible!(frame,tracks,(stems=[stem],fruits=fruits),90.;contact=true)
    end
    @test isempty(observe(()).visible)
    for d in (prevfloat(threshold),threshold,nextfloat(threshold),1.892)
        target=only(observe((d,)).visible)
        @test target["distance"]==d
        @test (LW.configured_near_food(false,target,Dict())!==nothing)==(d<=threshold)
    end
    @test only(observe((1.892,.8)).visible)["distance"]==.8
end

@testset "A foveated small nut is reachable even when its support is outside reach" begin
    scale=GroveEye.ACORN_SCALE[]
    try
        GroveEye.ACORN_SCALE[]=NUT_TRIAL.scale
        p=(0.,0.)
        scene=grove_scene([grove_tree((0.,1.5);stock=1)],p)
        parts=grove_balls(scene)
        front=grove_read(grove_photo(GROVE_MESH,parts,p,0.))
        foot=grove_read(grove_photo(GROVE_MESH,parts,p,0.;focus=true,foveated=true))
        @test grove_norm(only(front.stems).point)>LW.FOOD_PICKUP_REACH
        @test !isempty(foot.fruits)
        tracks=GroveEye.Tracks()
        reading=(;front.stems,foot.fruits)
        frame=(visible=Any[],coverage="complete")
        cue=only(acorn_visible!(frame,tracks,reading,0.;contact=true).visible)
        plan=LW.configured_near_food(false,cue,Dict())
        @test plan["action"]=="pickup"
        @test GroveEye.acorn_contact_site(tracks,p,plan["food_ref"],scene.sites,
            scene.trees,scene.stock,scene.world.obstacles)==1
        aim=(point=tracks.seen[plan["food_ref"]],)
        @test grove_grasp!(scene,scene.pupil,0.,aim)===nothing
        @test grove_grasp!(scene,scene.pupil,0.,aim;contact=true)==1
        @test grove_grasp!(scene,scene.pupil,0.,aim;contact=true)===nothing
        @test scene.stock==[0] && scene.world.inventory[scene.pupil]==1
        @test scene.foods.inventory[scene.pupil]==[ACORN_PRESET]
        @info "Small nut reach in LW" support=grove_norm(only(front.stems).point) nut=cue["distance"]
    finally
        GroveEye.ACORN_SCALE[]=scale
    end
end

@testset "Reaching the nut depends on fresh evidence after each stride" begin
    @test !ACORN_APPROACH[] && !ACORN_GOAL_REPLAY[]
    ref=0
    aim=(0.,1.892)
    food=acorn_reach_estimate!(LW.D("ref"=>ref,"appearance"=>GroveEye.APP[2],
        "forward"=>aim[2],"right"=>aim[1],"distance"=>grove_norm(aim)))
    @test food["reach_seconds"]==2.
    @test acorn_reach_estimate!(LW.D("distance"=>LW.FOOD_PICKUP_REACH))["reach_seconds"]==0.
    @test !haskey(acorn_reach_estimate!(LW.D("distance"=>GroveEye.SURFACE_RANGE+1)),"reach_seconds")
    @test LW.configured_near_food(false,food,Dict())===nothing
    eye=LW.D("camera"=>(yaw=0.,),"delta"=>(0.,.5))
    @test !configured_acorn_goal!(eye,"npc_d",354,[food],true)
    @test !configured_acorn_goal!(eye,"npc_a",354,[food],true;enabled=true)
    @test configured_acorn_goal!(eye,"npc_d",354,[food],true;enabled=true)
    @test !configured_acorn_goal!(eye,"npc_d",355,[],true;enabled=true)
    @test !configured_acorn_goal!(eye,"npc_d",356,[food],true;enabled=true)
    arrival=LW.goal_arrival_state()
    LW.goal_arrival_update!(arrival,food,ref,1.,0)
    plan=LW.D("action"=>"walk","goal_arrival_target"=>ref,"question"=>"target_nearer")
    view=(range=GroveEye.SURFACE_RANGE,surface=GroveEye.approach_surface())
    @test LW.configured_food_stride!(plan,arrival,food,view,0.,.5,1,0)
    @test plan["food_stride"].stop<=LW.FOOD_PICKUP_REACH
    @test 0<plan["approach_span"]<=.5
    @test grove_norm(aim.-arrival["food_route"]["expected"])<grove_norm(aim)
    LW.configured_food_stride_result!(arrival,0,(0.,0.),"blocked",LW.D("energy"=>-.1))
    @test arrival["food_route"]["trial"]["H"]>0 && arrival["H"]==0.
    tracks=GroveEye.Tracks([(2,1.2,1.)],Dict(ref=>aim))
    food_fixate!(eye,tracks,354,arrival["entries"],ref)
    look=acorn_follow_request!(eye,arrival,355)
    @test look.point==aim.-eye["delta"]
    @test acorn_follow_request!(eye,arrival,355)===nothing
    empty!(tracks.seen)
    peer=LW.D("ref"=>1,"distance"=>3.)
    frame=(visible=Any[peer],coverage="complete")
    function photo(parts)
        image=GroveCam.capture(GROVE_MESH,(0.,0.),look.yaw,parts;GROVE_FOVEA.width,
            GROVE_FOVEA.hfov,look.down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
        (;image,look.down,GROVE_FOVEA.hfov)
    end
    tree=grove_tree((0.,look.point[2]+.78);stock=1)
    @test acorn_reobserve!(frame,tracks,look,photo(tree.bare),0.)===frame
    @test isempty(tracks.seen)
    shifted=merge(look,(point=(1.,look.point[2]),))
    @test acorn_reobserve!(frame,tracks,shifted,photo(tree.crop),0.)===frame
    updated=acorn_reobserve!(frame,tracks,look,photo(tree.crop),90.)
    @test last(updated.visible)===peer
    @test first(updated.visible)["ref"]==ref && first(updated.visible)["right"]<0
    @test length(tracks.points)==1 && haskey(tracks.seen,ref)
end

@testset "Approach follows measured pixels past a turn or a stride" begin
    plant=GroveEye.plant_parts((x=0.,z=1.,appearance="red_berry_cluster"))
    balls=vcat(plant.bare,plant.crop)
    function sweep!(tracks,position,heading)
        images=ntuple(i->grove_photo(GROVE_MESH,balls,position,heading+(i==1 ? -45. : 45.)).image,2)
        GroveEye.edibles!(tracks,GroveEye.decode(images),position,heading)
    end
    for (position,heading) in (((0.,.25),150.),((0.,1.5),0.))
        tracks=GroveEye.Tracks()
        ref=only(sweep!(tracks,(0.,0.),0.).visible)["ref"]
        eye=LW.D("camera"=>(yaw=0.,),"delta"=>position)
        food_fixate!(eye,tracks,12,4,ref)
        aim=eye["camera"].pursuit
        @test (aim.east,aim.north)==tracks.seen[ref]
        frame=sweep!(tracks,position,heading)
        @test isempty(frame.visible)
        arrival=LW.D("mode"=>"approach","entries"=>4,"target"=>ref)
        @test food_look_request!(copy(eye),tracks,arrival,14,heading)===nothing
        @test food_look_request!(copy(eye),tracks,arrival,13,grove_angle((aim.east,aim.north).-position))===nothing
        for change in (("mode"=>"search"),("entries"=>5),("target"=>ref+1))
            @test food_look_request!(copy(eye),tracks,merge(arrival,LW.D(change)),13,heading)===nothing
        end
        look=food_look_request!(eye,tracks,arrival,13,heading)
        @test look.yaw≈grove_angle((aim.east,aim.north).-position)
        @test abs(mod(look.yaw-heading+180,360)-180)>90
        @test food_look_request!(eye,tracks,arrival,13,heading)===nothing
        function expose(parts)
            down=look.down
            hfov=GroveEye.PANEL.hfov
            image=GroveCam.capture(GROVE_MESH,position,look.yaw,parts;
                width=last(GroveEye.WIDTHS),hfov,down,eye=GroveEye.EYE,far=GroveEye.PANEL.far)
            (;image,down,hfov)
        end
        prior=copy(tracks.points)
        @test food_look_merge!(frame,tracks,expose(plant.bare),look,heading)===frame
        @test isempty(tracks.seen) && tracks.points==prior
        found=food_look_merge!(frame,tracks,expose(balls),look,heading)
        fruit=only(found.visible)
        @test fruit["ref"]==ref && fruit["forward"]<0
        @test all(isapprox.(grove_turn((fruit["right"],fruit["forward"]),heading),tracks.seen[ref]))
        food_fixate!(eye,tracks,13,4,ref)
        @test food_look_request!(eye,tracks,arrival,14,heading)===nothing
    end
end

@testset "One gaze attraction, with obstacle deflection and feasible fallback" begin
    a="npc_b"
    eye=ACORN_EYES[a]=LW.D("camera"=>(yaw=0.,))
    tracks=GroveEye.Tracks([(2,0.,2.)],Dict(0=>(.6,1.8)))
    food_fixate!(eye,tracks,0,1,0)
    camera=eye["camera"]
    goal=LW.D("ref"=>0,"forward"=>2.,"right"=>0.,"distance"=>2.)
    plan=LW.D("action"=>"walk","method"=>"step_0","direction"=>2,
        "goal_arrival_target"=>0,"question"=>"target_nearer")
    angle=atand(.6,1.8)
    @test food_step_angle(camera,plan,goal)≈angle
    @test food_step_angle(camera,merge(plan,LW.D("question"=>"target_observed","method"=>"goal_arrival:food")),goal)≈angle
    @test food_step_angle(camera,plan,merge(goal,LW.D("ref"=>1)))===nothing
    @test food_step_angle(camera,merge(plan,LW.D("action"=>"scan")),goal)===nothing
    @test food_step_angle(camera,merge(plan,LW.D("question"=>"route")),goal)===nothing
    @test food_step_angle((yaw=0.,),plan,goal)===nothing
    w=(positions=Dict(a=>(0.,0.)),inventory=Dict(a=>0),bodies=Dict(a=>LW.Body(10.,0.,100.,0.)),
        obstacles=LW.RDLMigrationProbe.Circle[])
    yaw=Dict(a=>0.)
    obstacles=LW.D("coverage"=>"complete","output_limited"=>false,"items"=>LW.D[])
    walk=copy(plan)
    @test food_step!(walk,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test walk["approach_angle"]≈angle
    plain=copy(plan)
    @test LW.steer_structure!(plain,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test plain["approach_angle"]==0
    push!(obstacles["items"],LW.D("right"=>.55,"forward"=>.6))
    turn=copy(plan)
    @test food_step!(turn,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test turn["structure_groups"]==1 && turn["approach_angle"]<angle
    @info "gaze steering (degrees)" support=plain["approach_angle"] neck=angle clear=walk["approach_angle"] obstacle=turn["approach_angle"]
    push!(w.obstacles,LW.RDLMigrationProbe.Circle(0.,.36,.14))
    @test !food_step!(plan,goal,obstacles,nothing,w,a,yaw,p->1.)
    @test !haskey(plan,"approach_angle") && plan["direction"]==2
    @test goal["right"]==0. && goal["distance"]==2.
    acorn_reset!()
end
