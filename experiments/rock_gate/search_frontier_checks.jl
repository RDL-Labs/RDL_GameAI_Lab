using Test, JSON3, Serialization
include("../julia_migration/lw_integrated/native.jl")

@testset "food exploration beyond a landmark" begin
    map=mb_map_state("walker")
    map["acquisition"]=D("choice"=>D("technique"=>"explore"))
    move=D("food_coverage"=>"complete","visible"=>Any[])
    obs=D("coverage"=>"complete","features"=>[D("color"=>"brown","azimuth"=>[-5.,5.],
        "range_band"=>"near","distance"=>1.)])
    observe(t)=mb_observe!(map,merge(obs,D("source"=>"ob:$t:walker")),t)
    observe(0)
    scene=map["current"].key
    tree(angle)=D("method"=>"tree$angle","cue_kind"=>"shape","cue_label"=>"tree",
        "steering_angle"=>angle,"cue_distance"=>4.,"priority"=>2.,"action"=>"walk")
    scan()=D("method"=>"look","action"=>"scan","priority"=>2.)
    project(options,t)=mb_search_frontier_project!(map,options,"food",nothing,move,t)
    pair=project([tree(0.),tree(90.)],0)
    @test pair[1]["priority"]==pair[2]["priority"]
    @test pair[1]["mb_search_resistance"]["cell"]=="0,3"
    @test pair[2]["mb_search_resistance"]["cell"]=="3,0"
    @test project(deepcopy(pair),0)==pair
    function step!(plan,sec,fwd,turn;status="performed")
        receipt=D("action"=>plan["action"],"status"=>status,"after_us"=>sec*1_000_000,
            "forward"=>fwd,"right"=>0.,"yaw"=>turn)
        plan["purpose_family"]="food"
        mb_search_frontier_step!(map,receipt,plan)
        before=deepcopy(map["food_search_resistance"]["frontier"])
        mb_search_frontier_step!(map,receipt,plan)
        @test before==map["food_search_resistance"]["frontier"]
        observe(receipt["after_us"])
        prior=D("goal"=>"food","action"=>plan["action"],"status"=>status,"from"=>scene,
            "offset"=>0.,"distance"=>abs(fwd),"now"=>receipt["after_us"]-1_000_000)
        mb_search_resistance_observe!(map,move,obs,prior,receipt["after_us"];rho="fine")
    end
    # Walk to the known tree, scan, then look beyond it. The tree and
    # the area beyond it must have distinct keys.
    step!(pair[1],1,4.,0.)
    step!(only(project([scan()],1_000_000)),2,0.,0.)
    r=map["food_search_resistance"];grid=r["frontier"]
    @test haskey(grid["cells"],"0,2") && !haskey(grid["cells"],"0,3")
    onward=merge(tree(0.),D("cue_distance"=>nothing))
    step!(only(project([onward],2_000_000)),3,2.,0.)
    step!(only(project([scan()],3_000_000)),4,0.,180.)
    @test grid["cells"]["0,3"]["seen"]≈1+SEARCH_PLACE_RULES.pass
    # Return using only the received motion. No new search trial on the way.
    step!(D("action"=>"walk"),5,6.,-90.)
    @test mb_search_cell(grid)=="0,0" && grid["heading"]==90.
    @test !haskey(grid["cells"],"0,0")
    now=5_000_000
    options=project([tree(-90.),tree(0.),scan()],now)
    known,fresh,look=[p["mb_search_resistance"] for p in options]
    @test known["cell"]=="0,3" && fresh["cell"]=="3,0"
    @test known["unknown"]<fresh["unknown"]==1.
    @test known["effort"]==r["effort"][scene]>0
    @test known["penalty"]≈log1p(r["effort"][scene])
    @test look["bonus"]==0 && look["effort"]==known["effort"]
    @test fresh["penalty"]==0
    probs=method_distribution(BasicLoop("food";probabilistic=true),options)
    @test 0<probs[1]<probs[2]<1
    before=deepcopy(options)
    @test project(options,now)==before
    # A current positive sighting releases the same scene's H immediately.
    mb_search_resistance_observe!(map,D("visible"=>[D("ref"=>7)]),obs,nothing,now)
    revised=only(project([tree(-90.)],now))["mb_search_resistance"]
    @test revised["penalty"]==0 && revised["unknown"]==known["unknown"]
    @test isempty(map["edges"])
    # Source, return, safety and social purpose never inherit this price.
    untouched=[merge(tree(0.),extra) for extra in (D("food_ref"=>7),D("mb_route"=>"r"),
        D("cue_kind"=>"food"),D("mb_control"=>true),D("safety"=>true),D("social_peer"=>"a"))]
    @test project(deepcopy(untouched),now)==untouched
    raw=[tree(0.)]
    @test mb_search_frontier_project!(map,deepcopy(raw),"home",nothing,move,now)==raw
    @test mb_search_frontier_project!(map,deepcopy(raw),"food",D("ref"=>7),move,now)==raw
    @test mb_search_frontier_project!(map,deepcopy(raw),"food",nothing,D(),now)==raw
    @test project(deepcopy(raw),now+1)==raw
    for technique in ("pickup","fishing")
        map["acquisition"]["choice"]["technique"]=technique
        @test project(deepcopy(raw),now)==raw
    end
    map["acquisition"]["choice"]["technique"]="explore"
    map["goal_arrival"]=D("food"=>D("mode"=>"approach"))
    @test project(deepcopy(raw),now)==raw
    map["goal_arrival"]["food"]["mode"]="search"
    mb_search_site_observe!(map,7,0,now)
    @test mb_search_place_H(r,scene)>0
    @test only(project([scan()],now))["priority"]==scan()["priority"]
    map["food_search_resistance_enabled"]=false
    @test project(deepcopy(raw),now)==raw
    map["food_search_resistance_enabled"]=true
    io=IOBuffer();serialize(io,map);seekstart(io)
    @test mb_search_frontier_project!(deserialize(io),deepcopy(raw),"food",nothing,move,now)==project(deepcopy(raw),now)
    step!(options[2],6,0.,0.;status="blocked")
    @test !haskey(grid["cells"],"0,0")
    # Without a food observation the next frame cannot add evidence.
    delete!(move,"food_coverage")
    step!(options[3],7,0.,0.)
    @test !haskey(grid["cells"],"0,0")
end
