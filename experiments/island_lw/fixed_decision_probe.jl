# Read-only diagnostic for the fixed-decision audit. These are observations
# about this revision, not required outcomes for future policies or CI.
include(joinpath(@__DIR__, "..", "..", "src", "lw", "LW.jl"))
const D = LW.D
const SECOND = 1_000_000

function cross_goal_search()
    signature = "red:mid:1|grey:near:2"
    frame = (key="a", anchor=0., signature=signature)
    memory = D("actor"=>"test", "current"=>frame, "current_us"=>0, "next_search_us"=>0,
        "recognition"=>LW.mb_recognition_state(), "navigation_mode"=>"goal_cues", "searches"=>0,
        "nodes"=>D("a"=>D("signature"=>signature, "home"=>false, "food"=>false),
                   "b"=>D("signature"=>"blue:near:1", "home"=>true, "food"=>false)),
        "chunks_enabled"=>false, "edges"=>D("e"=>D("from"=>"a", "to"=>"b", "action"=>"walk",
            "offset"=>0., "distance"=>.5, "samples"=>2, "matches"=>2, "misses"=>0, "energy_sum"=>1.)),
        "routes"=>LW.mb_route_state(), "records"=>Any[], "expanded"=>0, "proposals"=>0)
    move = D("energy"=>D("rows"=>[D("ref"=>"2","cost"=>1.)]))
    LW.mb_simulate!(memory,move,"food",5.,2.,80.,0.,0)
    println("Initial food search: ",memory["recognition"]["rejections"])
    for (seconds,energy,reset) in ((1,80.,false),(1,80.,true),(63,80.,false),(64,80.,false),
                                   (64,20.,false),(64,20.1,false))
        branch = deepcopy(memory)
        branch["current_us"] = seconds*SECOND
        reset && (branch["next_search_us"]=0)
        routes = LW.mb_simulate!(branch,move,"home",5.,2.,energy,0.,branch["current_us"])
        println((;seconds,energy,reset,home_proposals=length(routes)))
    end
end

function confirmation_and_approach()
    distance = LW.home_distance_state()
    for _ in 1:25
        LW.home_distance_profile!(distance,nothing)
        LW.observe_home_distance!(distance,nothing)
    end
    println((;first_offer=length(LW.home_distance_candidates(distance)),
        selected=distance["scan_selected"], unresolved=distance["unresolved"], wait=distance["cooldown"]))
    arrival = LW.goal_arrival_state()
    memory = D("goal_arrival"=>D("food"=>arrival))
    food(ref,d) = D("ref"=>ref,"distance"=>d,"right"=>0.,"forward"=>d)
    LW.goal_arrival_update!(arrival,food(1,4.),1,1.,0)
    LW.goal_arrival_update!(arrival,food(1,14.),1,1.,SECOND)
    for n in 1:61
        other = food(2,2.)
        # The normal day tests the visible-food switch before advancing the timer.
        allowed = LW.configured_visible_food_approach(memory,[other],nothing,nothing)
        LW.goal_arrival_advance!(arrival,nothing)
        LW.goal_arrival_update!(arrival,other,2,1.,(n+1)*SECOND)
        n in (1,59,60,61) && println((;n,allowed,mode=arrival["mode"]))
    end
end

function aid_windows()
    fruit, shell = LW.RDLBody.FRUIT_FOOD, LW.RDLBody.RAW_SHELLFISH
    for kinds in ([shell,fruit],[fruit,shell])
        println((;kinds,selected=LW.aid_response_food(kinds,nothing,false)))
    end
    # Isolate the second step of the two-action reply. The food is already
    # in the responder's hand; contacts, request, recipient and food are identical.
    sender, giver = LW.IDS[1:2]
    for seconds in (2,3,4,5)
        world = LW.world(true)
        LW.communicate!(world,sender,"ask","request",giver)
        request = only(LW.observe(world,giver)["messages"])
        relation = D("aid_delivery"=>D("target"=>sender,"food_kind"=>fruit,"reply_to"=>request["id"],
            "deadline_us"=>LW.AID_RESOURCE_RULES.reply_window_us))
        world.seconds = seconds
        observation = LW.observe(world,giver)
        plan = LW.aid_response_continue!(relation,[fruit],observation["others"],seconds*SECOND)
        result = plan===nothing ? "no plan" : LW.communicate!(world,giver,"reply",plan["action"],
            plan["target"],plan["reply_to"];food_kind=fruit)["status"]
        println((;seconds,inbox=length(observation["messages"]),result))
    end
end

function rest_review()
    fire_memory = D()
    gut = LW.Digestion(macronutrients=true)
    body = LW.configured_capacity_attach(LW.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second))
    resting_body=deepcopy(body)
    resting_body.activity_capacity.fatigue=.8
    rest_rows=[D("ref"=>"0","cost"=>1.,"clear"=>true)]
    for seconds in (0,127,128)
        # Freeze position and fatigue. Include the handoff if the house was selected.
        rest=LW.configured_camp_break!(fire_memory,(x=3.,z=0.,radius=.6),(0.,0.),(1.,0.),0.,
            rest_rows,seconds*SECOND,17_280*SECOND,resting_body;
            enabled=true,at_home=true,available=true,free=true,blocked=false,night=false,seed=1)
        fire = fire_memory["configured_fire_rest"]
        println((;seconds,opportunities=fire["opportunities"],place_draws=fire["choices"],
            choice=rest.deferred ? "continue" : rest.plan["method"]))
    end
    # Start an already selected trip home. Freeze the body, load and distance.
    loop = LW.BasicLoop("probe";probabilistic=true,seed=1)
    for seconds in (63,64)
        memory = D()
        capacity = LW.configured_capacity_state!(memory)
        capacity["mode"]="home"
        capacity["next_us"]=64*SECOND
        mode = LW.configured_capacity_request!(memory,body,D("distance"=>2.),false,0,seconds*SECOND,loop)
        println((;seconds,capacity_draws=length(capacity["records"]),mode))
    end
end

function house_wake()
    state = LW.configured_house_state()
    state["day"] = 0
    for now in (1,2)
        wake = LW.configured_house_wake!(state,now*SECOND,17_280*SECOND,.2;inside=true)
        println((;now,wake,mode=state["mode"],wakeups=state["wakeups"]))
    end
end

function steering()
    body = LW.HumanBody(LW.RDLBody.Macronutrients.MacroBody(),24/17280)
    world = (bodies=[body], inventory=[0], positions=[(0.,0.)], obstacles=[])
    obstacles = D("source"=>"test","coverage"=>"complete","output_limited"=>false,"items"=>[])
    rho = D("source"=>D("observation"=>"test"),"coverage"=>"complete",
            "output_limited"=>false,"groups"=>[],"rho"=>"fine")
    structures = D("source"=>"test","observation"=>rho)
    move = D("energy"=>D("rows"=>[D("ref"=>string(i),"cost"=>1.) for i in 0:4]))
    target = D("right"=>0.,"forward"=>8.,"distance"=>8.)
    for plan in LW.search_candidates(move,target,(probabilistic=true,))
        plan["action"]=="walk" || continue
        applied = LW.steer_structure!(plan,target,obstacles,structures,world,1,[0.],_ -> 1.)
        println((;method=plan["method"],applied,angle=get(plan,"approach_angle",nothing)))
    end
end

cross_goal_search()
confirmation_and_approach()
aid_windows()
rest_review()
house_wake()
steering()
