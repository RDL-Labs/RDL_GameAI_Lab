# One directional reading of the observer's social_relation_profile.
# Correlated positive experiences can relax the same margin only once.
# A negative outcome can coexist with recognition or past support.
function personal_space_margin(profile,rules)
    familiar=profile["familiarity"]
    support=profile["aid_credit"]
    benefit=profile["benefit"]
    comfort=max(rules.familiarity_credit*familiar,support,benefit)
    caution=max(0.,-benefit)
    margin=rules.unfamiliar_margin*(1-comfort+caution)
    (;familiar,support,benefit,comfort,caution,margin)
end

# Scale the unknown margin by touch probability relative to the existing
# 1/2 prior. Only the owner's passage prediction belongs in a movement query.
function passage_space_margin(passage,rules)
    touch_probability=1-passage["probability"]
    margin=rules.unfamiliar_margin*2touch_probability
    (;touch_probability,margin)
end
