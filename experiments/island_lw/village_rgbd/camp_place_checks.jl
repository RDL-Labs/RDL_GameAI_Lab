# Truth in this file is only for constructing the camera fixture and for
# evaluating a decision after it is recorded. Never give the radius to recall.
function check_place(world,home,mesh,memories,trials)
    controls=NamedTuple[]
    @testset "Personal place evidence and movement" begin
        id=first(PairIds)
        memory=memories["walk"][id]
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
                patches=place_patches(pic.images)
                flame=PairEyes.camp(pic.obs)
                cold=place_observe!(fresh(),flame,patches).record
                tracked=fresh()
                place_observe!(tracked,hearth,blank)
                place_move!(tracked,1,dx,dz+1,yaw)
                moved=place_observe!(tracked,flame,patches).record
                push!(controls,(label="exterior",angle,yaw,cold,moved))
            end
        end
        exterior=filter(c->c.label=="exterior",controls)
        @test !isempty(exterior)
        @test all(c->c.cold.state!="inside" && c.moved.state=="outside",exterior)
        # At the initial back-to-back pose neither actor can rely on a
        # current flame or a retained location from the first day.
        for trial in trials
            hasproperty(trial,:place_mode) && trial.name=="away" || continue
            for (id,person) in zip(PairIds,first(trial.frames).people)
                @test person.place.flame===nothing && person.place.previous===nothing
                if trial.place_mode=="walk" && !isempty(memories["walk"][id])
                    @test person.place.scene!==nothing && person.place.state=="inside"
                    @test person.place.distance≈person.place.scene
                elseif person.place.scene===nothing
                    @test person.place.state=="unknown"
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
                if trial.place_mode=="new" || isempty(memories[trial.place_mode][id])
                    @test place.scene===nothing
                end
                @test p.action!="walk" || place.state=="inside"
                @test place.scene===nothing || place.matched>=2
                if place.flame===nothing && place.scene===nothing && place.previous===nothing
                    @test place.state=="unknown" && !place.near
                    @test !(p.action in ("offer","accept","counter","decline","walk"))
                end
            end
        end
    end
    controls
end
