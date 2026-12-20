using Test
include("../../src/lw/LW.jl")

function route_fixture()
    m=LW.mb_map_state("a";chunks=true)
    for k in ("start","familiar","other","fruit","camp","unknown")
        m["nodes"][k]=LW.D("home"=>k=="camp","food"=>k=="fruit")
    end
    function link(key,origin,dest,samples,expense)
        m["edges"][key]=LW.D("from"=>origin,"to"=>dest,"action"=>"walk","samples"=>samples,
            "matches"=>0,"misses"=>0,"energy_sum"=>samples*expense)
    end
    link("a","start","familiar",10,2.)
    link("b","start","other",1,0.)
    link("af","familiar","fruit",10,2.)
    link("bf","other","fruit",1,0.)
    link("bh","other","camp",10,0.)
    link("loop","familiar","start",30,0.)
    link("unrelated","start","unknown",99,0.)
    m
end
recall(m,goal,H;depth=2)=LW.mb_goal_activation(m,goal,Dict(),H,depth)
function recalled_search(m,goal,H;depth=2,allowed=e->true)
    activation=recall(m,goal,H;depth)
    LW.mb_search(m,"start",goal,0;activation,max_depth=depth,first_allowed=allowed)
end

@testset "Different goals, H width, local feasibility and retained cost" begin
    m=route_fixture()
    snapshot=deepcopy(m)
    @test [recall(m,"food",h).width for h in (0.,2.,3.,4.,6.,7.,134.)]==[1,1,2,3,7,8,8]
    narrow=recalled_search(m,"food",2.)
    broad=recalled_search(m,"food",3.)
    @test narrow.solution.path==["a","af"]
    @test broad.solution.path==["b","bf"]
    @test recalled_search(m,"home",2.).solution.path==["b","bh"]
    @test narrow.solution.cost>broad.solution.cost
    @test narrow.solution.cost==sum(LW.mb_edge_cost(m["edges"][k]) for k in narrow.solution.path)
    @test recalled_search(m,"food",2.;allowed=e->e["to"]!="familiar").solution.path==["b","bf"]
    @test recalled_search(m,"food",2.;depth=1).solution===nothing
    @test !haskey(recall(m,"food",134.).origins,"unknown")
    @test all(pair->last(pair)!="unrelated",recall(m,"food",134.).layers[2]["start"])
    @test LW.mb_search(m,"start","food",0).solution.path==["b","bf"]
    @test m==snapshot
    m["edges"]["a"]["misses"]=30
    @test recalled_search(m,"food",2.).solution.path==["b","bf"]
end

@testset "Bound source, successful goal credit, no imagined endpoint" begin
    m=route_fixture()
    m["nodes"]["camp"]["food"]=true
    m["chunks"]["meal"]=LW.D("goal"=>"food","food_ref"=>9,"to"=>"fruit","from"=>"start",
        "edges"=>["a","af"],"successes"=>5,"reward"=>3.,"misses"=>0)
    @test LW.mb_goal_seeds(m,"food",Dict())["fruit"]>1.
    @test LW.mb_goal_seeds(m,"home",Dict())==Dict("camp"=>1.)
    m["acquisition"]=LW.D("choice"=>LW.D("ref"=>9))
    @test recalled_search(m,"food",134.).solution.node=="fruit"
    m["acquisition"]["choice"]["ref"]=nothing
    @test recall(m,"food",134.)===nothing
    @test recalled_search(m,"home",2.).solution.node=="camp"
    m["current"]=(key="start",anchor=0.,signature="brown:far:0")
    m["current_us"]=0
    @test isempty(LW.mb_simulate!(m,LW.D(),"food",134.,2,90.,0.,0))
    @test m["recognition"]["rejections"]["wake:no_goal_link"]==1
    @test m["searches"]==1 && m["expanded"]==0 && m["proposals"]==0
    @test m["next_search_us"]==64_000_000
    @test !haskey(m["recognition"],"retrieval")
end

@testset "Waking proposals use the observed scene and the requested purpose" begin
    function proposal(goal,H)
        m=route_fixture()
        for (key,node) in m["nodes"]
            node["signature"]=key=="start" ? "brown:far:0|gray:far:1" : "yellow:mid:0"
        end
        for edge in values(m["edges"])
            edge["offset"]=0.
            edge["distance"]=.5
        end
        m["current"]=(key="start",anchor=0.,signature=m["nodes"]["start"]["signature"])
        m["current_us"]=0
        move=LW.D("energy"=>LW.D("rows"=>[LW.D("ref"=>string(i-1),"cost"=>1.) for i in eachindex(LW.ANGLES)]))
        only(LW.mb_simulate!(m,move,goal,H,2,90.,0.,0;max_depth=2))
    end
    familiar=proposal("food",2.)
    cheaper=proposal("food",3.)
    home=proposal("home",2.)
    @test familiar["mb_path"]==["a","af"]
    @test cheaper["mb_path"]==["b","bf"]
    @test home["mb_path"]==["b","bh"]
    @test all(p->p["mb_recognized"]=="start" && p["mb_recognition_confidence"]==1.,(familiar,cheaper,home))
end
