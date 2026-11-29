using Test, JSON3
include("../../src/lw/LW.jl")
const B=LW.RDLBody
@testset "fresh meal sensory context, separate ordinary memory" begin
 for kind in (4,7,8)
  samples=Any[]
  for age in (0,900_000_000,1_800_000_000,3_600_000_000)
   gut=B.Digestion();control=deepcopy(gut);map=LW.mb_map_state(LW.IDS[1])
   base=B.ingest!(control,kind,70.,age;quality_bonus=LW.game_food_bonus(kind,2))
   liking=LW.food_fresh_ingest!(map,gut,kind,2,70.,age;prepared_us=0)
   record=last(gut.records)
   @test liking≈base+record.fresh_liking
   @test gut.gut==control.gut && gut.gut_components==control.gut_components
   @test LW.food_expected_taste(map,kind,gut,70.)≈base
   experience=only(map["food_taste_experiences"][LW.food_taste_key(kind,2)]["fresh_experience"]["records"])
   @test experience["liking"]==liking && experience["age_us"]==age
   push!(samples,(age_us=age,liking,bonus=record.fresh_liking,ordinary=base))
  end
  @test samples[1].liking>samples[2].liking>samples[3].liking
  @test samples[3].liking==samples[4].liking
  println(JSON3.write((kind,samples)))
 end
 @test LW.food_fresh_context(7,nothing,0)===nothing
 @test_throws ArgumentError LW.food_fresh_context(7,1,0)
 @test LW.food_fresh_context(1,0,0).bonus==0.
 # Different freshness experiences preserve the same ordinary taste estimate.
 map=LW.mb_map_state(LW.IDS[1])
 for age in (0,1_800_000_000)
  LW.food_fresh_ingest!(map,B.Digestion(),7,2,70.,age;prepared_us=0)
 end
 entry=map["food_taste_experiences"][LW.food_taste_key(7,2)]
 @test entry["samples"]==2
 @test length(entry["fresh_experience"]["records"])==2
 gut=B.Digestion(macronutrients=true);control=deepcopy(gut)
 map=LW.mb_map_state(LW.IDS[1])
 base=B.ingest!(control,7,70.,0;quality_bonus=LW.game_food_bonus(7,2))
 liking=LW.food_fresh_ingest!(map,gut,7,2,70.,0;prepared_us=0)
 @test liking>base
 @test gut.macro_body.body.gut==control.macro_body.body.gut
 @test gut.macro_body.body.sugar==control.macro_body.body.sugar
 @test gut.macro_body.body.fat==control.macro_body.body.fat
end
