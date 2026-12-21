# No archive required. The probe exercises the same visual and pickup paths
# as the joint island, without advancing a herd or running human policy.
using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

function crop_land()
    calendar=zeros(Int,360)
    calendar[[92,93,94,136]]=[1,1,1,10]
    (;first_day=1,production=[zeros(Int,360),calendar],
        tree_crops=[(tree=1,fruit_site=2),(tree=2,fruit_site=0)])
end

function crop_view(day,stock;id=1,distance=5.,rho="fine",light=1.,blocked=false,
        land=crop_land(),kind=:broadleaf,site=0)
    season=LW.island_tree_season(land,nothing,(participant_days=day-1,),stock)
    tree=LW.ResourceTree(id,kind,site,UInt64(67),.7)
    resources=(trees=Dict(id=>tree),)
    trunk=(world_id=id,x=0.,z=0.,height=8.,radius=.4,color="brown")
    wall=(world_id=0,x=0.,z=-2.,height=3.,radius=.8,color="gray")
    objects=LW.prepare_landmark_objects(blocked ? [trunk,wall] : [trunk],resources;tree_season=season)
    LW.landmark_fan(objects,(0.,-distance-.4),0.,"ob:$day:$(first(LW.IDS))";
        rho,illumination=light,night=light==0)
end

@testset "Branches and fallen food are different observations" begin
    sample(d,n=0;kw...)=get(only(crop_view(d,[0,n];kw...)["features"]),"tree_crop",nothing)
    @test sample(74)==(seen=false,)
    @test sample(75)==sample(91)==(seen=true,tone="green",shape="round")
    @test sample(92,1)==sample(136,10)==(seen=true,tone="red",shape="round")
    @test sample(92)==sample(181)==sample(360)==(seen=false,)
    @test sample(92,1;kind=:conifer)===sample(92,1;kind=:bamboo)===nothing
    @test sample(136,1;distance=8.,rho="coarse")==sample(136,1;distance=24.)==(seen=true,tone="red")
    @test sample(136,1;distance=8.01,rho="coarse")===sample(136,1;distance=24.01)===nothing
    @test sample(136,1;distance=2.,light=0.)===nothing
    @test sample(75;distance=9.)===sample(136;distance=9.)===nothing
    @test all(f->!haskey(f,"tree_crop"),crop_view(136,[0,1];blocked=true)["features"])
    @test sample(136;id=2)==(seen=true,tone="green",shape="capped_ovoid")
    @test sample(171;id=2)==sample(240;id=2)==(seen=true,tone="brown",shape="capped_ovoid")
    @test sample(241;id=2)==(seen=false,)
    @test sample(200;id=2,distance=16.)==(seen=true,tone="brown")
    @test sample(136,1;kind=:fruit,site=2)==sample(136,1)
    @test sample(200;kind=:nut,site=1)==sample(200;id=2)
    memory=LW.mb_map_state(first(LW.IDS))
    for (d,n,rho) in ((92,1,"fine"),(93,0,"coarse"),(94,0,"fine"))
        obs=crop_view(d,[0,n];rho)
        LW.mb_observe!(memory,obs,d)
        node=only(values(memory["nodes"]))
        @test only(values(node["tree_crop"]))==(d<94 ? sample(92,1) : (seen=false,))
        @test !haskey(only(values(node["tree_views"])),:crop)
    end
    @test length(memory["nodes"])==1 && isempty(memory["edges"])
end

@testset "Fruit dawn, simultaneous harvest, resume and fruit loss" begin
    land=JSON3.read(JSON3.write(crop_land()))
    @test LW.island_fruit_on_entry(land.production[2],360+92)==1
    @test LW.island_fruit_on_entry(land.production[2],136)==10
    @test LW.island_fruit_on_entry(land.production[2],181)==0
    a,b=LW.IDS
    w=LW.world(true)
    for actor in LW.IDS
        w.positions[actor]=(0.,0.)
        w.inventory[actor]=0
    end
    w.obstacles=[]
    food=[(x=0.,z=.8,food_kind=LW.RDLBody.RAW_ACORN,stock=1),
          (x=0.,z=1.,food_kind=LW.RDLBody.FRUIT_FOOD,stock=0)]
    stock=[1,0]
    stores=Dict(actor=>0 for actor in LW.IDS)
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true),w,food,stock,0,stores)
    state=Dict{Symbol,Any}(:stock=>stock,:foods=>foods,:replenished=>0)
    prior=(sites=2,opening=1,unavailable=0,picked=0,remaining=1)
    patches=[LW.LWGrazing.DeerHerd.AcornPatch(8.,1.25,0.)]
    dawn=LW.island_life_dawn!(state,prior,patches,[true];land,day=92)
    @test stock==[1,1] && dawn.gained==1 && dawn.lost==0
    @test foods.added[LW.RDLBody.FRUIT_FOOD]==1 && foods.added[LW.RDLBody.RAW_ACORN]==0
    life=(;cells=[15,16],patches,fruit_sites=Dict(16=>2),pending=Dict{String,Int}(),
        receipts=NamedTuple[],opening=dawn.opening,picked=Ref(0),fruit_picked=Ref(0),unavailable=Ref(0))
    plans=LW.D(actor=>LW.D("action"=>"pickup","food_ref"=>1) for actor in (a,b))
    w.positions[b]=(0.,-1.)
    @test LW.island_life_claims(life,w,food,plans)==Dict(16=>[a])
    w.positions[b]=(0.,0.)
    claims=LW.island_life_claims(life,w,food,plans)
    claims[15]=[last(LW.IDS)]
    before=only(crop_view(92,stock;land)["features"])
    LW.island_pick_fruit!(life,claims,stock,123)
    @test claims==Dict(15=>[last(LW.IDS)])
    LW.island_life_refresh!(life,stock)
    @test count(r->r.status=="picked_up",life.receipts)==1
    @test all(r->r.food_kind==LW.RDLBody.FRUIT_FOOD,life.receipts)
    winner=only(keys(life.pending))
    @test !LW.island_life_receive!(life,winner,1)
    @test LW.island_life_receive!(life,winner,2)
    @test !LW.island_life_receive!(life,winner,2)
    w.inventory[winner]+=1
    LW.food_push!(foods,winner,LW.RDLBody.FRUIT_FOOD)
    @test LW.food_audit!(foods,w,stock,0,stores)===nothing
    @test LW.island_life_audit!(life,stock)==0 && stock==[1,0]
    @test patches[1].remaining==1.25
    @test before["tree_crop"].tone=="red"
    @test only(crop_view(92,stock;land)["features"])["tree_crop"]==(seen=false,)
    prior=(;sites=2,opening=dawn.opening,unavailable=0,picked=life.picked[],
        fruit_picked=life.fruit_picked[],remaining=sum(stock))
    @test LW.island_acorns_picked(prior)==0
    io=IOBuffer()
    serialize(io,(state,prior))
    state,prior=deserialize(seekstart(io))
    for day in 93:181
        dawn=LW.island_life_dawn!(state,prior,patches,[true];land,day)
        prior=merge(prior,dawn,(remaining=sum(state[:stock]),))
        @test LW.food_audit!(state[:foods],w,state[:stock],0,stores;
            unavailable_acorns=dawn.unavailable-dawn.fruit_lost,unavailable_fruit=dawn.fruit_lost)===nothing
    end
    @test state[:stock]==[1,0] && prior.unavailable==prior.fruit_lost==10
    @test state[:replenished]==11 && state[:foods].inventory[winner]==[LW.RDLBody.FRUIT_FOOD]
end
