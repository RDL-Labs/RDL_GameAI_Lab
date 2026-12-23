# A tiny island with a river on one side and ocean on the other. Exercise
# the actual pickup ledger without requiring a long-running deer archive.
using Test, Serialization, JSON3
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

mutable struct ShellfishTestClock
    tick::Int
end

@testset "Coastal beds, hand pickup and camp meal" begin
    habitat=LW.LWGrazing.H
    ecology=LW.LWGrazing.DeerHerd
    body=LW.RDLBody
    raw,cooked=body.RAW_SHELLFISH,body.COOKED_SHELLFISH
    terrain=(n=32,surface=fill(habitat.GRASSLAND,32,32))
    terrain.surface[6,:].=habitat.WATER
    terrain.surface[7,:].=habitat.BANK
    plot()=LW.district_plot(terrain,19,(0,6),48,136)
    @test !LW.district_shellfish!(NamedTuple[],plot(),NamedTuple[])
    terrain.surface[25:end,:].=habitat.OCEAN
    sites=NamedTuple[]
    cells=Int[]
    production=Vector{Int}[]
    @test LW.district_shellfish!(sites,plot(),NamedTuple[];cells,production)
    land=JSON3.read(JSON3.write(merge(plot(),(;production))))
    @test length(sites)==length(production)==length(cells)>1 && allunique(cells)
    for (j,f) in pairs(sites)
        @test f.x==15 && f.food_kind==raw && !LW.fishing_site(f) && !f.renewable
        @test f.stock==3
        schedule=production[j]
        @test length(schedule)==1440 && sum(schedule)==279 && all(in(0:1),schedule)
        for start in 0:360:1080
            @test sum(schedule[start+1:start+90])==27
            @test sum(schedule[start+91:start+180]) in (22,23)
            @test sum(schedule[start+181:start+270])==18
            @test sum(schedule[start+271:start+360]) in (2,3)
        end
        @test production[j]==LW.district_production(terrain,cells[j],f,j)
        @test all(i->hypot(sites[i].x-f.x,sites[i].z-f.z)>=LW.ISLAND_DISTRICT.shellfish_gap,1:j-1)
    end
    shellfish_only=LW.island_life_sites((acorns=(patches=Dict(),),),cells,sites,ecology)
    @test isempty(shellfish_only.fruit_sites) && isempty(shellfish_only.patches)
    @test length(shellfish_only.shellfish_sites)==length(sites)
    stock=[f.stock for f in sites]
    stock[1]=1
    x,z=sites[1].x,sites[1].z
    w=LW.world(true)
    w.obstacles=[]
    for a in LW.IDS
        w.positions[a]=(x-.7,z)
        w.inventory[a]=0
    end
    a,b=LW.IDS
    stores=Dict(actor=>0 for actor in LW.IDS)
    foods=LW.food_resources((typed_food=true,food_batch_expiry=true),w,sites,stock,0,stores)
    state=Dict{Symbol,Any}(:stock=>stock,:foods=>foods,:replenished=>0)
    run=(trial=(island_run=(herd=ShellfishTestClock(0),),),)
    life=(;cells,shellfish_only...,run,ecology,settings=nothing,deer_enabled=false,
        receipts=NamedTuple[],pending=Dict{String,Int}(),opening=sum(stock),
        picked=Ref(0),fruit_picked=Ref(0),unavailable=Ref(0))
    observe()=LW.visible_food_sites(w.positions[a],90.,sites,stock,(),(0,),1.,nothing,nothing)
    first_seen=first(observe()[1])
    @test first_seen["appearance"]==body.FOOD_APPEARANCE[raw] && !haskey(first_seen,"acquisition")
    memory=LW.mb_map_state(a;chunks=true)
    loop=LW.BasicLoop("coastal-food";probabilistic=true,seed=1)
    LW.acquisition_targets!(memory,observe()[1],loop,0;fishing_available=false,home=LW.D("distance"=>10.))
    rows=last(memory["acquisition"]["records"])["candidates"]
    candidate=only(filter(row->row["ref"]==first_seen["ref"],rows))
    @test candidate["technique"]=="pickup"
    @test candidate["preparation_seconds"]==body.FOOD_PROCESS_TICKS[raw]+LW.mb_travel_seconds(10.)
    plans=LW.D(actor=>LW.D("action"=>"pickup","food_ref"=>first_seen["ref"]) for actor in (a,b))
    w.positions[b]=(x-2.,z)
    @test LW.island_life_claims(life,w,sites,plans)==Dict(first(cells)=>[a])
    w.positions[b]=w.positions[a]
    LW.island_life_step!(life,(world_us=0,),w,sites,stock,plans)
    @test stock[1]==0 && observe()[2]==[0]
    @test sort([r.status for r in life.receipts])==["not_found","picked_up"]
    @test all(r->r.food_kind==raw && r.deer_request==0,life.receipts)
    actor=only(keys(life.pending))
    @test LW.island_life_receive!(life,actor,1)
    @test !LW.island_life_receive!(life,actor,1)
    w.inventory[actor]+=1
    LW.food_push!(foods,actor,raw;deadline=LW.food_acquisition_deadline(foods,1))
    @test LW.island_life_audit!(life,stock)==0
    @test life.picked[]==life.shellfish_picked[]==1 && life.fruit_picked[]==0
    @test LW.food_audit!(foods,w,stock,0,stores)===nothing
    @test LW.food_meal_index(foods,actor,nothing,50.,raw)==0
    facilities=LW.district_camp_features(;shellfish=true).facilities
    forecast(pos)=LW.food_use_forecast(LW.mb_map_state(actor),foods,actor,raw,true,
        nothing,50.,facilities,pos;held=true)
    @test forecast(w.positions[actor])===nothing
    w.positions[actor]=LW.ISLAND_DISTRICT.local_home
    @test forecast(w.positions[actor]).output==cooked
    @test all(_->LW.food_process!(foods,actor;kind=raw)=="processing",1:119)
    @test LW.food_process!(foods,actor;kind=raw)=="processed"
    @test LW.food_meal_index(foods,actor,nothing,50.,cooked)==1
    @test LW.food_remove!(foods,actor,1)==cooked
    LW.food_record_meal!(foods,actor,cooked,body.FOOD_LIKING[cooked],0)
    w.inventory[actor]-=1
    w.consumed+=1
    @test LW.food_audit!(foods,w,stock,0,stores)===nothing

    # Cross the summer fruit drop. No deer debit, no spoilage in the beds,
    # and exactly one replacement in five autumn days.
    prior=(sites=length(sites),opening=life.opening,unavailable=0,remaining=sum(stock),
        picked=life.picked[],shellfish_picked=life.shellfish_picked[],fruit_picked=life.fruit_picked[])
    @test LW.island_acorns_picked(prior)==0
    stream=IOBuffer()
    serialize(stream,(state,prior))
    state,prior=deserialize(seekstart(stream))
    for day in 181:185
        dawn=LW.island_life_dawn!(state,prior,[],Bool[];land,day)
        @test dawn.lost==dawn.fruit_lost==0
        @test LW.food_audit!(state[:foods],w,state[:stock],0,stores)===nothing
        prior=merge(prior,dawn,(remaining=sum(state[:stock]),))
    end
    @test state[:stock][1]==1 && all(==(3),state[:stock][2:end])
    @test state[:replenished]==state[:foods].added[raw]==1

    # Independent district. Compare across spring and the four-year wrap,
    # plus the original 360-day archives. Do not bank missed whole portions.
    site=merge(first(sites),(renewable=true,))
    scene=(;landscape=land,home=(0.,6.),positions=[(0.,6.)],food=sites)
    @test LW.validate_district(scene,false,1,0)===nothing
    old=[Int[d%4==0 for d in 1:360] for _ in sites]
    oldland=merge(plot(),(production=old,))
    @test LW.validate_district(merge(scene,(landscape=oldland,)),false,1,0)===nothing
    for (schedule,offset) in ((production[1],0),(old[1],-1))
        local_land=(first_day=351,production=[schedule])
        remaining=[site.stock]
        days=352:1510
        actual=map(days) do day
            day>=361 && fill!(remaining,0)
            LW.district_replenish!(remaining,[site],local_land,day-local_land.first_day)
        end
        @test actual==[day<361 ? 0 : schedule[mod1(day+offset,length(schedule))] for day in days]
    end
end
