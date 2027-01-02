using Test
include("tree_day_hooks.jl")
include("far_exploration.jl")
include("tree_day.jl")

# Camera and movement fixture only. Two different background surfaces
# support a pose. The centre tree falls in the overlap of both panels.
function day_test_images()
    mesh=GroveCam.Mesh(GroveCam.Face[],GroveCam.Node[])
    parts=GroveCam.Ball[]
    for (seed,a) in enumerate((-30.,0.,30.))
        x,z=7 .* sincosd(a)
        plant=GroveEye.plant_parts((;x,z,appearance="brown_capped_ovoid",tree_seed=UInt64(seed)))
        append!(parts,plant.bare)
    end
    for (angle,color) in ((-60.,0x898686),(60.,0x4478cb))
        x,z=7 .* sincosd(angle)
        push!(parts,GroveCam.Ball(x,.55,z,.55,color))
    end
    panel=GroveEye.PANEL
    map((-panel.yaw,panel.yaw)) do yaw
        GroveCam.capture(mesh,(0.,0.),yaw,parts;width=last(GroveEye.WIDTHS),
            hfov=panel.hfov,down=panel.down,eye=GroveEye.EYE,far=panel.far)
    end
end

@testset "Same frame cannot confirm itself; earlier view survives in-place update" begin
    reset_tree_day!()
    actor=first(LW.IDS)
    map_state=LW.mb_map_state(actor)
    map_state["navigation_mode"]="goal_cues"
    move=LW.D("visible"=>LW.D[],
        "energy"=>LW.D("rows"=>[LW.D("cost"=>1.,"ref"=>string(i-1)) for i in eachindex(LW.ANGLES)]))
    images=day_test_images()
    # Reuse the trial's normal acorn capture and fan. Supply home evidence
    # for this unit test to exercise a goal link, never for a resident run.
    ACORN_EYES[actor]=LW.D("trees"=>LW.D[])
    ACORN_STATS[actor]=LW.D("tree_frames"=>0)
    for now in (0,GROVE_SECOND)
        raw=GroveEye.decode(images)
        tree_day_capture!(actor,now,images,0.)
        acorn_capture!(actor,images,raw,(0.,0.),0.)
        source="ob:$now:$actor"
        obs=GroveEye.features(raw,source,false)
        tree_day_observe!(map_state,obs,now;home=true,food=false)
        @test !any(f->haskey(f,"tree_view"),obs["features"])
        @test map_state["observations"]==1+now÷GROVE_SECOND
        frame=TREE_EXPOSURES[actor]
        @test length(frame.reading.trees)==3
        @test length(frame.reading.anchors)==2
        @test !isempty(recall_landmarks(map_state,"home"))
        @test isempty(recall_landmarks(map_state,"food"))
        pool=LW.observed_cues(obs,nothing,nothing,move,nothing,source;goal_recall=true)
        links=tree_day_links!(map_state,obs,pool,move,"home",now,nothing,nothing)
        if now==0
            @test links===nothing
        else
            @test !isempty(links)
            @test all(l->l["context"] && l["source"]==source,values(links))
            stats=LW.cue_stats()
            active=LW.mb_cue_activation(map_state,pool,move,"home",0.,2.,now,stats;shape_links=links)
            candidates=LW.cue_candidates!(stats,pool,move,0.,2.;activation=active)
            linked=filter(p->get(get(p,"mb_goal_cue",LW.D()),"kind",nothing)=="tree_view",candidates)
            @test !isempty(linked)
            @test all(p->p["action"]=="walk" && p["mb_goal_cue"]["gain"]>0,linked)
            # Exercise the counters with a test choice, not a forced resident action.
            tree_day_choice!(actor,now,"home",candidates,first(linked))
            report=TREE_DAY_STATS[actor]
            @test report[:cue_checks]==report[:multi_checks]==report[:recalls]==2
            @test report[:in_bin]>=report[:complete]>=report[:one_patch]>=report[:one_stem]>=report[:recalls]
            @test report[:inspected]==0
            @test report[:offered]==report[:context_offered]==length(linked)
            @test report[:selected]==report[:context_selected]==length(TREE_DAY_CHOICES)==1
            @test report[:no_reference]==1 && report[:references]==report[:home_refs]>0
            @test report[:distinct]>=report[:projected]>=report[:offered]
        end
    end
    reset_tree_day!()
    @test isempty(TREE_EXPOSURES) && isempty(TREE_DAY_CHOICES) && all(iszero,values(TREE_DAY_STATS[actor]))
end
