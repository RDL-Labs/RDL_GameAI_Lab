include("food_age_checks.jl")
@testset "freshness follows products across ownership and storage" begin
 f=age_fixture();r=f.r;stamp=10_000_000
 LW.food_push!(r,A,3);r.initial[3]+=1;f.w.inventory[A]=1
 for _ in 1:120;LW.food_process!(r,A;kind=3,now=stamp);end
 @test LW.food_prepared_us(r,A,1)==stamp
 LW.food_deposit!(r,A,false);f.w.inventory[A]=0;f.stores[A]=1
 give=zero(r.personal[A]);give[4]=1;want=zero(give)
 LW.food_quality_swap!(r,A,B,give,want)
 r.personal[A].-=give;r.personal[B].+=give;f.stores[A]-=1;f.stores[B]+=1
 LW.food_retrieve!(r,B,false,nothing,70.;kind=4);f.stores[B]-=1;f.w.inventory[B]+=1
 @test LW.food_prepared_us(r,B,1)==stamp
 LW.food_give!(r,B,A);f.w.inventory[B]-=1;f.w.inventory[A]+=1
 @test LW.food_prepared_us(r,A,1)==stamp
 io=IOBuffer();serialize(io,r);seekstart(io);r=deserialize(io)
 @test LW.food_prepared_us(r,A,1)==stamp
 map=LW.mb_map_state(A);gut=LW.RDLBody.Digestion()
 liking=LW.food_fresh_ingest!(map,gut,4,2,70.,stamp+900_000_000;prepared_us=LW.food_prepared_us(r,A,1))
 @test last(gut.records).fresh_context.strength==.5
 @test LW.food_expected_taste(map,4,gut,70.;fresh_strength=1.)>liking
 @test LW.food_expected_taste(map,4,gut,70.;fresh_strength=0.)<liking
 @test LW.food_audit!(r,f.w,Int[],0,f.stores)===nothing
 # Unknown and known completion times in the same lot must not become mixed.
 g=age_fixture();LW.food_push!(g.r,A,4);LW.food_push!(g.r,A,4;prepared_us=stamp)
 LW.food_deposit!(g.r,A,false)
 LW.food_retrieve!(g.r,A,false,nothing,70.;kind=4)
 @test LW.food_prepared_us(g.r,A,1)===nothing
 LW.food_retrieve!(g.r,A,false,nothing,70.;kind=4)
 @test LW.food_prepared_us(g.r,A,2)==stamp
 LW.food_remove!(g.r,A,1)
 @test LW.food_prepared_us(g.r,A,1)==stamp
 LW.food_expire_batches!(g.r,Any[],Int[],0,10)
 @test LW.food_prepared_us(g.r,A,1)===nothing
end
@testset "freshness survives dropping, and same-kind swaps without expiry" begin
 f=age_fixture();r=f.r;stamp=10_000_000
 LW.food_push!(r,A,7;prepared_us=stamp);f.w.inventory[A]=1
 f.w.positions[A]=(0.,0.)
 cargo=Dict(a=>(a==A ? Any["cooked"] : Any[]) for a in LW.IDS)
 dropped=LW.cargo_ground();food=Any[];stock=Int[]
 status=LW.cargo_transfer!(dropped,f.w,cargo,food,stock,A,"drop",1,"drop")
 LW.food_track_cargo!(r,dropped,food,A,"drop","drop",status,0)
 status=LW.cargo_transfer!(dropped,f.w,cargo,food,stock,A,"recover",2,"recover";index=1)
 LW.food_track_cargo!(r,dropped,food,A,"recover","recover",status,1)
 @test status=="recovered" && LW.food_prepared_us(r,A,1)==stamp
 g=age_fixture();g.r.game.age.enabled=false
 for a in (A,B)
  LW.food_push!(g.r,a,7;prepared_us=a==A ? stamp : stamp+1)
  LW.food_deposit!(g.r,a,false)
 end
 counts=zero(g.r.personal[A]);counts[7]=1
 LW.food_quality_swap!(g.r,A,B,counts,counts)
 LW.food_retrieve!(g.r,A,false,nothing,70.;kind=7)
 LW.food_retrieve!(g.r,B,false,nothing,70.;kind=7)
 @test LW.food_prepared_us(g.r,A,1)==stamp+1
 @test LW.food_prepared_us(g.r,B,1)==stamp
end
