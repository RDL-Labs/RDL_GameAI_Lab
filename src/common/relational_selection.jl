# Pure conversion of already composed scores to probabilities. H belongs to
# each candidate's score; neither parent H nor a separate temperature enters.
# Retain the existing LW exp floor for numerical stability, not exploration.
const RELATIONAL_SELECTION_LOG_FLOOR = -600.
function relational_score_distribution(scores)
    isempty(scores) && return Float64[]
    length(scores)==1 && return [1.]
    weights=exp.(max.(RELATIONAL_SELECTION_LOG_FLOOR,scores.-maximum(scores)))
    weights./=sum(weights)
    weights
end
