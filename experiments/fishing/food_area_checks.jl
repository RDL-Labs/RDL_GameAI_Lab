using Test, Serialization
include("../../src/lw/LW.jl")

food_view(ref,x,y)=LW.D("ref"=>ref,"right"=>x,"forward"=>y,"distance"=>hypot(x,y),
    "appearance"=>"brown_capped_ovoid")
pickup_row(ref)=LW.D("ref"=>ref,"technique"=>"pickup")

@testset "Pickup areas use actor-relative distance and rho" begin
    m=LW.mb_map_state("a")
    rows=Any[pickup_row(i) for i in 1:4]
    push!(rows,LW.D("technique"=>"explore"),LW.D("technique"=>"fishing"))
    observed=[food_view(1,0.,20.),food_view(2,6.,20.),food_view(3,9.,20.),food_view(4,0.,1.)]
    original=[.30,.20,.10,.15,.15,.10]
    function compare(rho,observations=observed)
        probabilities=copy(original)
        area=LW.food_area_distribution!(m,rows,probabilities,observations,rho)
        area,probabilities
    end
    coarse,p=compare("coarse")
    @test coarse.anchor==[1,1,1,4,0,0] && coarse.groups==2
    @test sum(p)≈1 && p[5:6]==original[5:6]
    @test p[1]/p[2]≈1.5
    @test sum(p[1:3])/p[4]≈(.30+.5*.20)/.15
    @test p[4]>original[4]
    fine,q=compare("fine")
    @test fine.anchor==[1,2,2,4,0,0] && fine.groups==3
    @test q!=p && sum(q[1:4])≈.75
    @test compare("off")==(nothing,original)
    near=[food_view(v["ref"],v["right"]*.05,v["forward"]*.05) for v in observed]
    @test compare("coarse",near)[2]==original
    @test compare("coarse",Any[])[2]==original
    # B touches C, but C is outside the strongest anchor's radius.
    chain=copy(observed);chain[3]=food_view(3,12.,20.)
    @test compare("coarse",chain)[1].anchor==[1,1,3,4,0,0]
    # The same patch of terrain splits into separate targets as it gets closer.
    approach=[food_view(v["ref"],v["right"],v["forward"]-15.) for v in observed[1:3]]
    @test compare("coarse",approach)[1].anchor[1:2]==[1,2]
end

@testset "A remembered point and a new observation share a region after a turn" begin
    m=LW.mb_map_state("a")
    m["acquisition"]=LW.acquisition_state()
    grid=LW.mb_search_frontier!(LW.mb_search_resistance_state!(m))
    LW.food_sighting_observe!(m,[food_view(1,0.,20.)],0)
    grid["heading"]=90.
    rows=[LW.D("ref"=>1,"technique"=>"pickup","source"=>"memory"),pickup_row(2)]
    area=LW.food_area_distribution!(m,rows,[.4,.6],[food_view(2,-20.,1.)],"coarse")
    @test area.anchor==[2,2]
    @test !haskey(m["acquisition"]["sightings"][1],"reward")
end

@testset "The local area changes site odds without shifting the parent draw" begin
    visible=[food_view(1,0.,20.),food_view(2,6.,20.),food_view(3,9.,20.),food_view(4,0.,1.)]
    push!(visible,merge(food_view(5,1.,20.),LW.D("acquisition"=>"fishing")))
    function menu(rho)
        m=LW.mb_map_state("a")
        loop=LW.BasicLoop("a";probabilistic=true,seed=12)
        LW.acquisition_targets!(m,visible,loop,0;rho)
        only(m["acquisition"]["records"]),rand(loop.rng)
    end
    old,next_draw=menu("off")
    grouped,after_draw=menu("coarse")
    @test next_draw==after_draw
    @test old["relation_keys"]==grouped["relation_keys"]
    @test !haskey(old,"food_area") && grouped["food_area"].groups==2
    @test grouped["probabilities"][4]>old["probabilities"][4]
    @test grouped["probabilities"][5:end]==old["probabilities"][5:end]
    @test sum(grouped["probabilities"][1:4])≈sum(old["probabilities"][1:4])
    @test LW.food_area_new_alternative(LW.D("ref"=>1,"technique"=>"pickup"),visible)
    @test !LW.food_area_new_alternative(LW.D("ref"=>4,"technique"=>"pickup"),visible)
    @test !LW.food_area_new_alternative(LW.D("ref"=>5,"technique"=>"fishing"),visible)
end

@testset "Reconsider a resolved alternative once, including across a save" begin
    m=LW.mb_map_state("a")
    state=m["acquisition"]=LW.acquisition_state()
    loop=LW.BasicLoop("a";probabilistic=true)
    state["choice"]=LW.D("method"=>"pickup:10","technique"=>"pickup","ref"=>10,
        "seconds"=>300.,"uncertainty"=>1.,"selected_us"=>0)
    LW.acquisition_result!(m,"pickup",10,300.,1.,false;now=0)
    @test isempty(LW.acquisition_targets!(m,[food_view(11,0.,5.)],loop,1_000_000;rho="coarse"))
    @test isempty(state["records"])
    visible=[food_view(11,0.,1.25)]
    reference_rng=deepcopy(loop.rng);rand(reference_rng)
    chosen=LW.acquisition_targets!(m,visible,loop,2_000_000;rho="fine")
    record=only(state["records"])
    @test record["review_reason"]=="reachable_alternative"
    @test record["food_area"].groups==1
    @test record["relation_keys"]==["pickup","explore"]
    @test all(>(0),record["probabilities"])
    @test isempty(chosen) || only(chosen)["ref"]==11
    @test state["area_stats"]["reviews"]==1
    io=IOBuffer();serialize(io,m);seekstart(io)
    restored=deserialize(io)
    LW.acquisition_targets!(restored,visible,loop,3_000_000;rho="fine")
    @test length(restored["acquisition"]["records"])==1
    @test rand(loop.rng)==rand(reference_rng)
end
