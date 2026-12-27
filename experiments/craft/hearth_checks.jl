# World only. 暫定固定は試験入力の初期の熾火、材料、距離、投入時刻、作業だけ。
# 通常LWには未接続。個体に火の扱いを教えたり、薪の補充を自動選択したりしない。
include("food_concept_checks.jl")

const HEARTH_TEST_SEED = 20261005
function hearth_trees()
    trees = LW.tree_landscape_scene(HEARTH_TEST_SEED).tree_resources
    branches = [p for id in sort!(collect(keys(trees.trees))) for p in LW.tree_parts(trees,id,:branch,0)]
    (;trees, branches)
end

function check_fire_balance(fire)
    stock = LW.fire_balance(fire)
    @test stock.supplied == stock.dry + stock.damp + stock.burned
    @test stock.burned == (stock.ash+stock.collected)*LW.HEARTH_RULES.wood_per_ash + stock.remainder
    @test all(x->x>=0, stock)
    @test 0 <= fire.ember_s <= LW.HEARTH_RULES.ember_cap_s
end

function fire_sight(fire)
    lamp = LW.fire_visual(fire)
    field = lamp === nothing ? nothing : LW.prepare_local_lighting([lamp])
    site = (x=0.,z=4.)
    seen = LW.visible_food_sites((0.,0.), 0., [site], [1], [], (), 0., field, nothing)[1]
    (;phase=LW.fire_phase(fire), heat=LW.fire_heat_at(fire, (site.x,site.z)),
      illumination=LW.local_illumination(field,(site.x,site.z),0.), visible=!isempty(seen))
end

@testset "Hearth: one tree slot supplies finite flame, heat, local light and ash" begin
    (;trees, branches) = hearth_trees()
    rules = LW.HEARTH_RULES
    fire = LW.Hearth(1.,4.; ember_s=rules.strong_ember_s)
    piece = first(branches)
    @test_throws ArgumentError LW.feed_branch!(fire,trees,piece,0; moisture=NaN)
    @test_throws ArgumentError LW.feed_branch!(fire,trees,first(LW.tree_parts(trees,piece.id,:root,0)),0)
    @test isempty(trees.ready)
    @test LW.feed_branch!(fire,trees,piece,0)
    @test !LW.feed_branch!(fire,trees,piece,0)
    wood = fire.dry_wood
    @test wood == round(Int, piece.size*rules.wood_per_size)
    @test Set(only(r.gives) for r in LW.hearth_uses(:branch)) == Set((:dry_wood,:damp_branch))
    @test Set(r.operation for r in LW.hearth_sources(:dry_wood)) == Set((:dry,:feed_branch))
    @test Set(r.operation for r in LW.hearth_uses(:dry_wood)) == Set((:ignite,:burn))
    @test only(LW.hearth_sources(:wood_ash)).operation == :burn
    @test CRAFT_FISH_DEMO.motion == CRAFT_SHELL_DEMO.motion
    @test CRAFT_HEAT_MOTION in map(r->r.operation,LW.hearth_uses(:heat))
    @test CRAFT_CRUSH_DEMO.motion ∉ map(r->r.operation,LW.hearth_uses(:heat))
    @test LW.fire_heat_at(fire, (1. + rules.heat_radius,4.)) == rules.flame.heat
    @test LW.fire_heat_at(fire, (3.,4.)) == 0
    sights = NamedTuple[]
    intervals = Int[]
    before = deepcopy(fire)
    function observe(hearth, seconds)
        push!(sights, fire_sight(hearth))
        @test last(sights) == fire_sight(hearth)
        push!(intervals, seconds)
    end
    end_s = wood + rules.ember_cap_s + 1
    @test LW.advance_fire!(fire,end_s; expose=observe) == :out
    @test LW.advance_fire!(fire,end_s; expose=observe) == :out
    @test_throws ArgumentError LW.advance_fire!(fire,end_s-1)
    @test getproperty.(sights,:phase) == [:flame,:embers,:faint,:out]
    @test getproperty.(sights,:heat) == [3,2,1,0]
    @test getproperty.(sights,:visible) == [true,false,false,false]
    @test intervals == [wood,rules.ember_cap_s-rules.strong_ember_s+1,rules.strong_ember_s-1,1]
    @test LW.fire_visual(fire) === nothing
    @test fire.burned == wood && fire.hot_s == end_s-1
    for second in 1:end_s
        LW.advance_fire!(before,second)
    end
    @test LW.fire_balance(before) == LW.fire_balance(fire)
    ash = LW.collect_ash!(fire)
    @test ash == div(wood,rules.wood_per_ash) > 0
    @test LW.collect_ash!(fire) == 0
    check_fire_balance(fire)
    @test !LW.feed_branch!(fire,trees,piece,LW.TREE_RENEW_DAYS.branch)
    renewed = first(LW.tree_parts(trees,piece.id,:branch,LW.TREE_RENEW_DAYS.branch))
    @test renewed.generation != piece.generation
    @test LW.feed_branch!(fire,trees,renewed,LW.TREE_RENEW_DAYS.branch)
    @test LW.advance_fire!(fire,end_s+10_000) == :out && fire.burned == wood
    println((;wood, intervals, sights, ash))
end

@testset "Branch moisture, finite embers, and restart across a drying boundary" begin
    (;trees, branches) = hearth_trees()
    rules = LW.HEARTH_RULES
    big = argmax(p->p.size,branches)
    small = argmin(p->p.size,branches)
    fire = LW.Hearth(0,0; ember_s=rules.strong_ember_s)
    @test LW.feed_branch!(fire,trees,big,0; moisture=1.)
    @test LW.fire_phase(fire) == :embers
    @test LW.advance_fire!(fire,1000) == :out
    @test fire.burned == 0 && LW.fire_balance(fire).damp == fire.supplied
    @test LW.feed_branch!(fire,trees,small,0)
    @test LW.fire_phase(fire) == :out
    donor = LW.Hearth(1,0; now_s=1000,ember_s=rules.strong_ember_s)
    @test !LW.share_embers!(fire,donor,1)
    @test !LW.share_embers!(donor,fire,rules.strong_ember_s+1)
    @test !LW.share_embers!(donor,LW.Hearth(4,0;now_s=1000),1)
    @test_throws ArgumentError LW.share_embers!(donor,LW.Hearth(0,0),1)
    @test LW.share_embers!(donor,fire,1)
    @test donor.ember_s+fire.ember_s == rules.strong_ember_s
    @test LW.fire_phase(fire) == :flame
    @test LW.advance_fire!(fire,1001) == :flame
    @test LW.fire_balance(fire).damp > 0
    saved = IOBuffer()
    serialize(saved,fire)
    restored = deserialize(seekstart(saved))
    @test LW.advance_fire!(fire,1_010_000) == :out
    for second in 1002:2000
        LW.advance_fire!(restored,second)
    end
    LW.advance_fire!(restored,fire.now_s)
    @test LW.fire_balance(restored) == LW.fire_balance(fire)
    @test restored.hot_s == fire.hot_s && restored.ember_s == fire.ember_s
    @test isempty(fire.drying) && fire.burned == fire.supplied
    check_fire_balance(fire)

    # A stock that dries exactly as the last glow disappears remains cold.
    exact = LW.Hearth(0,0; ember_s=1)
    weather = LW.BranchWeather(trees)
    fallen = first(p for p in branches if p != big && p != small && LW.branch_exposure(p)==:exposed)
    @test LW.branch_wind!(weather,fallen,:storm,0) == :fallen
    @test LW.feed_branch!(exact,weather,fallen,0; moisture=.5/(fallen.size*rules.drying_s_per_size))
    @test !LW.feed_branch!(exact,weather,fallen,0)
    @test !LW.feed_branch!(exact,trees,fallen,0)
    @test LW.advance_fire!(exact,1) == :out
    @test exact.dry_wood > 0 && exact.burned == 0

    # Same branch, different wetness, equal initial glow.
    arrivals = map((0.,.1,1.)) do moisture
        hearth = LW.Hearth(0,0; ember_s=rules.strong_ember_s)
        stock = hearth_trees()
        @test LW.feed_branch!(hearth,stock.trees,big,0; moisture)
        phases = Tuple{Int,Symbol}[]
        LW.advance_fire!(hearth,1000;expose=(h,n)->push!(phases,(h.now_s,LW.fire_phase(h))))
        check_fire_balance(hearth)
        (;moisture, phases, burned=hearth.burned)
    end
    @test first(arrivals[1].phases) == (0,:flame)
    @test (ceil(Int,.1*big.size*rules.drying_s_per_size),:flame) in arrivals[2].phases
    @test arrivals[1].burned == arrivals[2].burned > arrivals[3].burned == 0
    println((;arrivals, restored_burned=restored.burned))
end

function roast_scene(kind)
    actor = CRAFT_WATCHER
    f = craft_fixture(;held=[kind], equipment=[kind], lessons=(CRAFT_FISH_DEMO,), batch_expiry=true)
    gut = CraftBody.Digestion(;macronutrients=true, reserve=100., day_seconds=17_280.)
    f.world.bodies[actor] = CraftBody.HumanBody(gut.macro_body.body, gut.macro_body.hours_per_second)
    (;f, actor, gut, kind)
end

# 局所試験でだけ焼く作業を指定する。経過は焚き火と共有し、火力が足りない間は作業しない。
function roast_interval!(scene, hearth, seconds)
    (;f, actor, gut, kind) = scene
    active = LW.roasting_facilities(hearth, f.facilities)
    status = "idle"
    for tick in 1:seconds
        kind in f.foods.inventory[actor] || break
        f.world.seconds = hearth.now_s + tick
        now = (hearth.now_s + tick)*1_000_000
        status = LW.configured_processing_work_tick!(f.foods, f.world, actor, kind, active, now).status
        if status == "preparation_unavailable"
            body = first(CraftBody.step(f.world.bodies[actor],"rest",f.world.inventory[actor]))
            f.world.bodies[actor] = LW.digest!(gut, body, 1.; action="rest")
        else
            status in ("processing","processed") || error("unexpected work status $status")
            f.world.bodies[actor] = LW.digest!(gut, f.world.bodies[actor], 1.; action="process_food")
        end
    end
    status
end

@testset "Roasting: hot embers count, faint glow pauses, new fuel resumes" begin
    rules = LW.HEARTH_RULES
    for kind in (CRAFT_SHELL, CRAFT_FISH)
        (;trees, branches) = hearth_trees()
        fire = LW.Hearth(0,.5; ember_s=rules.strong_ember_s)
        @test LW.feed_branch!(fire,trees,branches[1],0)
        work = CraftBody.FOOD_PROCESS_TICKS[kind]
        end_heat = fire.dry_wood + rules.ember_cap_s - rules.strong_ember_s + 1
        @test LW.advance_fire!(fire,end_heat-work+1) == :flame
        scene = roast_scene(kind)
        (;f,actor) = scene
        results = Tuple{Symbol,Int,String}[]
        function cook(h,span)
            push!(results,(LW.fire_phase(h),span,roast_interval!(scene,h,span)))
        end
        @test LW.advance_fire!(fire,end_heat; expose=cook) == :faint
        @test f.foods.progress[actor] == (kind,work-1)
        @test LW.advance_fire!(fire,end_heat+1; expose=cook) == :faint
        @test last(results) == (:faint,1,"preparation_unavailable")
        @test f.foods.progress[actor] == (kind,work-1)
        @test f.foods.inventory[actor] == [kind] && LW.food_prepared_us(f.foods,actor,1) === nothing
        @test LW.feed_branch!(fire,trees,branches[2],0)
        @test LW.advance_fire!(fire,end_heat+2; expose=cook) == :flame
        @test last(results) == (:flame,1,"processed")
        @test first.(results) == [:flame,:embers,:faint,:flame]
        @test f.foods.inventory[actor] == [CraftBody.FOOD_PROCESS_OUTPUT[kind]]
        @test f.foods.work_ticks[actor] == work && f.foods.processed[kind] == 1
        @test LW.food_prepared_us(f.foods,actor,1) == (end_heat+2)*1_000_000
        @test LW.food_audit!(f.foods,f.world,f.stock,0,f.stores) === nothing
        @test LW.food_age_audit!(f.foods) === nothing && LW.food_quality_audit!(f.foods) === nothing
        check_fire_balance(fire)

        far = LW.Hearth(3,.5; ember_s=rules.strong_ember_s)
        @test LW.feed_branch!(far,trees,branches[3],0)
        @test LW.fire_phase(far) == :flame
        distant = roast_scene(kind)
        LW.advance_fire!(far,work;expose=(h,n)->roast_interval!(distant,h,n))
        @test distant.f.foods.work_ticks[actor] == 0 && distant.f.foods.inventory[actor] == [kind]
        println((;heat_run=craft_appearance(kind), results, work, completed=fire.now_s))
    end
end

@testset "One burn heats food, clay and resin over the same intervals" begin
    rules = LW.Materials.CLAY_RULES
    for flame in (rules.firing_seconds-1,rules.firing_seconds)
        (;trees, branches) = hearth_trees()
        resin = first(u for id in sort!(collect(keys(trees.trees))) for u in LW.tree_exudates(trees,id,:resin,0))
        lump = LW.collect_exudate!(trees,resin,0)
        vessel = LW.Materials.World(1,rules.forming_water)
        LW.Materials.wet!(vessel,1)
        LW.Materials.form_bowl!(vessel,1)
        @test LW.Materials.expose!(vessel,1,rules.forming_water*rules.drying_seconds_per_unit) == :dry
        scene = roast_scene(CRAFT_SHELL)
        fire = LW.Hearth(0,.5; ember_s=LW.HEARTH_RULES.strong_ember_s)
        @test LW.feed_branch!(fire,trees,first(branches),0)
        wood = fire.dry_wood
        LW.advance_fire!(fire,wood-flame)
        baseline = deepcopy(fire)
        function heat_all(h,span)
            heat = LW.fire_heat_at(h,(0.,0.))
            LW.expose_resin!(lump,span;heat)
            LW.Materials.expose!(vessel,1,span;heat)
            roast_interval!(scene,h,span)
        end
        stop = fire.now_s + rules.firing_seconds
        LW.advance_fire!(fire,stop; expose=heat_all)
        LW.advance_fire!(baseline,stop)
        @test LW.fire_balance(fire) == LW.fire_balance(baseline)
        @test fire.burned == wood && fire.ember_s == baseline.ember_s
        @test lump.phase == :soft
        @test scene.f.foods.inventory[scene.actor] == [CraftBody.COOKED_SHELLFISH]
        @test only(vessel.pieces).substance == (flame == rules.firing_seconds ? :ceramic : :clay)
        println((;oven_flame=flame, vessel=only(vessel.pieces).substance, resin=lump.phase, burned=fire.burned))
        @test LW.advance_fire!(fire,stop+LW.HEARTH_RULES.ember_cap_s+LW.RESIN_RULES.thermal_capacity;
                               expose=heat_all) == :out
        @test lump.phase == :hard
        check_fire_balance(fire)
    end
end

# 局所試験の入力。拠点に完成済みの道具１組。使用・譲渡・薪投入は試験で指定。
# 道具を持っているだけでは着火しない。人物のMBには道具の役割を渡さない。
@testset "One supplied fire starter, two holders, cold hearth and torch" begin
    actor_a, actor_b = LW.IDS[1:2]
    home = (0.,0.)
    world = LW.world(true)
    for actor in LW.IDS
        world.positions[actor] = home
        world.inventory[actor] = 0
    end
    stores = Dict(actor=>0 for actor in LW.IDS)
    # IDs belong only to this scene. Use the ordinary portable-item defaults.
    spec = (home=home,fire_starter_item_id=92,
            portable_items=[(id=92,kind=6,x=0.,z=.25)],
            item_kinds=[(id=6,label="fire_starter",color="brown")])
    items = LW.portable_items(spec,world)
    function handle(actor,action,second;target=nothing)
        LW.item_execute!(items,nothing,world,stores,home,actor,"$action:$second",action,
                         second*1_000_000;item_id=spec.fire_starter_item_id,target)["status"]
    end
    (;trees,branches) = hearth_trees()
    fire = LW.Hearth(0.,.5)
    torch = LW.Hearth(.5,0.;kind=:torch)
    @test only(LW.hearth_uses(:fire_starter)).operation == :ignite
    @test Set(r.operation for r in LW.hearth_sources(:live_ember)) == Set((:ignite,:share_embers))
    @test LW.feed_branch!(fire,trees,branches[1],0)
    @test !LW.ignite!(fire,spec,items,world,actor_a)
    @test handle(actor_a,"item_pickup",1) == "picked_up"
    @test_throws ArgumentError LW.ignite!(fire,spec,items,world,actor_a)
    @test LW.advance_fire!(fire,1) == LW.advance_fire!(torch,1) == :out
    @test !LW.ignite!(fire,(;),items,world,actor_a)
    @test !LW.ignite!(fire,spec,nothing,world,actor_a)
    @test !LW.ignite!(fire,spec,items,world,actor_b)
    @test !LW.ignite!(torch,spec,items,world,actor_a)
    @test LW.feed_branch!(torch,trees,branches[2],0;moisture=1.)
    @test !LW.ignite!(torch,spec,items,world,actor_a)
    world.positions[actor_a] = (0.,4.)
    @test !LW.ignite!(fire,spec,items,world,actor_a)
    world.positions[actor_a] = home
    push!(world.obstacles,LW.RDLMigrationProbe.Circle(0.,.25,.1))
    @test !LW.ignite!(fire,spec,items,world,actor_a)
    empty!(world.obstacles)
    stock = LW.fire_balance(fire)
    @test LW.fire_window(fire,600).phase == :out
    @test LW.ignite!(fire,spec,items,world,actor_a)
    @test LW.fire_window(fire,600).phase == :flame
    @test !LW.ignite!(fire,spec,items,world,actor_a)
    @test LW.fire_balance(fire) == stock && fire.ember_s == 1 && fire.now_s == 1
    @test LW.fire_heat_at(fire,home) >= LW.HEARTH_RULES.roast_heat
    @test handle(actor_a,"item_give",2;target=actor_b) == "given"
    @test LW.advance_fire!(torch,2) == :out
    @test LW.feed_branch!(torch,trees,branches[3],0)
    @test !LW.ignite!(torch,spec,items,world,actor_a)
    @test handle(actor_b,"item_store",3) == "stored"
    @test LW.advance_fire!(torch,3) == :out
    @test !LW.ignite!(torch,spec,items,world,actor_b)
    @test handle(actor_b,"item_retrieve",4) == "retrieved"
    @test LW.advance_fire!(torch,4) == :out
    @test LW.ignite!(torch,spec,items,world,actor_b)
    @test LW.fire_visual(torch).light_source == LW.CAMP_TORCH_DEFAULTS.light_source
    @test LW.world_fire_rho(torch) == :high
    @test LW.advance_fire!(torch,184) == :flame
    @test LW.world_fire_rho(torch) == :low
    @test LW.advance_fire!(fire,1+stock.dry) == :embers
    @test !LW.ignite!(fire,spec,items,world,actor_b)
    @test LW.advance_fire!(fire,2000) == LW.advance_fire!(torch,2000) == :out
    @test LW.item_audit!(items,world) === nothing
    @test only(values(items["items"]))["owner"] == actor_b
    @test fire.burned == fire.supplied && torch.burned == torch.supplied
    check_fire_balance(fire)
    check_fire_balance(torch)
    println((;starter=spec.fire_starter_item_id, holder=actor_b,
              hearth_burned=fire.burned, torch_burned=torch.burned))
end
