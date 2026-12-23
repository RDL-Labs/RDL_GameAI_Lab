# Provisional game sensory rule, not nutrition, spoilage, or skill quality.
# World sensory input: caller supplies a product's actual processing completion
# time. Never infer it from the current holder or from a transfer/retrieval time.
const FRESH_FOOD_RULE=(duration_us=1_800_000_000,
    bonuses=(0.,0.,0.,.2,0.,0.,.5,.5,0.,.5))
function food_fresh_context(kind,prepared_us,now)
    prepared_us===nothing && return nothing
    now>=prepared_us || throw(ArgumentError("processing completion is in the future"))
    age_us=now-prepared_us
    strength=max(0.,1-age_us/FRESH_FOOD_RULE.duration_us)
    (age_us=age_us,strength=strength,bonus=FRESH_FOOD_RULE.bonuses[kind]*strength)
end

# Use the ordinary eating/body path. The extra taste is modulated by the same
# pre-meal body state as skill quality; it never creates nutrients or energy.
function food_fresh_ingest!(map,gut,kind,quality,energy,now;prepared_us=nothing)
    context=food_fresh_context(kind,prepared_us,now)
    bonus=context===nothing ? 0. : context.bonus
    experienced_bonus=bonus*RDLBody.taste_state_factor(gut,energy)
    liking=RDLBody.ingest!(gut,kind,energy,now;quality_bonus=game_food_bonus(kind,quality)+bonus)
    # Preserve actual pleasure and the observed meal context in the eating log.
    gut.records[end]=merge(gut.records[end],(fresh_context=context,fresh_liking=experienced_bonus))
    map===nothing || food_remember_taste!(map,kind,quality,liking,now;fresh_context=context,fresh_liking=experienced_bonus)
    liking
end
