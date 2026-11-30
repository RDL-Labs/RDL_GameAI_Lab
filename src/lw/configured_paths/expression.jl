# 暫定固定: public expressions are a physical-to-visible approximation, not a diagnosis.
# Always used by social_sight (no separate flag). Hunger is private; tiredness is
# observed as fatigue, not food distress. Injury, tissue weakness and forecast
# anxiety still share distress. Future replacement: learned expression/interpretation.
# Provisional physical-to-visible mapping, not a learned diagnosis or action rule.
# roundness_reference_multiple=2 means reference fat gives roundness=.5.
# These visual proportions never change collision geometry or identity features.
const BODY_APPEARANCE_RULES=(roundness_reference_multiple=2.,near_distance=4.,
    distant_steps=1.,near_steps=4.,attended_steps=8.)
function configured_body_appearance(body)
    body isa HumanBody || return nothing # old scalar bodies have no composition
    physical=body.nutrients;p=RDLBody.MACRO_PARAMETERS
    (roundness=clamp(physical.fat/(BODY_APPEARANCE_RULES.roundness_reference_multiple*p.fat_reference),0.,1.),
     build=clamp(physical.tissue/p.tissue_target,0.,1.),
     weakness=1-body_mobility(body))
end
function configured_visible_fatigue(body)
    fatigue=body.strain
    if body isa HumanBody && body.activity_capacity!==nothing
        capacity=body.activity_capacity
        # The capacity mode retires legacy strain. Zero fatigue remains zero even
        # at zero capacity; physical wear is its own visible tiredness evidence.
        ratio=capacity.fatigue>0 ? ActivityCapacity.ratio(capacity) : 0.
        fatigue=max(fatigue,capacity.physical.wear,ratio)
    end
    clamp(fatigue,0.,1.)
end
function configured_expression(body;fear=0.,anxiety=0.)
    # Total visible weakness also contains activity wear. Only tissue weakness
    # stays in distress, so wear cannot turn back into a food-help cue here.
    weakness=body isa HumanBody ?
        1-RDLBody.Macronutrients.body_signals(body.nutrients,RDLBody.MACRO_PARAMETERS).ability : 0.
    distress=clamp(max(weakness,body.damage,clamp(anxiety,0.,1.)),0.,1.)
    afraid=clamp(Float64(fear),0.,1.)
    (calm=1-max(distress,afraid),distress=distress,fear=afraid,
     fatigue=configured_visible_fatigue(body))
end
