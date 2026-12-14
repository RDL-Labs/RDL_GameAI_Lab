using JSON3, Serialization, Test
include("../../src/lw/LW.jl")
const M=LW.Materials
@testset "Sap collection with fired vessels" begin
    input=JSON3.read(read(joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json")))
    s=LW.scene_tree_resources(input.scene,input.config.seed)
    ids=sort([t.id for t in values(s.trees) if t.kind==:broadleaf])
    pine=minimum(t.id for t in values(s.trees) if t.kind==:conifer)
    tree=first(ids)
    site=LW.sap_site(tree)
    w=M.World(4,10)
    for i in 1:3
        M.wet!(w,i)
        M.form_bowl!(w,i)
        M.expose!(w,i,120)
        @test M.expose!(w,i,180;heat=3)==:fired
    end
    @test LW.install_sap_vessel!(s,w,pine,1,1)==:no_sap
    @test LW.install_sap_vessel!(s,w,tree,1,1)==:out_of_reach
    @test LW.install_sap_vessel!(s,w,tree,4,1)==:not_a_vessel
    for i in 1:3
        @test LW.carry_vessel!(w,i,site)==:arrived
    end
    @test M.fill_water!(w,3,1)==:filled
    @test LW.install_sap_vessel!(s,w,tree,3,1)==:not_empty
    @test LW.install_sap_vessel!(s,w,tree,1,1)==:installed
    @test LW.install_sap_vessel!(s,w,tree,2,1)==:occupied
    @test LW.install_sap_vessel!(s,w,ids[2],1,1)==:installed
    @test LW.carry_vessel!(w,1,:camp)==:installed
    @test M.fill_water!(w,1,1)==:installed
    @test LW.retrieve_sap_vessel!(s,w,tree,1,1)==:pending
    @test LW.retrieve_sap_vessel!(s,w,tree,2,1)==:wrong_vessel
    resin=first(LW.tree_exudates(s,pine,:resin,1))
    @test LW.collect_exudate!(s,resin,1).source==resin
    io=IOBuffer()
    serialize(io,(s,w))
    s,w=deserialize(seekstart(io))
    initial=length(LW.tree_exudates(s,tree,:sap,1))
    @test LW.retrieve_sap_vessel!(s,w,tree,1,3)==:collected
    @test w.pieces[1].liquid==:sap && w.pieces[1].contents==2
    @test LW.retrieve_sap_vessel!(s,w,tree,1,3)==:not_installed
    @test LW.install_sap_vessel!(s,w,tree,1,3)==:not_empty
    @test LW.carry_vessel!(w,1,:camp)==:arrived
    @test M.fill_water!(w,1,1)==:other_liquid
    @test length(LW.tree_exudates(s,tree,:sap,3))==initial-2
    @test length(LW.tree_exudates(s,tree,:sap,9))==initial-1
    @test length(LW.tree_exudates(s,tree,:sap,10))==initial
    @test LW.install_sap_vessel!(s,w,tree,2,10)==:installed
    @test LW.retrieve_sap_vessel!(s,w,tree,2,40)==:collected
    @test w.pieces[2].contents==4
    @test length(LW.tree_exudates(s,tree,:sap,40))==initial
    @show tree initial w.pieces[1].contents w.pieces[2].contents
end
