# Only the body's short-term load pulls towards a break. Compare relief with
# remaining headroom and nutritional demand before considering ANY location.
# Use the same quadratic scale as body appraisal. Neither counts as an outcome.
function short_rest_gradient(fatigue_ratio,demand)
    load=clamp(fatigue_ratio,0.,1.)
    relief=load^2
    continuation=(1-load)^2+clamp(demand,0.,1.)
    p=relief==0 ? 0. : continuation==0 ? 1. :
        first(relational_score_distribution([log(relief),log(continuation)]))
    (;relief,continuation,probability=p)
end
function short_rest_load(body)
    if body isa HumanBody && body.activity_capacity!==nothing
        capacity=body.activity_capacity
        return capacity.fatigue>0 ? ActivityCapacity.ratio(capacity) : 0.
    end
    body.strain
end
