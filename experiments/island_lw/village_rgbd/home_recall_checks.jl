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
new_viewer(anchors)=HomeObserver(anchors,true,LW.home_distance_state(),nothing,nothing,nothing)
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
