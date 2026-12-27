# Local opportunities only. C shows ignition and later spreads another
# branch. B chooses each step from its own observations. No fuel replacement.
include("fire_teaching_checks.jl")
const Dry = LW.Moisture

function branch_drying_lesson()
    school = fire_school(;relay_moisture=1.)
    (;b,c,world,spec,settings,items,demo,damp,relay) = school
    pupil, teacher = LW.mb_map_state.((b,c))
    visible = LW.item_visible(items,world,spec.home,c,0.,0;focus=:pickup,illumination=1.)["visible"]
    tool = only(r for r in visible if LW.craft_item_appearance(r) == settings.starter_appearance)
    @test LW.item_execute!(items,nothing,world,school.stores,spec.home,c,"take",
        "item_pickup",1_000_000;item_id=tool["ref"])["status"] == "picked_up"
    LW.advance_fire!(demo,1)
    seen = ((memory=pupil,yaws=(0.,0.,0.),rho=:fine),)
    @test LW.fire_practice!(spec,items,world,demo,teacher,0.,2,3;
        settings,rho=:fine,witnesses=seen)["status"] == "achieved"
    fire_pass!(school,b)
    LW.advance_fire!(demo,4)
    loop = LW.BasicLoop("light")
    initial = LW.fire_water(damp)
    stock = LW.fire_balance(damp)
    observe() = LW.branch_work_view(damp,demo,world,items,b,0.;rho=:fine)
    choices() = LW.branch_work_candidates(pupil,observe())
    @test observe().moisture == :wet
    @test LW.fire_work_view(damp,world,items,b,0.;rho=:medium).moisture == :damp
    @test LW.fire_work_view(damp,world,items,b,180.;rho=:fine).moisture === nothing
    @test LW.fire_work_view(damp,world,items,b,0.).moisture === nothing
    @test !any(o -> o["action"] == "spread",choices())
    no_failure = deepcopy(pupil)
    first_try = LW.branch_work_step!(spec,items,world,damp,demo,pupil,0.,loop,6;rho=:fine)
    @test first_try.selected["action"] == "ignite"
    @test first_try.trial["status"] == "failed" && damp.now_s == 6
    @test LW.fire_water(damp) == initial && LW.fire_phase(damp) == :out
    relation = fire_lesson(pupil)
    context(cue) = LW.processing_relation_forecast(LW.fire_condition(relation,cue))
    @test context(:wet).H == .5 && context(:dry).H == 0.
    @test LW.method_choice(loop,choices())["action"] == "defer"
    @test LW.drying_practice!(damp,demo,world,pupil,0.,240;settings,rho=:fine) === nothing
    @test !haskey(pupil,LW.processing_observation_key(LW.DRY_WORK))
    @test !haskey(pupil,"processing_mb")

    # C spreads a separate branch near the already burning demonstration
    # fire. The cold pile used by B remains covered during this interval.
    LW.advance_fire!(relay,damp.now_s)
    distracted = deepcopy(pupil)
    # The three instances are independent histories of the same observer.
    witnesses = ((memory=pupil,yaw=0.,rho=:fine),(memory=distracted,yaw=0.,rho=:coarse),
                 (memory=no_failure,yaw=0.,rho=:fine))
    shown = LW.drying_practice!(relay,demo,world,teacher,0.,240;settings,witnesses,rho=:fine)
    @test shown["status"] == "achieved" && shown["source"] == "concept_network"
    LW.advance_fire!(damp,demo.now_s)
    @test LW.fire_water(damp) == initial && LW.fire_balance(damp) == stock
    @test !any(o -> o["action"] == "spread",LW.branch_work_candidates(distracted,observe()))
    dry_mb = pupil[LW.processing_observation_key(LW.DRY_WORK)]
    learned = only(values(dry_mb["relations"]))
    @test learned["teachers"] == LW.D(c=>1) && learned["demonstrations"] == 1
    @test learned["self_successes"] == 0
    @test !any(r->r["event"]=="concept_lookup",dry_mb["records"])
    @test !any(r->r["event"]=="concept_lookup",fire_memory(pupil)["records"])
    # Both saw the same two demonstrations. Only the experienced B has an
    # observed mismatch for wet wood, so the untried B still favors ignition.
    untried = LW.branch_work_candidates(no_failure,observe())
    @test any(o -> o["action"]=="spread",untried)
    @test LW.method_choice(loop,untried)["action"] == "ignite"
    @test !any(o -> o["action"] == "spread",
              LW.branch_work_candidates(pupil,merge(observe(),(;place=nothing))))

    # A dry appearance can be misleading. Neither the visual threshold nor
    # the change of cue guarantees a successful physical ignition.
    misleading = deepcopy(damp)
    source = deepcopy(demo)
    almost = LW.spread_branches!(misleading,damp.now_s+120;heater=source)
    @test 0 < almost.fraction <= Dry.SIGHT.dry_upper
    probe = LW.branch_work_step!(spec,items,world,misleading,source,deepcopy(pupil),0.,loop,
                                 misleading.now_s+2;rho=:fine)
    @test probe.selected["action"] == "ignite" && probe.trial["status"] == "failed"
    @test LW.fire_phase(misleading) == :out

    control = deepcopy(damp)
    start_s = damp.now_s
    drying = LW.branch_work_step!(spec,items,world,damp,demo,pupil,0.,loop,start_s+240;rho=:fine)
    scores = [(o["action"],LW.method_score_parts(loop,o).score) for o in drying.offers]
    @test drying.selected["action"] == "spread"
    @test drying.trial["status"] == "achieved" && drying.trial["source"] == "demonstration"
    @test learned["self_successes"] == 1
    @test LW.fire_phase(damp) == :out && damp.ember_s == damp.hot_s == 0
    @test LW.fire_balance(damp).dry == stock.damp == damp.supplied
    @test LW.fire_water(damp).retained == 0 && LW.fire_water(damp).evaporated == initial.supplied
    @test context(:wet).H == .5 && relation["self_successes"] == 0
    @test observe().moisture == :dry
    LW.advance_fire!(control,damp.now_s)
    @test LW.fire_water(control) == initial
    @test !LW.ignite!(control,spec,items,world,b)
    retry = LW.branch_work_step!(spec,items,world,damp,demo,pupil,0.,loop,damp.now_s+2;rho=:fine)
    @test retry.selected["action"] == "ignite" && retry.trial["status"] == "achieved"
    @test LW.fire_phase(damp) == :flame && damp.burned == 1
    @test damp.supplied == stock.supplied == damp.dry_wood+damp.burned
    @test context(:wet).H == .5 && context(:dry).probability == 2/3
    @test relation["self_failures"] == relation["self_successes"] == 1
    @test LW.item_audit!(items,world) === nothing && only(values(items["items"]))["owner"] == b
    println((;scores, initial, teacher_s=shown["elapsed"], pupil_s=drying.trial["elapsed"],
              dry_s=damp.now_s-2, lit_s=damp.now_s-1, wet=context(:wet), dry=context(:dry)))
    (;school,pupil,distracted,no_failure)
end

include("clay_drying_probe.jl")
@testset "B learns to dry the same failed branch before trying the starter again" begin
    lesson = branch_drying_lesson()
    @testset "Transfer the observed drying motion to an unfamiliar lump" begin
        check_clay_drying(lesson)
    end
end

@testset "Shared water load, partial drying, sight and finite heat" begin
    @test_throws ArgumentError Dry.Load(1.,1.1,60)
    @test_throws ArgumentError Dry.exposure(-1)
    @test_throws ArgumentError Dry.appearance(.2,:unknown)
    @test Dry.appearance(Dry.SIGHT.dry_upper,:fine) == :dry
    @test Dry.appearance(Dry.SIGHT.wet_lower,:fine) == :wet
    @test Set(r.operation for r in LW.hearth_sources(:dry_clay)) == Set((:dry,))
    @test any(r->:open_air in r.needs,LW.hearth_sources(:dry_wood))
    @test any(r->:heat in r.needs,LW.hearth_sources(:dry_wood))
    @test only(LW.hearth_uses(:dry_clay)).operation == :fire_clay

    M = LW.Materials
    clay = M.World(1,3)
    @test M.wet!(clay,1) == :wetted
    piece = only(clay.pieces)
    @test M.expose!(clay,1,15;sun=true,wind=true) == :drying
    @test M.clay_water(piece).retained == 1.
    @test M.expose!(clay,1,15) == :drying
    @test M.clay_water(piece).retained == .75
    @test M.wet!(clay,1) == :wetted
    @test M.clay_water(piece).retained == 1.75
    @test M.expose!(clay,1,26;heat=1) == :drying
    @test M.expose!(clay,1,1) == :dry
    @test clay.evaporated == 3 && clay.water == piece.moisture == 0

    school = fire_school()
    pile = school.damp
    initial = LW.fire_water(pile)
    still = LW.spread_branches!(deepcopy(pile),30)
    breezy = LW.spread_branches!(deepcopy(pile),30;wind=true)
    sunny = LW.spread_branches!(deepcopy(pile),30;sun=true)
    both = LW.spread_branches!(deepcopy(pile),30;sun=true,wind=true)
    @test initial.retained > still.retained > breezy.retained > sunny.retained > both.retained > 0.
    @test both.retained + both.evaporated ≈ initial.supplied
    @test LW.spread_branches!(deepcopy(pile),30;heater=LW.Hearth(5,5;ember_s=60)) == still
    @test_throws ArgumentError LW.spread_branches!(pile,30;heater=LW.Hearth(0,1;now_s=1))
    @test_throws ArgumentError LW.spread_branches!(pile,30;heater=pile)
    @test pile.now_s == 0 && LW.fire_water(pile) == initial

    # Only the first ten seconds receive heat. The rest receive still air.
    heater = LW.Hearth(0.,1.;ember_s=10)
    partial = LW.spread_branches!(pile,30;heater)
    @test partial == breezy
    @test LW.spread_branches!(pile,30;heater) == partial
    @test LW.fire_phase(heater) == :out && heater.hot_s == 10
    @test pile.hot_s == pile.ember_s == 0
    @test_throws ArgumentError LW.spread_branches!(pile,29;heater)
    checkpoint = IOBuffer()
    serialize(checkpoint,(pile,heater))
    restored,source = deserialize(seekstart(checkpoint))
    @test LW.fire_water(restored) == partial
    @test LW.world_fire_rho(restored;distant=true) == :high
    for t in 31:100
        LW.spread_branches!(restored,t;heater=source,sun=true)
    end
    @test LW.spread_branches!(pile,100;heater,sun=true) == LW.fire_water(restored)
    @test LW.fire_balance(restored) == LW.fire_balance(pile)
    @test Dry.appearance(LW.fire_water(pile).fraction,:fine) == :damp

    # Looking dry and actually being able to burn have different boundaries.
    LW.spread_branches!(pile,150;heater,sun=true,wind=true)
    @test Dry.appearance(LW.fire_water(pile).fraction,:fine) == :dry
    @test LW.fire_water(pile).retained > 0 && pile.dry_wood == 0
    fully_dry = LW.spread_branches!(pile,180;heater,sun=true,wind=true)
    @test fully_dry.retained == 0 && fully_dry.evaporated == initial.supplied
    @test LW.world_fire_rho(pile;distant=true) == :low
    @test LW.fire_phase(pile) == :out && pile.dry_wood == pile.supplied
    @test LW.spread_branches!(pile,200;heater) == fully_dry
    @test LW.fire_balance(pile).burned == 0
    # External drying and subsequent ember heat share the fractional carry.
    donor = LW.Hearth(0.,1.;now_s=100,ember_s=120)
    @test LW.share_embers!(donor,restored,120)
    @test LW.advance_fire!(restored,154) == :embers
    @test LW.advance_fire!(restored,155) == :flame
    @test LW.fire_water(restored).retained == 0
end
