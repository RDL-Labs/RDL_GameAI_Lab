using Test
include("../../src/lw/learning/item_possession.jl")

@testset "newcomer observes camp rod" begin
    newcomer = Dict{String,Any}()
    bystander = Dict{String,Any}()
    rod = 201
    held = Dict("ref"=>rod, "holder"=>"B")
    belief = observe_item_possession!(newcomer, held)
    observe_item_possession!(bystander, held)
    before = item_personal_binding(belief, "B")
    @test before > item_personal_binding(belief, "A")
    observe_item_possession!(newcomer, held)
    @test before == item_personal_binding(belief, "B")
    learn_item_shared_use!(newcomer, rod, "camp")
    after = item_personal_binding(belief, "B")
    @test 0 < after < before
    @test belief["last_seen_holder"] == "B"
    learn_item_shared_use!(newcomer, rod, "camp")
    @test after == item_personal_binding(belief, "B")
    observe_item_possession!(newcomer, Dict("ref"=>rod, "holder"=>nothing))
    @test isnothing(belief["last_seen_holder"])
    @test after == item_personal_binding(belief, "B")
    observe_item_possession!(newcomer, Dict("ref"=>rod, "holder"=>"A"))
    @test item_personal_binding(belief, "B") < after
    @test item_personal_binding(item_relation!(bystander, rod), "B") == before
    @test isempty(item_relation!(newcomer, 202)["shared_contexts"])
    println("E: B personal binding ", before, " -> ", after, " -> ", item_personal_binding(belief, "B"))
end
