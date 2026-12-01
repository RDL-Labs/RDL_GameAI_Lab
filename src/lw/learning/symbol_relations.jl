# Experimental owner-local symbol MB adapter. Explicit include only; normal LW
# keeps its existing food-language path. Targets are references to existing MBs,
# never entries in a global meaning table. This layer does not perceive the world.
# Its input activations must already have been formed in the receiver's memory.
using Random

# Provisional association units: log(1+co-observation support) and current
# contextual salience. A one-sample prior keeps uncertain correspondence from
# becoming an assured outcome. H/threshold and softmax reuse BasicLoop unchanged.
const SYMBOL_RELATION_RULES=(prior_samples=1.,context_gain=1.,records=128)

function symbol_memory(owner;seed=1)
    naming=BasicLoop(String(owner)*":symbol-naming";probabilistic=true,seed)
    D("owner"=>String(owner),"seed"=>seed,"rng"=>naming.rng,"targets"=>D(),
      "words"=>D(),"observations"=>Dict{Tuple{Symbol,String},Any}(),"completed"=>D(),"pending"=>nothing,
      "records"=>Any[])
end

function symbol_register!(memory,ref::AbstractString,payload)
    key=String(ref)
    isempty(key) && error("symbol reference must be owner-local and nonempty")
    targets=memory["targets"]
    if haskey(targets,key)
        targets[key]===payload || error("symbol reference already bound to another MB")
        return key
    end
    targets[key]=payload
    key
end

function symbol_record!(memory,event;kwargs...)
    push!(memory["records"],D("event"=>event,(String(k)=>v for (k,v) in kwargs)...))
    length(memory["records"])>SYMBOL_RELATION_RULES.records && popfirst!(memory["records"])
    nothing
end

symbol_valid_word(word)=word isa AbstractString && length(word)==1 && only(word) in 'A':'Z'

function symbol_node!(memory,word)
    get!(memory["words"],String(word)) do
        D("links"=>D(),"loop"=>BasicLoop(memory["owner"]*":symbol:"*word;
            probabilistic=true,seed=memory["seed"]))
    end
end

function symbol_link!(node,ref)
    get!(() -> D("support"=>0.,"outcome_sum"=>0.,"outcome_samples"=>0),node["links"],ref)
end

function symbol_activations(memory,activations)
    selected=Dict{String,Float64}()
    for (ref,weight) in pairs(activations)
        weight isa Real && !(weight isa Bool) && isfinite(weight) && 0<=weight<=1 ||
            error("symbol activation must be finite salience in [0,1]")
        # Unknown IDs, including another owner's refs, cannot create target MBs.
        haskey(memory["targets"],ref) && weight>0 && (selected[String(ref)]=Float64(weight))
    end
    selected
end

symbol_observe!(memory,event_id,text,activations)=
    symbol_observe_context!(memory,:observation,event_id,text,activations)

function symbol_observe_context!(memory,origin,event_id,text,activations)
    local_active=symbol_activations(memory,activations)
    observation=(text=String(text),active=local_active)
    event_key=(origin,String(event_id))
    if haskey(memory["observations"],event_key)
        memory["observations"][event_key]==observation || error("conflicting symbol observation")
        return false
    end
    memory["observations"][event_key]=deepcopy(observation)
    words=sort!(unique(filter(symbol_valid_word,String.(split(text)))))
    (isempty(words) || isempty(local_active)) && return false
    # One utterance contributes at most one support unit per word, shared among
    # plausible local MBs. Weak attention does not become a full observation.
    divisor=max(1.,sum(values(local_active)))
    for word in words
        node=symbol_node!(memory,word)
        for ref in sort!(collect(keys(local_active)))
            link=symbol_link!(node,ref)
            link["support"]+=local_active[ref]/divisor
        end
    end
    symbol_record!(memory,"association_observed";origin=String(origin),source=String(event_id),words,active=copy(local_active))
    true
end

function symbol_distribution(memory,word;context=Dict())
    node=get(memory["words"],word,nothing)
    node===nothing && return NamedTuple[]
    local_context=symbol_activations(memory,context)
    refs=sort!([ref for ref in keys(node["links"]) if haskey(memory["targets"],ref)])
    isempty(refs) && return NamedTuple[]
    total_support=sum(node["links"][ref]["support"] for ref in refs)
    candidates=[D("method"=>ref,"question"=>"symbol_correspondence",
        "priority"=>log1p(node["links"][ref]["support"])+
            SYMBOL_RELATION_RULES.context_gain*get(local_context,ref,0.)) for ref in refs]
    probabilities=method_distribution(node["loop"],candidates)
    map(eachindex(refs)) do i
        ref=refs[i];link=node["links"][ref]
        method=get(node["loop"].methods,ref,nothing)
        # Freeze this prediction in begin!, before the response is observed.
        prior=link["support"]/(SYMBOL_RELATION_RULES.prior_samples+total_support)
        expected=(SYMBOL_RELATION_RULES.prior_samples*prior+link["outcome_sum"])/
            (SYMBOL_RELATION_RULES.prior_samples+link["outcome_samples"])
        (ref=ref,support=link["support"],H=method===nothing ? 0. : method.H,
            priority=candidates[i]["priority"],score=method_score_parts(node["loop"],candidates[i]).score,
            probability=probabilities[i],expected=expected)
    end
end

function symbol_name!(memory,ref)
    haskey(memory["targets"],ref) || error("cannot name an unremembered MB")
    choices=NamedTuple[]
    for word in sort!(collect(keys(memory["words"])))
        for row in symbol_distribution(memory,word)
            row.ref==ref && push!(choices,(word=word,score=row.score))
        end
    end
    if !isempty(choices)
        sort!(choices;by=x->(-x.score,x.word))
        return first(choices).word
    end
    unused=[string(letter) for letter in 'A':'Z' if !haskey(memory["words"],string(letter))]
    # There is no 26-MB cap: reusing a form creates ambiguity, not an ID collision.
    word=rand(memory["rng"],isempty(unused) ? string.(collect('A':'Z')) : unused)
    symbol_link!(symbol_node!(memory,word),String(ref))["support"]+=1.
    symbol_record!(memory,"self_named";word,ref=String(ref))
    word
end

function symbol_begin!(memory,word,source;context=Dict())
    memory["pending"]===nothing || error("a symbol interpretation is already pending")
    haskey(memory["completed"],source) && error("symbol trial source already completed")
    rows=symbol_distribution(memory,word;context)
    isempty(rows) && return nothing
    node=memory["words"][word]
    candidates=[D("method"=>row.ref,"priority"=>row.priority,"question"=>"symbol_correspondence") for row in rows]
    choice=choose_method!(node["loop"],candidates,source)
    row=only(filter(r->r.ref==choice["method"],rows))
    decision=(ref=row.ref,word=String(word),source=String(source),expected=row.expected,
        probability=row.probability)
    memory["pending"]=decision
    symbol_record!(memory,"interpreted";source=String(source),word=String(word),ref=row.ref,
        expected=row.expected,probability=row.probability)
    decision
end

function symbol_feedback!(memory,source,observed_activations)
    # Caller supplies comparable follow-up reference evidence for this utterance
    # (e.g. a visible correction). Unrelated current thoughts or a refused price
    # are not evidence of failed meaning. This function cannot infer that scope.
    # nothing means no comparable observation; an empty observed set is also
    # insufficient evidence. Neither is a failed communication verdict.
    observed=observed_activations===nothing ? nothing : symbol_activations(memory,observed_activations)
    if haskey(memory["completed"],source)
        memory["completed"][source]==observed || error("conflicting symbol trial result")
        return false
    end
    trial=memory["pending"]
    trial!==nothing && trial.source==source || error("symbol result not bound to pending interpretation")
    node=memory["words"][trial.word];link=node["links"][trial.ref]
    comparable=observed!==nothing && !isempty(observed)
    result=comparable ? get(observed,trial.ref,0.)/max(1.,sum(values(observed))) : nothing
    before=node["loop"].methods[trial.ref].H
    resolve_method!(node["loop"],source,nothing,nothing;creditable=false,goal_H_increment=0.,
        method_forecast=comparable ? (trial.expected,result) : nothing)
    if comparable
        link["outcome_sum"]+=result;link["outcome_samples"]+=1
        # This is a follow-up observation of the same sign and local context,
        # not an oracle match to the speaker's intended reference.
        # Separate receipt namespaces prevent a public observation ID from
        # colliding with internal feedback after the trial has been resolved.
        symbol_observe_context!(memory,:feedback,source,trial.word,observed)
    end
    after=node["loop"].methods[trial.ref].H
    symbol_record!(memory,"correspondence_result";source=String(source),word=trial.word,ref=trial.ref,
        expected=trial.expected,observed=result,H_before=before,H_after=after)
    memory["completed"][String(source)]=deepcopy(observed)
    memory["pending"]=nothing
    true
end

function symbol_snapshot(memory)
    D("owner"=>memory["owner"],"target_refs"=>sort!(collect(keys(memory["targets"]))),
        "words"=>D(word=>D("links"=>deepcopy(node["links"]),"loop"=>loop_snapshot(node["loop"]))
            for (word,node) in memory["words"]),
        "pending"=>memory["pending"],"observations"=>length(memory["observations"]),
        "completed"=>length(memory["completed"]),"records"=>deepcopy(memory["records"]))
end
