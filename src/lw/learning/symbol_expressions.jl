# Owner-local expressions compose remembered relations. This layer never reads
# food IDs, recipes, world state, or another owner's vocabulary. Ordered syntax
# and the four-term bound are provisional; configured adapters supply teaching.
# Support is an association prior, not an observed event count.
isdefined(@__MODULE__,:SYMBOL_EXPRESSION_RULES) || include("symbol_expression_rules.jl")

function symbol_expression_terms(text)
    text isa AbstractString || return nothing
    terms=String.(split(text,' ';keepempty=true))
    1<=length(terms)<=SYMBOL_EXPRESSION_RULES.max_terms && all(symbol_valid_word,terms) || return nothing
    terms
end
symbol_expression_valid(text)=symbol_expression_terms(text)!==nothing
symbol_is_compound(text)=begin
    text isa AbstractString && occursin(' ',text) || return false
    terms=symbol_expression_terms(text)
    terms!==nothing && length(terms)>1
end

function symbol_composition!(memory,result_ref,refs;support=SYMBOL_EXPRESSION_RULES.initial_support)
    result=String(result_ref);components=String.(collect(refs))
    haskey(memory["targets"],result) && all(ref->haskey(memory["targets"],ref),components) ||
        error("composition references must belong to owner memory")
    2<=length(components)<=SYMBOL_EXPRESSION_RULES.max_terms || error("composition needs two to four components")
    support isa Real && !(support isa Bool) && isfinite(support) && support>0 || error("invalid composition support")
    compositions=get(memory,"compositions",D())
    previous=get(compositions,result,nothing)
    if previous!==nothing
        previous["components"]==components || error("conflicting composition")
        return previous
    end
    # Validate the projected graph before changing memory. Also reject an added
    # child whose expansion would exceed the bound of an existing parent.
    function leaf_count(ref,ancestors)
        ref in ancestors && error("cyclic symbol composition")
        child_refs=ref==result ? components : haskey(compositions,ref) ? compositions[ref]["components"] : nothing
        child_refs===nothing && return 1
        n=sum(leaf_count(child,union(ancestors,Set([ref]))) for child in child_refs)
        n<=SYMBOL_EXPRESSION_RULES.max_terms || error("expanded symbol composition exceeds term bound")
        n
    end
    for ref in union(Set(keys(compositions)),Set([result]));leaf_count(ref,Set{String}());end
    relation=D("components"=>copy(components),"support"=>Float64(support),"outcome_sum"=>0.,"outcome_samples"=>0)
    get!(() -> D(),memory,"compositions")[result]=relation
    symbol_record!(memory,"composition_registered";ref=result,components=copy(components),support=Float64(support))
    relation
end

function symbol_expression_node!(memory,text)
    get!(get!(() -> D(),memory,"phrase_nodes"),String(text)) do
        D("loop"=>BasicLoop(memory["owner"]*":symbol-expression:"*text;
            probabilistic=true,seed=memory["seed"]))
    end
end
function symbol_expression_score(memory,text,ref,priority)
    node=get(get(memory,"phrase_nodes",D()),text,nothing)
    node===nothing ? priority : method_score_parts(node["loop"],D("method"=>ref,"priority"=>priority)).score
end

# A bounded grammar match. One best parse per result prevents alternative
# segmentations from multiplying its selection weight. Nested compositions can
# also be referred to by a remembered atomic alias.
function symbol_expression_match(memory,terms,ref;active_only=true,ancestors=Set{String}())
    ref in ancestors && return nothing
    if length(terms)==1
        word=only(terms);node=get(memory["words"],word,nothing)
        node===nothing && return nothing
        link=get(node["links"],ref,nothing)
        link===nothing && return nothing
        active_only && !symbol_link_active(link) && return nothing
        priority=log1p(max(0.,link["support"]))
        score=method_score_parts(node["loop"],D("method"=>ref,"priority"=>priority)).score
        return (score=score,uses=[(word=String(word),ref=String(ref))])
    end
    relation=get(get(memory,"compositions",D()),ref,nothing)
    relation===nothing && return nothing
    relation["support"]>0 || return nothing
    components=relation["components"];length(components)<=length(terms) || return nothing
    next_ancestors=union(ancestors,Set([String(ref)]))
    function match_tail(component_index,term_index)
        component_index>length(components) && return term_index>length(terms) ? (score=0.,uses=NamedTuple{(:word,:ref),Tuple{String,String}}[]) : nothing
        remaining_components=length(components)-component_index
        best=nothing
        for stop in term_index:length(terms)-remaining_components
            part=symbol_expression_match(memory,terms[term_index:stop],components[component_index];active_only,ancestors=next_ancestors)
            part===nothing && continue
            tail=match_tail(component_index+1,stop+1);tail===nothing && continue
            candidate=(score=part.score+tail.score,uses=[part.uses;tail.uses])
            if best===nothing || candidate.score>best.score ||
                    (candidate.score==best.score && repr(candidate.uses)<repr(best.uses))
                best=candidate
            end
        end
        best
    end
    match=match_tail(1,1);match===nothing && return nothing
    priority=log1p(relation["support"])+match.score
    (score=symbol_expression_score(memory,join(terms," "),ref,priority),uses=match.uses,priority=priority)
end

function symbol_expression_uses(memory,text,ref;active_only=true)
    terms=symbol_expression_terms(text)
    terms===nothing && return NamedTuple{(:word,:ref),Tuple{String,String}}[]
    haskey(memory["targets"],ref) || return NamedTuple{(:word,:ref),Tuple{String,String}}[]
    match=symbol_expression_match(memory,terms,String(ref);active_only)
    match===nothing ? NamedTuple{(:word,:ref),Tuple{String,String}}[] : match.uses
end
symbol_expression_live(memory,text,ref)=!isempty(symbol_expression_uses(memory,text,ref))

function symbol_target_named(memory,ref;ancestors=Set{String}())
    haskey(memory["targets"],ref) && !(ref in ancestors) || return false
    any(node->haskey(node["links"],ref) && symbol_link_active(node["links"][ref]),values(memory["words"])) && return true
    relation=get(get(memory,"compositions",D()),ref,nothing)
    relation===nothing && return false
    all(child->symbol_target_named(memory,child;ancestors=union(ancestors,Set([String(ref)]))),relation["components"])
end

function symbol_expression_distribution(memory,text;context=Dict())
    terms=symbol_expression_terms(text)
    terms!==nothing && length(terms)>1 || return NamedTuple[]
    local_context=symbol_activations(memory,context)
    candidates=NamedTuple[]
    compositions=get(memory,"compositions",D())
    for ref in sort!(collect(keys(compositions)))
        haskey(memory["targets"],ref) || continue
        match=symbol_expression_match(memory,terms,ref);match===nothing && continue
        relation=compositions[ref]
        priority=match.priority+SYMBOL_RELATION_RULES.context_gain*get(local_context,ref,0.)
        score=symbol_expression_score(memory,String(text),ref,priority)
        push!(candidates,(ref=String(ref),priority=priority,score=score,support=relation["support"]))
    end
    isempty(candidates) && return NamedTuple[]
    probabilities=relational_score_distribution([candidate.score for candidate in candidates])
    total_support=sum(candidate.support for candidate in candidates)
    node=get(get(memory,"phrase_nodes",D()),String(text),nothing)
    map(eachindex(candidates)) do i
        candidate=candidates[i];relation=compositions[candidate.ref]
        method=node===nothing ? nothing : get(node["loop"].methods,candidate.ref,nothing)
        prior=candidate.support/(SYMBOL_RELATION_RULES.prior_samples+total_support)
        expected=(SYMBOL_RELATION_RULES.prior_samples*prior+relation["outcome_sum"])/
            (SYMBOL_RELATION_RULES.prior_samples+relation["outcome_samples"])
        (ref=candidate.ref,support=candidate.support,H=method===nothing ? 0. : method.H,
            priority=candidate.priority,score=candidate.score,probability=probabilities[i],expected=expected)
    end
end

symbol_observe_expression!(memory,event_id,text,active)=
    symbol_observe_expression_context!(memory,:observation,event_id,text,active)

function symbol_observe_expression_context!(memory,origin,event_id,text,activations)
    symbol_valid_word(text) && return symbol_observe_context!(memory,origin,event_id,text,activations)
    local_active=symbol_activations(memory,activations)
    observation=(text=String(text),active=local_active);event_key=(origin,String(event_id))
    if haskey(memory["observations"],event_key)
        memory["observations"][event_key]==observation || error("conflicting symbol expression observation")
        return false
    end
    memory["observations"][event_key]=deepcopy(observation)
    rows=symbol_expression_distribution(memory,text)
    divisor=max(1.,sum(values(local_active)));updated=String[]
    for row in rows
        salience=get(local_active,row.ref,0.);salience>0 || continue
        memory["compositions"][row.ref]["support"]+=salience/divisor
        for use in symbol_expression_uses(memory,text,row.ref)
            memory["words"][use.word]["links"][use.ref]["used_since_sleep"]=true
        end
        push!(updated,row.ref)
    end
    # No decomposition can be inferred from one finished object's appearance.
    # Unknown terms/structures leave only this observation receipt.
    symbol_record!(memory,"expression_observed";origin=String(origin),source=String(event_id),
        text=String(text),active=copy(local_active),updated=updated)
    !isempty(updated)
end

function symbol_expression_mark_used!(memory,text,ref;source,role,now)
    role_name=String(role);role_name in ("spoken","heard","written") || error("invalid symbol use role")
    uses=symbol_expression_uses(memory,text,ref);isempty(uses) && return false
    key=(:use,repr((String(source),role_name,String(text),String(ref))))
    haskey(memory["observations"],key) && return false
    memory["observations"][key]=(text=String(text),active=Dict(String(ref)=>1.))
    for use in unique(uses)
        symbol_mark_used!(memory,use.word,use.ref;source,role=role_name,now)
    end
    symbol_record!(memory,"expression_used";source=String(source),role=role_name,
        text=String(text),ref=String(ref),components=copy(uses),us=now)
    true
end

function symbol_expression_feedback!(memory,source,trial,observed)
    node=memory["phrase_nodes"][trial.word];relation=memory["compositions"][trial.ref]
    comparable=observed!==nothing && !isempty(observed)
    result=comparable ? get(observed,trial.ref,0.)/max(1.,sum(values(observed))) : nothing
    before=node["loop"].methods[trial.ref].H
    resolve_method!(node["loop"],source,nothing,nothing;creditable=false,goal_H_increment=0.,
        method_forecast=comparable ? (trial.expected,result) : nothing)
    if comparable
        relation["outcome_sum"]+=result;relation["outcome_samples"]+=1
        symbol_observe_expression_context!(memory,:feedback,source,trial.word,observed)
    end
    after=node["loop"].methods[trial.ref].H
    symbol_record!(memory,"expression_result";source=String(source),text=trial.word,ref=trial.ref,
        expected=trial.expected,observed=result,H_before=before,H_after=after)
    memory["completed"][String(source)]=deepcopy(observed);memory["pending"]=nothing
    true
end
