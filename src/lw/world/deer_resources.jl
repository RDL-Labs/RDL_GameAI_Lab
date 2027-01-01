# Designer-side possibilities for the island's deer-like animal. No stock,
# spawning, nutrition, learned recipes or automatic knowledge for the teacher.
# All needs in a row apply together. Rows with the same output are alternatives.
# Material conditions (fresh, intact, etc.) describe the input in that row.
const DEER_RESOURCE_RELATIONS = (
    # Found pieces do not imply a hunt or access to the rest of an animal.
    (operation=:shed, needs=(:deer,:antler_attached,:shedding), gives=(:shed_antler,)),
    (operation=:die, needs=(:deer,:death_confirmed), gives=(:deer_carcass,)),
    (operation=:weather, needs=(:deer_carcass,:exposed_bone), gives=(:weathered_bone,)),
    (operation=:collect, needs=(:shed_antler,), gives=(:antler,)),
    (operation=:collect, needs=(:weathered_bone,), gives=(:bone,)),
    (operation=:cut, needs=(:deer_carcass,:antler_attached,:cutting_edge), gives=(:antler,)),
    (operation=:separate, needs=(:deer_carcass,:cutting_edge),
        gives=(:pelt,:bone,:sinew,:tooth,:hoof)),
    (operation=:separate, needs=(:deer_carcass,:fresh,:cutting_edge),
        gives=(:raw_meat,:animal_fat,:offal,:intestine,:stomach,:bladder)),
    (operation=:collect, needs=(:deer_carcass,:fresh,:vessel), gives=(:blood,)),
    (operation=:split, needs=(:bone,:striking_stone), gives=(:bone_fragments,)),
    (operation=:split, needs=(:bone,:marrow_present,:striking_stone), gives=(:marrow,:bone_fragments)),

    # Food names here are concepts only, not indices in the food ledger.
    (operation=:use_as, needs=(:ceramic,:bowl), gives=(:vessel,)),
    (operation=:use_as, needs=(:vessel,:heat_resistant), gives=(:heatproof_vessel,)),
    (operation=(:hold_over_heat,:turn), needs=(:raw_meat,:heat,:facility), gives=(:cooked_meat,)),
    (operation=:dry, needs=(:raw_meat,:open_air,:drying_conditions), gives=(:dried_meat,)),
    (operation=:smoke, needs=(:raw_meat,:smoke,:heat), gives=(:smoked_meat,)),
    (operation=:cook, needs=(:offal,:heat,:facility), gives=(:cooked_offal,)),
    (operation=:cook, needs=(:blood,:heat,:heatproof_vessel), gives=(:blood_dish,)),
    (operation=:cook, needs=(:marrow,:heat,:facility), gives=(:cooked_marrow,)),
    (operation=:render, needs=(:animal_fat,:heat,:heatproof_vessel), gives=(:tallow,)),
    (operation=:cook, needs=(:tallow,:food,:heat), gives=(:fat_cooked_food,)),
    (operation=:burn, needs=(:tallow,:wick,:lamp,:live_ember), gives=(:light,)),
    (operation=:dress, needs=(:tallow,:leather), gives=(:dressed_leather,)),

    # Keep the coat, or separate it from the skin. Do not count it twice.
    (operation=:preserve, needs=(:pelt,:fur_intact), gives=(:fur_hide,)),
    (operation=:scrape, needs=(:pelt,:scraper), gives=(:hide,:hair)),
    (operation=:tan, needs=(:hide,:tanning_agent), gives=(:leather,)),
    (operation=:sew, needs=(:fur_hide,:needle,:thread), gives=(:warm_clothing,)),
    (operation=:spread, needs=(:fur_hide,), gives=(:bedding,)),
    (operation=:sew, needs=(:leather,:needle,:thread), gives=(:bag,)),
    (operation=:seal, needs=(:bag,:watertight_seams), gives=(:water_bag,)),
    (operation=:stretch, needs=(:hide,:frame), gives=(:roof,)),
    (operation=:stuff, needs=(:hair,:bag), gives=(:padding,)),
    (operation=:bind, needs=(:hair,:stick,:cord), gives=(:brush,)),
    (operation=:prepare, needs=(:intestine,:intact), gives=(:casing,)),
    (operation=:wrap, needs=(:casing,:food), gives=(:wrapped_food,)),
    (operation=:seal, needs=(:stomach,:intact,:cord), gives=(:vessel,)),
    (operation=:seal, needs=(:bladder,:intact,:cord), gives=(:vessel,)),
    (operation=:fill, needs=(:vessel,:watertight,:water), gives=(:carried_water,)),
    (operation=:fill, needs=(:water_bag,:water), gives=(:carried_water,)),

    # Shared capabilities connect to fishing, fibre, adhesion and tool work.
    (operation=:split, needs=(:sinew,:flexible), gives=(:fiber,)),
    (operation=:strip, needs=(:long_grass,), gives=(:plant_fiber_bundle,)),
    (operation=:strip, needs=(:vine,), gives=(:plant_fiber_bundle,)),
    (operation=:strip, needs=(:root,:flexible), gives=(:plant_fiber_bundle,)),
    (operation=:split, needs=(:plant_fiber_bundle,), gives=(:fiber,)),
    (operation=:twist, needs=(:fiber,), gives=(:thread,)),
    (operation=:twist, needs=(:thread,), gives=(:cord,)),
    (operation=:twist, needs=(:intestine,:flexible), gives=(:cord,)),
    (operation=:string, needs=(:cord,:tensile_strength), gives=(:bowstring,)),
    (operation=:knot, needs=(:thread,:tensile_strength), gives=(:fishing_line,)),
    (operation=:bind, needs=(:cord,:parts), gives=(:bound_joint,)),
    (operation=:sharpen, needs=(:bone,:abrasive), gives=(:awl,)),
    (operation=:pierce, needs=(:bone,:abrasive,:drill), gives=(:needle,)),
    (operation=:carve, needs=(:bone,:cutting_edge), gives=(:scraper,)),
    (operation=:sharpen, needs=(:bone_fragments,:abrasive), gives=(:cutting_edge,)),
    (operation=:carve, needs=(:antler,:cutting_edge), gives=(:fishhook,)),
    (operation=:carve, needs=(:bone,:cutting_edge), gives=(:fishhook,)),
    (operation=:join, needs=(:stick,:fishing_line,:fishhook), gives=(:fishing_rod,)),
    (operation=:shape, needs=(:antler,:abrasive), gives=(:stone_flaker,)),
    (operation=:shape, needs=(:hoof,:abrasive), gives=(:fastener,)),
    (operation=:polish, needs=(:tooth,:abrasive), gives=(:ornament,)),
    (operation=:polish, needs=(:hoof,:abrasive), gives=(:ornament,)),
    (operation=:carve, needs=(:antler,:cutting_edge), gives=(:ornament,)),
    (operation=:cut, needs=(:hide,:cutting_edge), gives=(:collagen_scraps,)),
    (operation=:cut, needs=(:sinew,:cutting_edge), gives=(:collagen_scraps,)),
    (operation=:crush, needs=(:bone_fragments,:striking_stone), gives=(:collagen_scraps,)),
    (operation=:extract, needs=(:collagen_scraps,:water,:heat,:heatproof_vessel), gives=(:animal_glue,)),
    (operation=:bond, needs=(:animal_glue,:parts), gives=(:bonded_joint,)),
    (operation=:bond, needs=(:soft_resin,:parts), gives=(:bonded_joint,)),

    # Optional island traits, not a property of every individual.
    (operation=:bud, needs=(:deer,:antler_attached,:living_buds,:spring), gives=(:leaf_antler,)),
    (operation=:shed, needs=(:leaf_antler,:shedding,:leaves_intact), gives=(:leafy_shed_antler,)),
    (operation=:collect, needs=(:leafy_shed_antler,), gives=(:ornament,)),
    (operation=:glow, needs=(:fur_hide,:retained_luminescence), gives=(:faint_light,)))

# Combined read-only lookup for design work. Leave hearth_sources/uses scoped
# to the hearth so existing lessons never acquire extra recipes.
const CRAFT_RELATIONS = (HEARTH_RELATIONS..., DEER_RESOURCE_RELATIONS...)
craft_sources(product::Symbol) = filter(r -> product in r.gives, CRAFT_RELATIONS)
craft_uses(material::Symbol) = filter(r -> material in r.needs, CRAFT_RELATIONS)
