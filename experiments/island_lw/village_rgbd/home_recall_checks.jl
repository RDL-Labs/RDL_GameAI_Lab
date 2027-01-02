using Test
include("night_return.jl")

function recall_fixture(parts)
    fan=fill(Inf,13,3)
    colors=zeros(UInt32,13,3)
    beacons=VillageEyes.Cluster[]
    for p in parts
        if p.rgb==VillageEyes.TORCH_FLAME
            push!(beacons,VillageEyes.Cluster(5,real(p.point),imag(p.point),1,abs(p.point)))
        else
            i=round(Int,p.bearing/15)+7
            fan[i,1]=abs(p.point)
            colors[i,1]=p.rgb
        end
    end
    (;fan,colors,beacons,dark=true,clusters=VillageEyes.Cluster[])
end
new_viewer(anchors)=HomeObserver(anchors,"position")
@testset "Unseen is unknown. Neither an isolated light nor an ambiguous pair fixes a pose" begin
    lamp=VillageEyes.TORCH_FLAME
    anchors=[HomeAnchor(lamp,-2im,.8),HomeAnchor(lamp,3+0im,.3)]
    parts=[HomeFragment(a.rgb,a.point+6im,atand(real(a.point),imag(a.point)+6)) for a in anchors]
    viewer=new_viewer(anchors)
    for visible in (HomeFragment[],parts[1:1],parts)
        state=home_estimate!(viewer,visible,nothing,0.)
        @test !state.prior && iszero(state.near) && state.fit===nothing
        @test !viewer.motion["known"]
    end
    @test isempty(home_anchors([(0.,recall_fixture(parts))]))
    @test isempty(home_fragments(recall_fixture([HomeFragment(VillageLight.SHAPE_ONLY,3im,0.)])))
end

@testset "Personal location, egomotion and local evidence" begin
    anchors=[HomeAnchor(0xaa1234,-2+0im,.75),HomeAnchor(0x33ab42,2+0im,.4)]
    parts=[HomeFragment(a.rgb,a.point+4im,0.) for a in anchors]
    owner=new_viewer(anchors)
    state=home_estimate!(owner,parts,nothing,0.)
    @test !state.prior && state.near>0 && length(state.fit.pairs)==2
    @test owner.motion["forward"]≈4. && owner.motion["anchors"]==0
    place_move!(owner,1,0.,1.,90.)
    gap=home_estimate!(owner,HomeFragment[],nothing,90.)
    @test gap.prior && gap.near>state.near
    @test isempty(gap.fit.pairs) && iszero(gap.fit.support)
    @test owner.motion["right"]≈-3.
    before=copy(owner.motion)
    glimpse=home_estimate!(owner,[HomeFragment(anchors[2].rgb,-3+2im,0.)],nothing,0.)
    @test length(glimpse.fit.pairs)==1 && owner.motion==before
    @test isempty(home_estimate!(owner,[HomeFragment(anchors[2].rgb,3im,0.)],nothing,0.).fit.pairs)
    home_estimate!(owner,HomeFragment[],LW.D("forward"=>2.,"right"=>1.),0.)
    @test owner.motion["forward"]==2. && owner.motion["right"]==1.
end

@testset "Home recall orders the candidates without changing action scores" begin
    actor=first(LW.IDS)
    anchors=[HomeAnchor(VillageEyes.TORCH_FLAME,-4+0im,.1),HomeAnchor(VillageEyes.TORCH_FLAME,1+0im,.8)]
    parts=[HomeFragment(a.rgb,a.point+10im,atand(real(a.point),10.)) for a in anchors]
    obs=recall_fixture(parts)
    move=LW.D("visible"=>LW.D[],"energy"=>LW.D("rows"=>[
        LW.D("cost"=>1.,"ref"=>string(i-1)) for i in eachindex(LW.ANGLES)]))
    map=LW.mb_map_state(actor)
    map["navigation_mode"]="goal_cues"
    source="ob:0:$actor"
    frame=VillageEyes.features(obs,source,false)
    pool=LW.observed_cues(frame,nothing,nothing,move,nothing,source;goal_recall=true)
    # Higher tiers may also contain the arrangement of both lights.
    @test count(c->c["kind"]=="light",pool.items)==2 && frame["coverage"]=="partial"
    lesson=Dict(a=>copy(anchors) for a in LW.IDS)
    function options(h,ranks)
        stats=LW.cue_stats()
        active=LW.mb_cue_activation(map,pool,move,"home",h,2.,0,stats;place_recall=ranks)
        LW.cue_candidates!(stats,pool,move,h,2.;activation=active)
    end
    baseline=options(0.,nothing)
    @test length(baseline)==2
    for mode in ("scene","position")
        reset_home_recall!(lesson,mode)
        owner=HOME_OBSERVERS[actor]
        @test !owner.motion["known"] && owner.view===nothing
        home_picture!(actor,0,obs,(0.,0.),0.)
        @test isempty(home_recall!(actor,0,"home",pool))
        @test home_recall!(actor,0,"food",pool)===nothing
        fit=HomeFit(10im,1.,1.98,[(1,1,1.),(2,2,.98)])
        owner.view=merge(owner.view,(;fit,audit=merge(owner.view.audit,(near=.7,prior=true))))
        ranks=home_recall!(actor,0,"home",pool)
        selected=only(options(0.,ranks))
        @test selected==baseline[mode=="scene" ? 1 : 2]
        @test owner.view.audit.reordered==(mode=="position")
        @test options(3.,ranks)==baseline
        @test !HOME_OBSERVERS[last(LW.IDS)].motion["known"]
        @test frame["coverage"]=="partial" && map["current"]===nothing
    end
    reset_home_recall!(nothing,"off")
    @test isempty(HOME_OBSERVERS)
end

@testset "Location residuals, competing explanations and unobserved fragments" begin
    anchors=[HomeAnchor(0xaa1234,-2+0im,.75),HomeAnchor(0x33ab42,2+0im,.4)]
    scene_at(p)=[HomeFragment(a.rgb,a.point+p,0.) for a in anchors]
    owner=HomeObserver(anchors,"position_h")
    beliefs=owner.beliefs
    first_view=scene_at(4im)
    conflicting=scene_at(10im)
    home_estimate!(owner,first_view,nothing,0.)
    primary=beliefs.active
    @test iszero(location_H(primary))
    choice=home_estimate!(owner,conflicting,nothing,0.)
    @test 0<location_H(primary)<1 && beliefs.active===primary
    @test isempty(choice.fit.pairs) # no near from A + matches from B
    first_H=location_H(primary)
    for missing in (HomeFragment[],conflicting[1:1])
        home_estimate!(owner,missing,nothing,0.)
        @test beliefs.review.event=="unknown" && location_H(primary)==first_H
    end
    home_estimate!(owner,first_view,nothing,0.)
    @test location_H(primary)<first_H
    # Corroboration cannot pre-pay a future miss.
    home_estimate!(owner,first_view,nothing,0.)
    home_estimate!(owner,conflicting,nothing,0.)
    @test location_H(primary)≈first_H
    for _ in 1:8
        beliefs.active===primary || break
        home_estimate!(owner,conflicting,nothing,0.)
    end
    @test beliefs.active!==primary && beliefs.previous===primary
    @test beliefs.review.relative<0<beliefs.review.advantage
    @test location_H(beliefs.active)==0 && location_H(primary)>0
    @test location_origin(owner.motion)≈10im
    outstanding=location_H(primary)
    other=beliefs.active
    home_estimate!(owner,first_view,nothing,0.)
    @test beliefs.review.recalled && location_H(other)>0
    @test location_H(primary)<outstanding
    home_estimate!(owner,HomeFragment[],LW.D("forward"=>4.,"right"=>0.),0.)
    @test beliefs.active===primary && owner.motion["anchors"]==1
    @test location_origin(owner.motion)==4im && beliefs.review.event=="hearth"
    @test location_H(other)>0

    control=HomeObserver(anchors,"continuity")
    home_estimate!(control,first_view,nothing,0.)
    for _ in 1:8
        home_estimate!(control,conflicting,nothing,0.)
    end
    @test location_H(control.beliefs.active)>first_H
    @test location_origin(control.motion)==4im
    @test control.beliefs.review.advantage==control.beliefs.review.relative
end

@testset "A repeated sample cannot move or charge the same position twice" begin
    actor=first(LW.IDS)
    anchors=[HomeAnchor(0xaa1234,-2+0im,.75),HomeAnchor(0x33ab42,2+0im,.4)]
    reset_home_recall!(Dict(a=>anchors for a in LW.IDS),"position_h")
    owner=HOME_OBSERVERS[actor]
    home_estimate!(owner,[HomeFragment(a.rgb,a.point+4im,0.) for a in anchors],nothing,0.)
    obs=recall_fixture([HomeFragment(a.rgb,a.point+im*(2/tand(15)),sign(real(a.point))*15.)
        for a in anchors])
    home_picture!(actor,1,obs,(0.,1.),0.)
    current=owner.view
    charged=location_H(owner.beliefs.active)
    @test charged>0
    home_picture!(actor,1,obs,(0.,1.),0.)
    @test current===owner.view && location_origin(owner.motion)≈3im
    @test location_H(owner.beliefs.active)==charged
    home_picture!(actor,2,recall_fixture(HomeFragment[]),(0.,0.),90.)
    @test location_origin(owner.motion)≈-3.
    @test location_H(owner.beliefs.active)==charged
    @test HOME_OBSERVERS[last(LW.IDS)].beliefs.active!==owner.beliefs.active
    reset_home_recall!(nothing,"off")
end

@testset "Position support is the tolerance for that hypothesis's H" begin
    anchors_at(weight)=[HomeAnchor(0xaa1234,-2+0im,weight),HomeAnchor(0x33ab42,2+0im,weight),
                        HomeAnchor(0x66cc99,3im,weight)]
    weak=HomeObserver(anchors_at(.2),"binding_h")
    strong=HomeObserver(anchors_at(.8),"binding_h")
    parts_at(p)=[HomeFragment(a.rgb,a.point+p,0.) for a in weak.anchors]
    original=parts_at(4im)[1:2]
    conflict=parts_at(10im)[1:2]
    for observer in (weak,strong)
        home_estimate!(observer,original,nothing,0.)
        @test location_H(observer.beliefs.active)==0
        @test observer.beliefs.review.R≈2*observer.anchors[1].binding
        before=observer.beliefs.review.R
        home_estimate!(observer,original,nothing,0.)
        @test observer.beliefs.review.R==before
        home_estimate!(observer,conflict,nothing,0.)
    end
    wr=weak.beliefs.review
    sr=strong.beliefs.review
    @test wr.evidence.after≈sr.evidence.after
    @test wr.prior_R<wr.evidence.after<sr.prior_R
    @test wr.prior_effective==0 && wr.changed && wr.H==0
    @test sr.prior_effective>0 && !sr.changed && sr.effective≈sr.R-sr.H
    @test wr.relative<0<wr.advantage
    @test location_origin(weak.motion)==10im && location_origin(strong.motion)==4im
    @test location_effective(weak.beliefs.previous)==0
    # Positive evidence can relight a prior estimate without inheriting the other H.
    home_estimate!(weak,original,nothing,0.)
    @test weak.beliefs.review.recalled && weak.beliefs.active.id==wr.prior_id
    @test weak.beliefs.review.effective>0
    # Evidence from an additional fragment strengthens the incumbent.
    home_estimate!(strong,parts_at(4im),nothing,0.)
    @test strong.beliefs.review.R≈2.4 && strong.beliefs.review.H<sr.H
    @test location_effective(1.,1.)==0 && location_effective(.2,.5)==0
    kept=strong.beliefs.active
    for _ in 1:8
        strong.beliefs.active===kept || break
        home_estimate!(strong,conflict,nothing,0.)
    end
    @test strong.beliefs.active!==kept && strong.beliefs.previous===kept
end

@testset "Dormant position retains its history but supplies no cue matches" begin
    anchors=[HomeAnchor(0xaa1234,-2+0im,.2),HomeAnchor(0x33ab42,2+0im,.2)]
    parts=[HomeFragment(a.rgb,a.point+4im,0.) for a in anchors]
    owner=HomeObserver(anchors,"binding_h")
    home_estimate!(owner,parts,nothing,0.)
    held=owner.beliefs.active
    LW.forecast_difference!(held.balance,location_R(held),0.)
    hidden=home_estimate!(owner,parts[1:1],nothing,0.)
    @test hidden.fit===nothing && hidden.near==0 && owner.motion["known"]
    @test owner.beliefs.review.effective==0 && location_H(held)==location_R(held)
    @test owner.beliefs.review.event=="unknown"
    recovered=home_estimate!(owner,parts,nothing,0.)
    @test owner.beliefs.active===held && location_effective(held)>0
    @test recovered.near>0 && length(recovered.fit.pairs)==2
    # A direct hearth observation is still a measurement, not a synthesized cue.
    home_estimate!(owner,HomeFragment[],LW.D("forward"=>1.,"right"=>0.),0.)
    @test owner.beliefs.review.event=="hearth" && owner.beliefs.review.effective>0
    @test location_origin(owner.motion)==1im && owner.motion["anchors"]==1
end

@testset "Only observable missing landmarks can contradict a location" begin
    torch=HomeAnchor(VillageEyes.TORCH_FLAME,0im,.6,1/128)
    wall=HomeAnchor(0xabcdef,0im,.6)
    empty_scene=recall_fixture(HomeFragment[])
    cue(anchor,point=4im,parts=HomeFragment[])=expected_home_cue(anchor,point,empty_scene,parts,64)
    @test cue(torch)==(:light,2/3)
    @test cue(HomeAnchor(torch.rgb,torch.point,torch.binding))==(:unresolved,0.)
    @test cue(wall)==(:unresolved,0.)
    @test cue(torch,-4im)==(:outside,0.)
    @test cue(torch,im*(PLACE_OPTICS.range+1))==(:outside,0.)
    @test cue(torch,4im,[HomeFragment(torch.rgb,7im,0.)])==(:ambiguous,0.)
    empty_scene.fan[7,1]=.3
    @test cue(torch)==cue(wall)==(:occluded,0.)
    empty_scene.fan[7,1]=6.
    empty_scene.colors[7,1]=VillageLight.SHAPE_ONLY
    @test cue(wall)==(:unresolved,0.)
    empty_scene.colors[7,1]=wall.rgb
    @test cue(wall)==(:ambiguous,0.)
    empty_scene.colors[7,1]=0x296c57
    @test cue(wall)==(:surface,1.)
end

@testset "Rehearsal estimates angular area. A new position is not charged twice" begin
    picture=recall_fixture([HomeFragment(VillageEyes.TORCH_FLAME,4im,0.)])
    push!(picture.clusters,VillageEyes.Cluster(5,0.,1.,1,1.))
    lesson=home_anchors([(0.,picture)];panel_width=64)
    @test only(lesson).point==3im
    @test only(lesson).light_area==16/64^2
    actor="npc_b"
    owner=HOME_OBSERVERS[actor]=HomeObserver(lesson,"binding_h")
    try
        blank=recall_fixture(HomeFragment[])
        home_picture!(actor,0,blank,(0.,0.),0.;panel_width=64)
        @test !owner.motion["known"] && iszero(location_H(owner.beliefs.active))
        owner.rotation=1.0+0.0im
        push!(blank.clusters,only(picture.clusters))
        home_picture!(actor,1,blank,(0.,0.),0.;panel_width=64)
        @test owner.beliefs.review.event=="hearth"
        @test !hasproperty(owner.beliefs.review,:omission) && iszero(location_H(owner.beliefs.active))
        empty!(blank.clusters)
        owner.rotation=1.0+0.0im
        home_picture!(actor,2,blank,(0.,0.),0.;panel_width=64)
        @test owner.beliefs.review.omission.added>0
    finally
        empty!(HOME_OBSERVERS)
    end
end

@testset "One absence per anchor and hypothesis, refreshed by seeing it again" begin
    actor="npc_b"
    torch=HomeAnchor(VillageEyes.TORCH_FLAME,0im,.6,1/128)
    empty_scene=recall_fixture(HomeFragment[])
    visible=recall_fixture([HomeFragment(torch.rgb,4im,0.)])
    function fixture(width)
        owner=HomeObserver([torch],"binding_h")
        HOME_OBSERVERS[actor]=owner
        owner.motion["known"]=true
        owner.motion["forward"]=4.
        owner.motion["uncertainty"]=width
        owner.rotation=1.0+0.0im
        owner.beliefs.active.links[1]=torch.binding
        owner
    end
    try
        owner=fixture(0.)
        held=owner.beliefs.active
        home_picture!(actor,0,empty_scene,(0.,0.),0.)
        @test iszero(location_H(held))
        home_picture!(actor,1,empty_scene,(0.,0.),0.;panel_width=64)
        charged=location_H(held)
        @test 0<charged<location_R(held)
        @test owner.beliefs.review.omission.added≈charged
        @test owner.beliefs.review.effective≈torch.binding-charged
        for now in (1,2,3)
            home_picture!(actor,now,empty_scene,(0.,0.),0.;panel_width=64)
            @test location_H(held)==charged
        end
        home_picture!(actor,4,visible,(0.,0.),0.;panel_width=64)
        @test held.missed[1]==0 && location_H(held)==charged
        home_picture!(actor,5,empty_scene,(0.,0.),0.;panel_width=64)
        @test location_H(held)>location_R(held) && owner.beliefs.previous===nothing
        @test owner.view.audit.near==0 && owner.view.fit===nothing
        @test location_origin(owner.motion)==4im
        uncertain=fixture(12.)
        home_picture!(actor,1,empty_scene,(0.,0.),0.;panel_width=64)
        @test 0<location_H(uncertain.beliefs.active)<charged
        @test location_H(held)>charged
    finally
        empty!(HOME_OBSERVERS)
    end
end
