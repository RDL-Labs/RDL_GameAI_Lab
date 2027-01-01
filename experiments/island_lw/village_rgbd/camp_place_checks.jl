# Truth in this file is only for constructing the camera fixture and for
# evaluating a decision after it is recorded. Never give the radius to recall.
function check_place(world,home,mesh,memories,trials)
    controls=NamedTuple[]
    @testset "Personal place evidence and movement" begin
        id=first(PairIds)
        memory=memories["walk"][id].memory
        for people in values(memories)
            @test people[id]!==people[last(PairIds)]
        end
        fresh()=(memory=memory,motion=LW.home_distance_state())
        blank=empty(memory)
        owner=fresh()
        @test place_observe!(owner,nothing,blank).record.state=="unknown"
        one=Dict(0x0000aa00=>(-3.0+0im,1.))
        @test place_recall(one,one)===nothing
        @test place_recall(blank,one)===nothing
        # The same learned neighbourhood can be well recognised but
        # peripheral. A single repeated appearance supplies no pose.
        patch(rgb,x,z,n)=(;rgb,right=x,forward=z,height=1.,views=n)
        grove(z,n)=[patch(0x00955631,-2.,z,n),patch(0x0098644c,2.,z,n),
                    patch(0x004d9038,0.,z+1,n)]
        familiar=place_layout(grove(0.,40))
        nearby=place_area(familiar,place_layout(grove(0.,1)))
        fringe=place_area(familiar,place_layout(grove(10.,1)))
        fewer=place_area(place_layout(grove(0.,1)),place_layout(grove(0.,1)))
        @test nearby.certainty≈fringe.certainty
        @test nearby.familiarity>fringe.familiarity
        @test nearby.certainty>fewer.certainty
        @test length(nearby.colors)==3
        @test length(nearby.groups)==3 && nearby.relations==3
        # One connected crown spans more than the orientation baseline.
        # Even if its two ends can supply a rotation, it cannot be a scene.
        crown=[patch(0x0030815c+UInt32(k),k*PLACE_OPTICS.spread,0.,20) for k in 0:4]
        lone=place_layout(crown)
        @test length(lone.centers)==1
        @test !isnothing(place_recall(lone.compact,lone.compact))
        @test isnothing(place_area(lone,lone))
        @test isnothing(place_area(lone,place_layout(crown[[1,5]])))
        # Two similar trees, a stone and a wall. No object IDs in the input.
        scene=[patch(0x00955631,-3.,0.,40),patch(0x00955631,3.,0.,40),
               patch(0x0098644c,-2.,3.,40),patch(0x00613829,2.,4.,40)]
        layout=place_layout(scene)
        full=place_area(layout,place_layout(scene))
        @test length(full.groups)==4 && full.relations==6
        @test length(full.colors)==3
        turned=[patch(p.rgb,2-p.forward,3+p.right,1) for p in reverse(scene)]
        rotated=place_area(layout,place_layout(turned))
        @test length(rotated.groups)==4 && rotated.relations==6
        without_tree=place_area(layout,place_layout(scene[2:end]))
        @test length(without_tree.groups)==3 && without_tree.relations==3
        @test 0<without_tree.certainty<full.certainty
        # Hide part of one object: the relation is measured from common surfaces.
        wider=place_layout(vcat(scene,[patch(0x00714025,2.6,4.,40)]))
        @test place_area(wider,place_layout(scene)).certainty≈full.certainty
        rearranged=copy(scene)
        rearranged[3]=patch(scene[3].rgb,2.,4.,1)
        rearranged[4]=patch(scene[4].rgb,-2.,3.,1)
        changed=place_area(layout,place_layout(rearranged))
        @test changed===nothing || changed.certainty<full.certainty
        @test isnothing(place_area(familiar,place_layout([first(grove(0.,1))])))
        repeated=place_layout([patch(0x00955631,k,0.,10) for k in (-3.,3.)])
        @test length(only(values(repeated.pieces)))==2
        @test isnothing(place_area(repeated,repeated))
        spot=fresh()
        familiar_place=place_observe!(spot,nothing,blank;area=nearby)
        @test familiar_place.record.state=="inside" && !familiar_place.record.near
        @test isnothing(familiar_place.bearing) && isnothing(familiar_place.record.distance)
        @test !spot.motion["known"] && spot.motion["anchors"]==0
        @test place_observe!(spot,nothing,blank;area=fringe).record.state=="unknown"
        walk=place_neighborhood()
        place_neighborhood!(walk,(),1,0.,0.,45.)
        place_neighborhood!(walk,(),2,0.,1.,90.)
        place_neighborhood!(walk,(),3,0.,1.,0.)
        @test walk.offset[]≈1+1im
        # An earlier turn before the first flame cannot set the bearing.
        learner=place_learner()
        @test isnothing(place_learning_frame!(learner,0,nothing,0.,0.,30.))
        a=place_learning_frame!(learner,1,TradeD("forward"=>2.,"right"=>0.),0.,0.,60.)
        b=place_learning_frame!(learner,2,nothing,0.,1.,90.)
        @test learner.first_us[]==1 && learner.motion["anchors"]==1
        @test (2+1im-a.origin)*a.rotation≈(2im-b.origin)*b.rotation≈2-1im
        hearth=TradeD("forward"=>1.,"right"=>0.,"distance"=>1.)
        function sample(label,flame=nothing)
            estimate=place_observe!(owner,flame,blank).record
            push!(controls,(;label,estimate))
            estimate
        end
        @test sample("hearth",hearth).near
        place_move!(owner,0,0.,0.,180.)
        @test sample("turn").near
        place_move!(owner,1,0.,3.,0.)
        plaza=sample("away_from_hearth")
        @test plaza.state=="inside" && !plaza.near
        place_move!(owner,1,0.,3.,0.)
        @test place_observe!(owner,nothing,blank).record==plaza
        place_move!(owner,2,0.,4.,0.)
        @test sample("boundary").state=="unknown"
        place_move!(owner,3,0.,4.,0.)
        @test sample("beyond").state=="outside"
        @test sample("new_observation",hearth).near
        @test owner.motion["anchors"]==2
        @test place_observe!(fresh(),nothing,blank).record.state=="unknown"

        # Recover under a change of bearing, reject a single compact object.
        reference=Dict(0x0000aa00=>(-3.0+0im,1.),0x00bb0000=>(3.0+0im,1.),0x000000dd=>(0.0+3im,1.))
        rotated=Dict(rgb=>(im*p+1im,h) for (rgb,(p,h)) in reference)
        observed=(memory=reference,motion=LW.home_distance_state())
        first_view=place_observe!(observed,nothing,rotated)
        @test first_view.bearing≈1im
        @test first_view.record.near && first_view.record.matched==3
        @test place_observe!(observed,nothing,rotated).record==first_view.record
        @test place_observe!(observed,nothing,blank).record.near
        @test place_recall(reference,Dict(k=>(0.0im,1.) for k in keys(reference)))===nothing
        # A second place with precisely the same palette but a large range.
        distant=Dict(rgb=>(im*p+11im,h) for (rgb,(p,h)) in reference)
        @test place_observe!(observed,nothing,distant).record.state=="outside"
        @test place_boundary([(point=1im,width=1.),(point=15im,width=1.)],8.).state=="unknown"

        # Only the renderer gets coordinates. Test fresh views of the area
        # outside the village with and without an existing movement history.
        w=deepcopy(world.w)
        for angle in 0:45:315
            dx,dz=(2*PLACE_OPTICS.village).*sincosd(angle)
            w.positions[id]=home.+(dx,dz)
            LW.movement_clear(w,w.positions[id],w.positions[id],q->1.) || continue
            @test hypot(dx,dz)>world.camp_radius
            for yaw in (angle,angle+180)
                pic=pair_picture(mesh,(;w,yaw=Dict(id=>yaw)),id,0)
                flame=PairEyes.camp(pic.obs)
                cold=place_picture!(place_owner(memories["walk"][id]),flame,pic.images).record
                doors=place_picture!(place_owner(memories["doors"][id]),flame,pic.images).record
                tracked=place_owner(memories["walk"][id])
                place_observe!(tracked,hearth,blank)
                place_move!(tracked,1,dx,dz+1,yaw)
                moved=place_picture!(tracked,flame,pic.images).record
                peer=last(PairIds)
                other=deepcopy(world.w)
                other.positions[peer]=w.positions[id]
                other_pic=pair_picture(mesh,(w=other,yaw=Dict(peer=>yaw)),peer,0)
                doors_b=place_picture!(place_owner(memories["doors"][peer]),PairEyes.camp(other_pic.obs),
                    other_pic.images).record
                push!(controls,(label="exterior",angle,yaw,cold,doors,doors_b,moved))
            end
        end
        exterior=filter(c->c.label=="exterior",controls)
        @test !isempty(exterior)
        for c in exterior
            @test c.cold.state!="inside" && c.moved.state=="outside"
            @test !c.doors.near && !c.doors_b.near
        end
        # At the initial back-to-back pose neither actor can rely on a
        # current flame or a retained location from the first day.
        for trial in trials
            hasproperty(trial,:place_mode) && trial.name=="away" || continue
            for (id,person) in zip(PairIds,first(trial.frames).people)
                @test person.place.flame===nothing && person.place.previous===nothing
                if trial.place_mode=="walk" && !isempty(memories["walk"][id].memory)
                    @test person.place.scene!==nothing && person.place.state=="inside"
                    @test person.place.distance≈person.place.scene
                elseif trial.place_mode=="new"
                    @test person.place.state=="unknown"
                elseif person.place.scene===nothing
                    @test person.place.distance===nothing && !person.place.near
                end
            end
        end
        for trial in trials
            hasproperty(trial,:place_mode) || continue
            @test trial.request===nothing || first(trial.frames).people[1].place.near
            for frame in trial.frames,(id,p) in zip(PairIds,frame.people)
                place=p.place
                @test !place.near || (place.state=="inside" && place.distance<=LW.CAMP_TRADE_NEAR)
                @test place.inside+place.outside<=1+eps()
                @test !p.home_held
                @test place.flame===nothing || place.previous===nothing
                if trial.place_mode=="new" || isempty(memories[trial.place_mode][id].memory)
                    @test place.scene===nothing
                end
                if get(place,:area,nothing)!==nothing
                    area=place.area
                    @test 0<area.certainty<1 && 0<area.familiarity<=1
                    @test !isempty(area.colors) && allunique(area.colors)
                    @test length(area.groups)>=2 && allunique(area.groups)
                    @test 1<=area.relations<=binomial(length(area.groups),2)
                    @test all(k->checkbounds(Bool,memories[trial.place_mode][id].neighborhood.centers,k),area.groups)
                    @test all(rgb->haskey(memories[trial.place_mode][id].neighborhood.pieces,rgb),area.colors)
                end
                @test p.action!="walk" || place.state=="inside"
                @test place.scene===nothing || place.matched>=2
                if place.flame===nothing && place.scene===nothing && place.previous===nothing && get(place,:area,nothing)===nothing
                    @test place.state=="unknown" && !place.near
                    @test !(p.action in ("offer","accept","counter","decline","walk"))
                end
            end
        end
    end
    controls
end
