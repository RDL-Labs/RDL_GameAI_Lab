# Trusted six-zone replay only. The itinerary is a test input, not a policy.
include("four_actors.jl")
include("window_391.jl")

const TRAVEL_POSITIONS=((5.,6.),(0.,11.),(-5.,6.),(0.,1.))
const TRAVELLER="npc_c"
const START=TRAVEL_POSITIONS[3]
const NEAR_TREE=(-23.,19.)
const FAR_TREE=(-105.,23.)
const LEGS=((7400,NEAR_TREE),(7501,FAR_TREE),(8500,NEAR_TREE),(8700,START),
    (8800,NEAR_TREE),(8860,FAR_TREE),(9110,NEAR_TREE),(9300,START))
const PICKS=(7500,7700,9100)

function journey(source)
    println("Days 361–363 deer alone. Day 364 A/B/D at camp, C two scripted walks ",
        LEGS,". Pickups ",PICKS,". No replenishment. Natural herd and weather.")
    flush(stdout)
    input_sha=bytes2hex(open(sha256,source))
    saved=deserialize(source)
    @test saved.run.elapsed==360 && saved.layout==:zones && saved.whole_herd && saved.version==VERSION
    (;run,model,acorn_decay,place_checks,whole_herd)=saved
    options=(;ecology=Deer,acorn_decay,place_checks,whole_herd)
    for day in 361:363
        LW.island_day!(run,model;day,options...)
    end
    island=run.trial.island_run
    herd=island.herd
    world=herd.world
    ground=model.forage.ground
    window=LW.island_observation_window(island,model.forage)
    camp=LW.island_encounter_camp(window,TRAVEL_POSITIONS)
    g=LW.island_gathering(camp,ground;mobile=true)
    actor=TRAVELLER
    position()=camp.people.positions[actor]
    cell(p)=H.cell(world,(p.+Tuple(camp.land.origin))...)
    near,far=cell(NEAR_TREE),cell(FAR_TREE)
    @test LW.district_cell(camp.land,FAR_TREE)==0
    @test LW.island_patch_sample(g,actor,FAR_TREE)===nothing
    @test LW.island_patch_sample(g,actor,NEAR_TREE).cell==near
    samples=NamedTuple[]
    crossings=NamedTuple[]
    receipts=NamedTuple[]
    walk_count=Ref(0)
    distance=Ref(0.)
    prior=Ref(START)
    bites=NamedTuple[]
    intake=Ref(0.)
    previous_stock=Ref(0.)
    function observe(t)
        s=t.local_us÷1_000_000
        7400<=s<=9500 || return
        p=position()
        if p!=prior[]
            move=hypot((p.-prior[])...)
            @assert move<=LW.RDLBody.BODY_ACTION.walk_distance+1e-12
            walk_count[]+=1
            distance[]+=move
            inside(q)=LW.district_cell(camp.land,q)>0
            if inside(p)!=inside(prior[])
                push!(crossings,(;s,p,inside=inside(p)))
            end
            land=LW.island_actor_land(g,actor)
            k=cell(p)
            @assert LW.island_cell_from_district(land,p)==k
            @assert land.surface[LW.district_cell(land,p)]==world.material[k]
            prior[]=p
        end
        stock=ground.acorns.patches[near].remaining
        eaten=ground.acorns.intake[14].consumed
        if 7701<=s<=8500 && stock<previous_stock[]
            @assert LW.island_patch_sample(g,actor,NEAR_TREE)===nothing
            @assert herd.animals.current_cell[14]==near && herd.alive[14]
            @assert isapprox(previous_stock[]-stock,eaten-intake[];atol=1e-10)
            push!(bites,(;s,amount=eaten-intake[]))
        end
        previous_stock[]=stock
        intake[]=eaten
        if s in (7400,7500,7501,7700,7701,8500,8700,8800,9100,9101,9400)
            local_near=LW.island_patch_sample(g,actor,NEAR_TREE)
            local_far=LW.island_patch_sample(g,actor,FAR_TREE)
            @assert LW.island_patch_sample(g,"npc_a",NEAR_TREE)==(;cell=near,stock)
            @assert LW.island_patch_sample(g,"npc_a",FAR_TREE)===nothing
            push!(samples,(;s,p,local_near,local_far,inventory=g.people.inventory[actor]))
        end
        s-1 in PICKS && push!(receipts,(;second=s-1,only(g.receipts)...))
    end
    function walks(t)
        s=t.local_us÷1_000_000
        (s<first(LEGS)[1] || s>9400 || s in PICKS) && return ()
        _,target=LEGS[findlast(pair->first(pair)<=s,LEGS)]
        position()==target ? () : (actor=>target,)
    end
    pickups(t)=t.local_us÷1_000_000 in PICKS ? (actor,) : ()
    report=LW.island_day!(run,model;day=364,joined_day=364,options...,observe,gathering=g,
        request_pickups=pickups,request_walks=walks)
    start,at_near,left_near,at_far,left_far,away,back,home,again,retry,finish=samples
    deer_taken=sum(b->b.amount,bites;init=0.)
    println((;receipts,crossings,deer_taken,steps=walk_count[],finish))
    @test length(crossings)==4 && [r.inside for r in crossings]==[false,true,false,true]
    @test at_near.p==back.p==NEAR_TREE && at_far.p==away.p==again.p==FAR_TREE
    @test start.p==home.p==finish.p==position()==START
    @test all(a->g.people.positions[a]==TRAVEL_POSITIONS[findfirst(==(a),LW.IDS)],LW.IDS)
    @test away.local_near===nothing && home.local_far===nothing
    @test left_near.local_near.stock≈at_near.local_near.stock-1
    @test deer_taken>0 && back.local_near.stock≈left_near.local_near.stock-deer_taken
    @test left_far.local_far.stock≈at_far.local_far.stock-1
    @test 0<left_far.local_far.stock<1
    @test left_far.local_far==away.local_far==again.local_far==retry.local_far
    @test [r.cell for r in receipts]==[near,far,far]
    @test [r.status for r in receipts]==["picked_up","picked_up","not_found"]
    @test report.acorns.picked==finish.inventory==length(g.cargo[actor])==2
    @test g.foods.inventory[actor]==fill(LW.RDLBody.RAW_ACORN,2)
    @test sum(f->sum(f.quantity),acorn_decay.falls)≈report.acorns.remaining
    @test input_sha==bytes2hex(open(sha256,source))
    (;input_sha,day=report.day,actor,original=camp.land.extent,origin=camp.land.origin,
        steps=walk_count[],distance=distance[],crossings,samples,receipts,
        deer14=(;taken=deer_taken,seconds=length(bites),first=first(bites).s-1,last=last(bites).s-1),
        report.acorns,report.alive)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("journey_364.jl DAY_360_JLS NEW_OUTPUT")
    ispath(ARGS[2]) && error("choose a fresh output directory")
    result=Ref{NamedTuple}()
    @testset "Two trips beyond the eastern district on day 364" begin
        result[]=journey(ARGS[1])
    end
    mkpath(ARGS[2])
    open(joinpath(ARGS[2],"journey_364.json"),"w") do io
        JSON3.pretty(io,result[])
    end
end
