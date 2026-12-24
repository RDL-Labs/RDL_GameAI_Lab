using Test, Serialization
isdefined(@__MODULE__, :LW) || include("../../src/lw/LW.jl")
const INTAKE_DAY=17_280_000_000

function intake_fixture()
    actor=first(LW.IDS)
    map=LW.mb_map_state(actor)
    state=LW.harvest_intake_pickup!(map,actor,20261007,0)
    map["acquisition"]=LW.acquisition_state()
    map["acquisition"]["choice"]=LW.D("technique"=>"pickup","ref"=>1,
        "acquire_seconds"=>10.,"seconds"=>258.,"uncertainty"=>0.)
    targets=[LW.D("ref"=>1,"appearance"=>"ridged_shell","distance"=>2.)]
    body=LW.Body(10.,0.,80.,0.)
    gut=LW.RDLBody.Digestion()
    (;actor,map,state,targets,body,gut)
end

@testset "meal opportunities, preparation and observed retention" begin
    (;map,state,targets,body,gut)=intake_fixture()
    raw=LW.RDLBody.RAW_SHELLFISH
    cooked=LW.RDLBody.COOKED_SHELLFISH
    fruit=LW.RDLBody.FRUIT_FOOD
    forecast(held,kind=raw)=LW.harvest_intake_forecast(map,body,gut,held,kind,0,INTAKE_DAY,0.,0.)
    @test LW.harvest_next_kind(map,targets)==raw
    @test LW.harvest_next_kind(map,[LW.D("appearance"=>LW.ISLAND_BERRY_PICKUP.appearance)])==fruit
    @test LW.harvest_next_kind(map,[LW.D("appearance"=>"not yet known")])===nothing
    @test LW.harvest_next_kind(map,[])===nothing
    @test forecast(Int[])["extra_waste"]≈0.
    surplus=forecast([raw])
    @test surplus["extra_waste"]≈.5
    @test surplus["extra_loss"]≈.5
    @test forecast([raw],LW.RDLBody.RAW_ACORN)["extra_waste"]<surplus["extra_waste"]
    @test forecast([LW.RDLBody.SPOILED_FOOD])["extra_waste"]≈0.
    stock=zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS));stock[fruit]=2
    LW.food_condition_observe!(map,Int[],stock,true,0,INTAKE_DAY)
    stock[fruit]=0
    mixed=forecast([raw])
    @test mixed["stock"][fruit]==2
    @test sum(mixed["continue"]["by_kind"])≈1.
    @test 0<mixed["home"]["by_kind"][raw]<1
    LW.food_remember_taste!(map,cooked,2,5.,1)
    @test forecast([raw])["home"]["by_kind"][raw]>mixed["home"]["by_kind"][raw]
    @test !haskey(state,"pending")
    late=LW.harvest_intake_forecast(map,body,gut,[raw],raw,INTAKE_DAY-150_000_000,INTAKE_DAY,0.,50.)
    @test late["home"]["by_kind"][raw]>0
    @test late["continue"]["by_kind"][raw]==0
    disabled=LW.harvest_intake_forecast(map,body,gut,[raw],raw,0,INTAKE_DAY,0.,0.;processing=false)
    @test disabled["continue"]["by_kind"][raw]==0
    # Same two held portions, same body, one subsequently observed spoilage.
    stock[raw]=2
    LW.food_condition_observe!(map,Int[],stock,true,2,INTAKE_DAY;force=true)
    before=LW.harvest_intake_forecast(map,body,gut,[raw],raw,2,INTAKE_DAY,0.,0.)
    stock[raw]=0;stock[LW.RDLBody.SPOILED_FOOD]=2
    LW.food_condition_observe!(map,Int[],stock,true,INTAKE_DAY,INTAKE_DAY)
    after=LW.harvest_intake_forecast(map,body,gut,fill(raw,3),raw,INTAKE_DAY,INTAKE_DAY,0.,0.)
    @test after["risk"]>before["risk"] && after["extra_loss"]>before["extra_loss"]
end

@testset "one comparison per receipt and kind, one daily volume update" begin
    (;actor,map,state,targets,body,gut)=intake_fixture()
    raw=LW.RDLBody.RAW_SHELLFISH
    request(m,now)=LW.harvest_intake_request!(m,[raw],targets,body,gut,nothing,now,INTAKE_DAY)
    first_choice=request(map,1_000_000)
    frozen=copy(state["pending"])
    stream=copy(state["rng"])
    @test request(map,2_000_000)==first_choice
    @test length(state["decisions"])==1 && rand(copy(state["rng"]))==rand(stream)
    io=IOBuffer();serialize(io,map);seekstart(io)
    restored=deserialize(io)
    for m in (map,restored)
        LW.harvest_intake_unloaded!(m)
        @test !request(m,3_000_000)
        LW.harvest_intake_pickup!(m,actor,20261007,4_000_000)
        request(m,5_000_000)
    end
    @test state["decisions"]==restored["harvest_intake"]["decisions"]
    @test length(state["decisions"])==2 && frozen==state["pending"]
    @test isempty(map["acquisition"]["trials"])
    LW.harvest_intake_close!(map,gut,INTAKE_DAY)
    LW.harvest_intake_close!(map,gut,INTAKE_DAY)
    @test only(state["reviews"])["observed"]==0
    @test !haskey(state,"pending")
    @test state["correction"]<0
    LW.RDLBody.ingest!(gut,LW.RDLBody.FRUIT_FOOD,80.,6_000_000)
    LW.harvest_intake_close!(restored,gut,INTAKE_DAY)
    @test only(restored["harvest_intake"]["reviews"])["observed"]==1
end

@testset "earlier intake is a prior and an exhausted stock is a lower bound" begin
    (;actor,map,body,gut)=intake_fixture()
    raw=LW.RDLBody.RAW_SHELLFISH
    @test LW.harvest_prior_meals(gut,INTAKE_DAY,INTAKE_DAY)===nothing
    for meal in 1:2
        LW.RDLBody.ingest!(gut,LW.RDLBody.FRUIT_FOOD,80.,meal*1_000_000)
    end
    @test LW.harvest_prior_meals(gut,INTAKE_DAY-1,INTAKE_DAY)===nothing
    @test LW.harvest_prior_meals(gut,INTAKE_DAY,INTAKE_DAY)==2
    pop!(map,"harvest_intake")
    state=LW.harvest_intake_pickup!(map,actor,91,INTAKE_DAY;gut,day_us=INTAKE_DAY)
    forecast=LW.harvest_intake_forecast(map,body,gut,[raw],raw,INTAKE_DAY,INTAKE_DAY,0.,0.)
    @test forecast["physical_capacity"]<forecast["capacity"]<forecast["prior_meals"]
    cut=deepcopy(gut);cut.eaten+=1
    @test LW.harvest_prior_meals(cut,INTAKE_DAY,INTAKE_DAY)===nothing
    # Eating the only available portion must not teach one portion as the limit.
    fresh_gut=LW.RDLBody.Digestion()
    trial=LW.D("capacity"=>4.,"correction"=>0.,"stock"=>[1.])
    LW.harvest_intake_expect!(state,trial,fresh_gut,INTAKE_DAY)
    LW.RDLBody.ingest!(fresh_gut,LW.RDLBody.FRUIT_FOOD,80.,INTAKE_DAY+1_000_000)
    LW.harvest_intake_close!(map,fresh_gut,2INTAKE_DAY)
    @test only(state["reviews"])["residual"]==0 && state["correction"]==0
    state["returning"]=true
    @test LW.harvest_intake_request!(map,[raw],[],body,gut,nothing,2INTAKE_DAY,INTAKE_DAY)
    LW.harvest_intake_unloaded!(map)
    @test !state["returning"] && !haskey(state,"pickup_us")
end

@testset "daily_plan compares once using the same loss" begin
    (;actor,map,state,targets,body,gut)=intake_fixture()
    map["daily_plan"]=LW.mb_daily_plan_state(actor,9)
    LW.mb_plan_context!(map,1_000_000,INTAKE_DAY,80.,.001)
    context=(held=fill(LW.RDLBody.RAW_SHELLFISH,2),targets,body,gut,processing=true)
    before=deepcopy(map)
    for (m,ctx) in ((before,nothing),(map,context))
        LW.mb_daily_request!(m,LW.D("visible"=>targets),LW.D("distance"=>5.),false,2,
            80.,0.,1_000_000,INTAKE_DAY;intake_context=ctx)
    end
    old=only(before["daily_plan"]["decisions"])
    new=only(map["daily_plan"]["decisions"])
    @test new["intake"]["continue_penalty"]>0
    @test new["return_probability"]>old["return_probability"]
    @test isempty(state["decisions"])
    @test rand(copy(before["daily_plan"]["rng"]))==rand(copy(map["daily_plan"]["rng"]))
end
