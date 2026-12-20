using Test
include("../../src/lw/LW.jl")

test_edge(from,to)=LW.D("action"=>"walk","from"=>from,"to"=>to,"samples"=>1,
    "energy_sum"=>0.,"matches"=>0,"misses"=>0)

@testset "MB edge costs are local to one search" begin
    m=LW.mb_map_state("a")
    m["nodes"]["goal"]=LW.D("home"=>true)
    for i in 9:-1:1
        m["edges"][string(i)]=test_edge("start","goal")
    end
    outgoing=LW.mb_outgoing(m)
    before=deepcopy(m)
    tied=LW.mb_search(m,"start","home",0;outgoing)
    @test tied.solution.path==["1"]
    @test tied.solution.cost==LW.mb_edge_cost(m["edges"]["1"])
    @test tied.expanded==2
    # The first-action check follows the top-eight cut. Edge 9 cannot replace a blocked one.
    ninth=e->e===m["edges"]["9"]
    @test LW.mb_search(m,"start","home",0;outgoing,first_allowed=ninth).solution===nothing
    @test m==before
    # Keep the same adjacency table and time. Learning must still take effect.
    m["edges"]["1"]["misses"]=1
    @test LW.mb_search(m,"start","home",0;outgoing).solution.path==["2"]
    @test LW.mb_search(m,"start","home",0;outgoing,first_allowed=ninth).solution.path==["9"]
end

@testset "Two paths to the same node retain separate visited sets" begin
    m=LW.mb_map_state("a")
    for (from,to) in (("s","a"),("s","b"),("a","c"),("b","c"),("c","a"),("c","b"),("c","d"))
        m["edges"][from*to]=test_edge(from,to)
    end
    # At c both paths can go to d. Only the other branch is still unvisited.
    result=LW.mb_search(m,"s","home",0)
    @test result.solution===nothing
    @test result.expanded==9
    @test LW.mb_search(m,"s","home",0;max_expansions=5).expanded==5
end
