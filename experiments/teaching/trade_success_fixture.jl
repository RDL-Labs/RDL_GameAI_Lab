using Serialization

isdefined(@__MODULE__, :LW) || include(joinpath(@__DIR__, "../../src/lw/LW.jl"))
isdefined(@__MODULE__, :social_training_fixture) ||
    include(joinpath(@__DIR__, "../simple_language/social_vocabulary_training_fixture.jl"))

# 暫定固定・局所実験の初期条件。通常LWからはincludeしない。
# 教室、5回の語彙観測、近接したA/B、魚/果実の有限在庫と試食順は作者設定。
# 60秒の各sessionは5日間の生活ではなく、実取引に先立つ語彙観測fixture。
# sleep=falseで短縮時計を睡眠/忘却へ渡さず、身体・食品の1日は17,280秒のまま。
# 味記憶は実在の試食分をretrieve/eat/ingestして作る。受諾/成功は設定しない。
# teach_language=falseで教示を省略できるが、言語経路自体はONのまま未知を保つ。
# 記録先はclassroom.records/daily、meals、本人の味/語彙MB、食品消費台帳。
# 将来は通常の教示・教材提供・出会いの経験へ置換し、このfixtureは通常接続しない。
const TRADE_SUCCESS_FIXTURE_RULES = (
    sessions=5, session_us=60_000_000, frame_us=1_000_000,
    tasting_start_us=300_000_000, trade_start_us=310_000_000,
    physical_day_seconds=17_280., initial_reserve=70.,
    stock_units=12, displayed_cap=4, tasting_quality=2)

"""Consume one owned sample through the ordinary food/body/taste APIs.

The local lesson owns the operation ID, so replay cannot repeat retrieval,
ingestion or taste credit after the world's eat receipt has been cached.
"""
function trade_success_fixture_taste!(world, foods, stores, map, gut, actor,
        kind, now, operation, meals; home=(0., 0.))
    previous_index=findfirst(row->row["operation"]==operation, meals)
    if previous_index!==nothing
        previous=meals[previous_index]
        (previous["actor"], previous["kind"], previous["us"])==(actor, kind, now) ||
            error("conflicting trade-training tasting operation")
        return deepcopy(previous)
    end
    LW.body_alive(world.bodies[actor]) || error("tasting participant unavailable")
    LW.can_ingest(gut) || error("tasting participant full")
    LW.item_at_home(world,home,actor) ||
        error("tasting retrieval requires camp contact")
    foods.personal[actor][kind]>0 || error("tasting sample unavailable")
    world.seconds=now/1_000_000
    quality=TRADE_SUCCESS_FIXTURE_RULES.tasting_quality
    before_stock=copy(foods.personal[actor])
    before_samples=get(get(get(map,"food_taste_experiences",LW.D()),
        LW.food_taste_key(kind,quality),LW.D()),"samples",0)
    LW.food_retrieve!(foods,actor,false,gut,LW.body_energy(world.bodies[actor]);kind,quality)
    stores[actor]-=1
    world.inventory[actor]+=1
    premeal=world.bodies[actor]
    meal_index=LW.food_meal_index(foods,actor,gut,LW.body_energy(premeal),kind;quality)
    meal_index>0 || error("retrieved tasting sample missing")
    prepared_us=LW.food_prepared_us(foods,actor,meal_index)
    deadline=LW.food_inventory_deadline(foods,actor,meal_index)
    receipt=LW.communicate!(world,actor,operation,"eat",nothing,nothing)
    receipt["status"]=="ate" || error("trade-training tasting did not execute")
    # Same as normal day.jl: custody is committed; energy belongs to digestion.
    world.bodies[actor]=premeal
    liking=LW.food_fresh_ingest!(map,gut,kind,quality,LW.body_energy(premeal),now;prepared_us)
    LW.food_remove!(foods,actor,meal_index)
    LW.food_record_meal!(foods,actor,kind,liking,now;quality)
    world.bodies[actor]=LW.digest!(gut,world.bodies[actor],1.;action="eat")
    world.seconds=(now+TRADE_SUCCESS_FIXTURE_RULES.frame_us)/1_000_000
    record=LW.D("operation"=>operation,"actor"=>actor,"kind"=>Int(kind),
        "quality"=>quality,"us"=>now,"status"=>receipt["status"],"liking"=>liking,
        "prepared_us"=>prepared_us,"deadline"=>deadline,
        "before_stock"=>before_stock,"after_stock"=>copy(foods.personal[actor]),
        "samples_before"=>before_samples,
        "samples_after"=>map["food_taste_experiences"][LW.food_taste_key(kind,quality)]["samples"])
    push!(meals,record)
    LW.food_audit!(foods,world,Int[],0,stores)
    LW.food_age_audit!(foods)
    deepcopy(record)
end

function trade_success_stock_snapshot(fixture)
    Dict(actor=>copy(fixture.foods.personal[actor]) for actor in LW.IDS)
end

function trade_success_audit!(fixture)
    LW.item_audit!(fixture.items,fixture.world)
    LW.food_audit!(fixture.foods,fixture.world,Int[],0,fixture.stores)
    LW.food_age_audit!(fixture.foods)
    nothing
end

function trade_success_fixture(seed=73; teach_language=true,
        stock_units=TRADE_SUCCESS_FIXTURE_RULES.stock_units)
    teach_language isa Bool || error("trade-training language flag must be Bool")
    stock_units isa Integer && !(stock_units isa Bool) && stock_units>=0 ||
        error("trade-training stock must be a nonnegative integer")
    classroom=social_training_fixture(;days=TRADE_SUCCESS_FIXTURE_RULES.sessions,seed)
    schedule=LW.configured_social_training_schedule(
        ;days=TRADE_SUCCESS_FIXTURE_RULES.sessions,
        day_us=TRADE_SUCCESS_FIXTURE_RULES.session_us)
    classroom=merge(classroom,(schedule=schedule,))
    for state in values(classroom.states)
        LW.configured_social_training_setup!(state,true;
            days=TRADE_SUCCESS_FIXTURE_RULES.sessions,
            day_us=TRADE_SUCCESS_FIXTURE_RULES.session_us)
    end
    teach_language && social_training_run!(classroom;sleep=false)

    world=classroom.world;states=classroom.states;maps=classroom.maps;yaw=classroom.yaw
    actors=Tuple(classroom.learners[1:2]);bystander=classroom.learners[3]
    home=(0.,0.)
    world.positions[actors[1]]=home
    world.positions[actors[2]]=(.5,0.)
    world.positions[bystander]=(100.,100.)
    yaw[actors[1]]=90.;yaw[actors[2]]=-90.
    # Physical initialization happens once; no later episode replenishes stock.
    for actor in LW.IDS
        world.inventory[actor]=0
        world.hearing[actor]=true
    end
    guts=Dict(actor=>LW.RDLBody.Digestion(;macronutrients=true,
        reserve=TRADE_SUCCESS_FIXTURE_RULES.initial_reserve,
        day_seconds=TRADE_SUCCESS_FIXTURE_RULES.physical_day_seconds) for actor in actors)
    for actor in actors
        bridge=guts[actor].macro_body
        world.bodies[actor]=LW.RDLBody.HumanBody(bridge.body,bridge.hours_per_second)
    end
    fruit=Int(LW.RDLBody.FRUIT_FOOD);fish=Int(LW.RDLBody.COOKED_FISH)
    initial_stocks=Dict(actor=>zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS)) for actor in LW.IDS)
    initial_stocks[actors[1]][fish]=Int(stock_units)
    initial_stocks[actors[2]][fruit]=Int(stock_units)
    for actor in actors,kind in (fruit,fish)
        initial_stocks[actor][kind]+=1
    end
    stores=Dict(actor=>sum(initial_stocks[actor]) for actor in LW.IDS)
    spec=(typed_food=true,game_proficiency=false,food_batch_expiry=true,
        portable_items=Any[],
        initial_personal_food_counts=Dict(Symbol(actor)=>initial_stocks[actor] for actor in LW.IDS))
    foods=LW.food_resources(spec,world,Any[],Int[],0,stores)
    items=LW.portable_items(spec,world)
    relations=Dict(actor=>LW.social_relations_state(actor;relational=true) for actor in classroom.learners)
    meals=Any[]
    meal_number=0
    for actor in actors,kind in (fruit,fish)
        now=TRADE_SUCCESS_FIXTURE_RULES.tasting_start_us+meal_number*TRADE_SUCCESS_FIXTURE_RULES.frame_us
        trade_success_fixture_taste!(world,foods,stores,maps[actor],guts[actor],actor,
            kind,now,"trade-success:taste:$actor:$kind",meals;home)
        meal_number+=1
    end
    now=TRADE_SUCCESS_FIXTURE_RULES.trade_start_us
    world.seconds=now/1_000_000
    # Publicly displayed quantities are capped terms, not a private-stock view.
    cap=min(TRADE_SUCCESS_FIXTURE_RULES.displayed_cap,Int(stock_units))
    announced_terms=Dict(actors[1]=>(kind=fish,cap=cap),actors[2]=>(kind=fruit,cap=cap))
    fixture=(;world,foods,items,stores,states,maps,guts,relations,home,yaw,actors,
        announced_terms,now,meals,bystander,learners=classroom.learners,classroom,
        initial_stocks=deepcopy(initial_stocks))
    trade_success_audit!(fixture)
    fixture
end
