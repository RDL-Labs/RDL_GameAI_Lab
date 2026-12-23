include("life_summer.jl")

@testset "Camp selection for a new summer cohort" begin
    @test summer_options(String[])==(anchor=LW.ISLAND_DISTRICT.anchor,deer_enabled=true)
    @test summer_options(["--camp=east"]).anchor==LW.ISLAND_DISTRICT.anchor
    @test summer_options(["--camp=coast","--no-deer"])==
        summer_options(["--no-deer","--camp=1748,86"])==(anchor=SUMMER_CAMPS.coast,deer_enabled=false)
    @test summer_anchor("-64,2")==(-64,2)
    @test_throws ArgumentError summer_options(["--camp=coast","--camp=east"])
    @test_throws ArgumentError summer_options(["--camp=other"])
    @test_throws ArgumentError summer_options(["--camp=12,14,16"])
    @test_throws ArgumentError summer_options(["--unknown"])
end

@testset "Wild fruit follows a pickup, not a sample or a repeated crossing" begin
    a,b=LW.IDS
    fruit=Dict{String,NamedTuple}()
    returned=Dict{String,NamedTuple}()
    stamp=(now_us=(DAY-1)*1_000_000,local_us=(DAY-1)*1_000_000,world_day=496)
    id="op:$(stamp.now_us):$a"
    cargo=Dict(a=>[nothing,id],b=>["op:$(stamp.now_us):$b"])
    receipts=[(actor=a,cell=10,status="picked_up",food_kind=LW.RDLBody.FRUIT_FOOD),
              (actor=b,cell=11,status="picked_up"),
              (actor=last(LW.IDS),cell=10,status="not_found",food_kind=LW.RDLBody.FRUIT_FOOD)]
    activity=LW.D("events"=>Any[])
    summer_receipts!(fruit,returned,stamp,receipts,activity,cargo)
    @test only(keys(fruit))==id && isempty(returned)
    for sec in (1,3)
        now_us=(DAY+sec)*1_000_000
        arrival=(;now_us,local_us=sec*1_000_000,world_day=497)
        for actor in (a,b)
            push!(activity["events"],LW.D("kind"=>"returns","actor"=>actor,"us"=>now_us+1_000_000))
        end
        summer_receipts!(fruit,returned,arrival,[],activity,cargo)
    end
    @test only(values(returned))==(source=(day=496,actor=a,cell=10),actor=a,day=497,sec=2)
end

@testset "Daily projection keeps the pickup and hidden portions separate" begin
    stock=[2,0]
    patches=[Deer.AcornPatch(0.,1.85,0.),Deer.AcornPatch(0.,1.2,0.)]
    state=Dict(:stock=>stock,:foods=>(added=zeros(Int,8),),:replenished=>0)
    prior=(sites=2,opening=5,unavailable=2,picked=1,remaining=2)
    dawn=LW.island_life_dawn!(state,prior,patches,[true,false])
    @test stock==[1,0] && dawn.lost==1 && dawn.gained==0
    @test dawn.unavailable==3 && dawn.opening==5
    life=(;patches,exposed=[true,false],opening=dawn.opening,unavailable=Ref(dawn.unavailable),
        picked=Ref(1),pending=Dict(),receipts=[])
    LW.island_life_refresh!(life,stock)
    @test LW.island_life_audit!(life,stock)==3
    prior=merge(prior,(remaining=1,unavailable=3))
    next=LW.island_life_dawn!(state,prior,patches,[true,true])
    @test stock==[1,1] && next.gained==1 && next.lost==0
    @test next.opening==6 && next.unavailable==3
    @test state[:replenished]==state[:foods].added[LW.RDLBody.RAW_ACORN]==1
    @test getfield.(patches,:remaining)==[1.85,1.2]
end

@testset "A crossing, a food trip, a pickup and a carried return are distinct" begin
    w=LW.world(true);a=first(LW.IDS);home=LW.ISLAND_DISTRICT.local_home
    trips=Dict(id=>life_trip() for id in LW.IDS)
    stats=Dict(id=>life_day_metrics() for id in LW.IDS)
    last_action=Dict{String,Any}(id=>("night","sleep_external_gate") for id in LW.IDS)
    cargo=Dict(id=>String[] for id in LW.IDS)
    for id in LW.IDS
        w.positions[id]=home
    end
    activity=LW.D()
    LW.home_activity_attach!(activity,w.positions,home,0)
    h=activity["home_activity"]
    function measure(sec,dx;leg="food",pickup=false)
        stamp=(now_us=sec*1_000_000,local_us=sec*1_000_000)
        w.positions[a]=home.+(dx,0.)
        last_action[a]=("exploration",leg,pickup ? "pickup" : "walk",nothing,pickup ? "picked_up" : "performed")
        receipts=pickup ? [(actor=a,status="picked_up",cell=1)] : NamedTuple[]
        pickup && push!(cargo[a],"op:1:npc_a")
        LW.home_activity_position!(h,a,w.positions[a],home,length(cargo[a]),stamp.now_us+1_000_000,DAY*1_000_000)
        life_measure!(stats,trips,stamp,w,last_action,receipts,h,cargo)
    end
    measure(0,2.);measure(1,1.)
    @test h["actors"][a]["returns"]==1 && stats[a]["food_returns"]==0
    measure(2,7.);measure(3,8.);measure(4,1.;leg="home")
    @test stats[a]["food_trips"]==stats[a]["food_returns"]==1
    @test stats[a]["after_pickup"]==0
    measure(5,10.);measure(6,10.;pickup=true)
    @test stats[a]["attempts"]==stats[a]["picked"]==1
    @test stats[a]["food_returns"]==1 && trips[a]["search"]
    # Change only the observer's day, preserving the active trip.
    stats[a]=life_day_metrics()
    measure(DAY,1.;leg="home");measure(DAY+1,0.;leg="home")
    @test stats[a]["food_returns"]==stats[a]["after_pickup"]==stats[a]["carried_back"]==1
    @test stats[a]["food_trips"]==0 && !trips[a]["search"]
end

struct EndOfProbe <: Exception end
if !isempty(ARGS)
    @testset "Restore the actual first day without re-enrolment" begin
        dir=only(ARGS)
        input=JSON3.read(read(joinpath(dir,"input.json"),String))
        joined=deserialize(joinpath(dir,"joined-391.jls"))
        @test LW.island_life_check_resume(joined,input,Deer)==1
        @test_throws ArgumentError LW.island_life_check_resume(merge(joined,(cells=reverse(joined.cells),)),input,Deer)
        stats=Dict(a=>life_day_metrics() for a in LW.IDS)
        trips=Dict(a=>life_trip() for a in LW.IDS)
        before=copy(joined.state[:foods].added)
        function probe(stamp,w,last,receipts,h,cargo)
            @assert !stamp.first_day && stamp.world_day==392 && w===joined.state[:w]
            life_measure!(stats,trips,stamp,w,last,receipts,h,cargo)
            stamp.local_us==61_000_000 && throw(EndOfProbe())
        end
        @test_throws EndOfProbe LW.island_life_continue!(joined,input;ecology=Deer,observe_tick=probe)
        @test joined.saved.run.trial.island_run.herd.tick==391*DAY+62
        @test joined.state[:foods].added==before
        @test all(a->joined.state[:mb_maps][a]["place_mb"]["complete"],LW.IDS)
        @test sum(joined.state[:stock])+sum(m["picked"] for m in values(stats))==146
    end
end
