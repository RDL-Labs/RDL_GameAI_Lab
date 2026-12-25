include("mb_exploration_relation_checks.jl")

function observed_shape(label,angle;tier=0)
    D("key"=>"cue:shape:$label:$angle","kind"=>"shape","label"=>label,"angle"=>angle,
      "distance"=>5.,"source"=>"ob:3000000:a","tier"=>tier,"approach"=>true)
end

function recalled_shapes(map,shapes,family,H;now=3_000_000,movement=move,stats=cue_stats())
    pool=(items=shapes,dropped=0)
    angle=family=="food" ? food_sighting_bearing(map) : nothing
    activation=mb_cue_activation(map,pool,movement,family,H,2.,now,stats;food_angle=angle,ground=true)
    options=cue_candidates!(stats,pool,movement,H,2.;activation)
    angle===nothing || food_sighting_project!(map,options;angle)
    mb_search_frontier_project!(map,options,family,nothing,movement,now;cue_evidence=activation.frontier)
end

@testset "goal-linked landmarks open before action rows are constructed" begin
    map,_,_=goal_cue_fixture()
    brown=observed_shape("brown",0.)
    gray=observed_shape("gray",45.)
    unrelated=observed_shape("other",-45.)
    shapes=[unrelated,gray,brown]
    original=deepcopy(shapes)
    stats=cue_stats() # same fields as the checkpoint before activation
    chosen=only(recalled_shapes(map,shapes,"home",0.;stats))
    @test chosen["cue_label"]=="brown"
    @test chosen["priority"]==SEARCH_ACTION_BASE.walk+chosen["mb_goal_cue"]["gain"]
    @test stats["activation"]["home"]["eligible"]==3
    @test sum(stats["offered"])==map["goal_cues"]["offered"]==1
    @test map["goal_cues"]["selected"]==0
    @test map["recognition"]["retrieval"]["calls"]==1
    @test [p["cue_label"] for p in recalled_shapes(map,shapes,"home",3.)]==["gray","brown"]
    @test [p["cue_label"] for p in recalled_shapes(map,shapes,"home",4.)]==["other","gray","brown"]
    @test shapes==original

    # No home attraction on a food search. A sighting of the selected food
    # to the right changes retrieval for food only.
    @test length(recalled_shapes(map,shapes,"food",0.))==3
    mb_search_frontier!(mb_search_resistance_state!(map))
    map["acquisition"]=D("choice"=>D("technique"=>"pickup","ref"=>7),
        "sightings"=>Dict(7=>D("right"=>4.,"forward"=>4.)))
    food=only(recalled_shapes(map,shapes,"food",0.))
    @test food["cue_label"]=="gray"
    @test food["priority"]≈SEARCH_ACTION_BASE.walk+FOOD_SIGHTING_RULES.confidence
    @test !haskey(food,"mb_goal_cue")
    @test only(recalled_shapes(map,shapes,"home",0.))["cue_label"]=="brown"
    @test length(recalled_shapes(map,shapes,"home",0.;now=4_000_000))==3
    empty!(map["edges"])
    @test length(recalled_shapes(map,shapes,"home",0.))==3
    @test isempty(recalled_shapes(map,Any[],"home",0.))
end

@testset "selected source and outbound links belong to their own goal" begin
    map,_,_=goal_cue_fixture()
    shapes=[observed_shape("other",-45.),observed_shape("brown",0.)]
    now=3_000_000
    food_chunk=deepcopy(only(values(map["chunks"])))
    food_chunk["goal"]="food";food_chunk["food_ref"]=7
    map["chunks"]["test:food"]=food_chunk
    mb_search_frontier!(mb_search_resistance_state!(map))
    map["acquisition"]=D("choice"=>D("technique"=>"pickup","ref"=>7),
        "sightings"=>Dict(7=>D("right"=>0.,"forward"=>8.)))
    food=only(recalled_shapes(map,shapes,"food",0.))
    @test food["mb_goal_cue"]["goal"]=="food"
    @test food["priority"]==SEARCH_ACTION_BASE.walk+food["mb_goal_cue"]["gain"]
    map["acquisition"]["choice"]["ref"]=8
    @test length(recalled_shapes(map,shapes,"food",0.))==2

    # The outbound relation can be recalled without any successful return.
    fresh=mb_map_state("a";chunks=true)
    fresh["navigation_mode"]="goal_cues";fresh["exploration_relations_enabled"]=true
    mb_observe!(fresh,chunk_view(now,"far"),now;home=true)
    step=D("action"=>"walk","direction"=>2,"purpose_family"=>"food","cue_kind"=>"shape",
        "cue_label"=>"brown","cue_angle"=>0.,"cue_distance"=>5.,"method"=>"cue:test")
    mb_record!(fresh,step,"performed",.01,now;turn=0.,distance=.5)
    home=only(recalled_shapes(fresh,shapes,"home",0.))
    @test home["cue_label"]=="brown"
    @test home["priority"]==SEARCH_ACTION_BASE.walk+log1p(home["mb_outbound_home"])
    @test fresh["exploration_relations"]["offered"]==1
    @test length(recalled_shapes(fresh,shapes,"food",0.))==2
end

@testset "rank before capacity; retain uncertainty, feasibility and equal evidence" begin
    map,_,_=goal_cue_fixture()
    brown=observed_shape("brown",0.;tier=1)
    others=[observed_shape("unknown-$i",0.) for i in 1:OBSERVED_CUE_LIMIT]
    cue=only(recalled_shapes(map,[others;brown],"home",0.))
    @test cue["cue_label"]=="brown" && cue["cue_uncertain"]
    @test length(recalled_shapes(map,[others;brown],"food",0.))==OBSERVED_CUE_LIMIT
    @test isempty(recalled_shapes(map,[brown],"home",0.;movement=D("energy"=>D("rows"=>Any[]))))
    blocked=only(recalled_shapes(map,[brown],"home",3.;movement=D("energy"=>D("rows"=>Any[]))))
    @test blocked["action"]=="scan" && !haskey(blocked,"mb_goal_cue")
    obs=chunk_view(3_000_000,"far";partial=true)
    partial=observed_cues(obs,nothing,nothing,move,nothing,obs["source"];level=0,goal_recall=true)
    @test only(recalled_shapes(map,partial.items,"home",0.))["cue_uncertain"]
end

@testset "the next patch guides exploration before projection, never home" begin
    map,_,_=goal_cue_fixture()
    map["acquisition"]=D("choice"=>D("technique"=>"explore"))
    movement=merge(move,D("food_coverage"=>"complete"))
    shapes=[observed_shape("brown",0.),observed_shape("gray",45.)]
    resistance=mb_search_resistance_state!(map)
    grid=mb_search_frontier!(resistance)
    both=recalled_shapes(map,shapes,"food",0.;movement)
    @test length(both)==2
    first_cell=first(both)["mb_search_resistance"]["cell"]
    second_cell=last(both)["mb_search_resistance"]["cell"]
    @test first_cell!=second_cell
    grid["cells"][first_cell]=D("seen"=>2.,"scene"=>map["current"].key)
    unknown=only(recalled_shapes(map,shapes,"food",0.;movement))
    @test unknown["cue_label"]=="gray"
    @test unknown["priority"]==last(both)["priority"]
    @test resistance["projected"]==3 && resistance["selected"]==0
    @test only(recalled_shapes(map,shapes,"home",0.;movement))["cue_label"]=="brown"
    grid["cells"][second_cell]=D("seen"=>2.,"scene"=>nothing)
    @test length(recalled_shapes(map,shapes,"food",0.;movement))==2
    resistance["effort"][map["current"].key]=4.
    @test length(recalled_shapes(map,shapes,"food",0.;movement))==2 # old scene-wide history
    grid["cells"][first_cell]["food_place"]=mb_search_place()
    forecast_difference!(grid["cells"][first_cell]["food_place"]["balance"],4.,0.)
    @test only(recalled_shapes(map,shapes,"food",0.;movement))["cue_label"]=="gray"
    wider=recalled_shapes(map,shapes,"food",3.;movement)
    @test length(wider)==2
    @test first(wider)["priority"]≈last(wider)["priority"]-log1p(4.)
    @test length(recalled_shapes(map,shapes,"food",0.))==2 # no coverage
end
