# Experimental owner-local symbol MB adapter. Loading defines the shared API;
# configured adapters decide whether it runs. Targets reference existing MBs,
# never entries in a global meaning table. This layer does not perceive the world.
# Its input activations must already have been formed in the receiver's memory.
using Random
isdefined(@__MODULE__,:configured_symbol_valid_word) || include("../configured_paths/symbol_word_forms.jl")

# Provisional association units: log(1+co-observation support) and current
# contextual salience. A one-sample prior keeps uncertain correspondence from
# becoming an assured outcome. H/threshold and softmax reuse BasicLoop unchanged.
const SYMBOL_RELATION_RULES=(prior_samples=1.,context_gain=1.,records=128)
# Provisional sleep consolidation units, not elapsed-wall-time freshness.
# Unused name relations retain 95% of support per completed sleep-review day;
# provisional slower forgetting (2026-12-05), shared by taught/self-named words.
# below 0.1 association units they leave retrieval, while their audit/H remains.
const SYMBOL_FORGETTING_RULES=(retention=.95,minimum_support=.1)

function symbol_memory(owner;seed=1,word_profile="hiragana")
    symbol_profile=configured_symbol_word_profile(word_profile)
    naming=BasicLoop(String(owner)*":symbol-naming";probabilistic=true,seed)
    D("owner"=>String(owner),"seed"=>seed,"word_profile"=>symbol_profile,"rng"=>naming.rng,"targets"=>D(),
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

symbol_valid_word(word)=configured_symbol_valid_word(word)

function symbol_node!(memory,word)
    get!(memory["words"],String(word)) do
        D("links"=>D(),"loop"=>BasicLoop(memory["owner"]*":symbol:"*word;
            probabilistic=true,seed=memory["seed"]))
    end
end

function symbol_link!(node,ref)
    get!(() -> D("support"=>0.,"outcome_sum"=>0.,"outcome_samples"=>0,
        "active"=>true,"used_since_sleep"=>false),node["links"],ref)
end

symbol_link_active(link)=get(link,"active",true) && link["support"]>0

# Call only for an actually spoken/interpreted/written relation. Preparing a
# candidate, generating a name or reading a snapshot is not use. Receipt dedup survives
# sleep/forgetting, so replay cannot rescue an obsolete alias.
function symbol_mark_used!(memory,word,ref;source,role,now)
    symbol_is_compound(word) && return symbol_expression_mark_used!(memory,word,ref;source,role,now)
    role_name=String(role)
    role_name in ("spoken","heard","written") || error("invalid symbol use role")
    node=get(memory["words"],word,nothing);node===nothing && return false
    link=get(node["links"],ref,nothing)
    link!==nothing && symbol_link_active(link) || return false
    haskey(memory["targets"],ref) || return false
    key=(:use,repr((String(source),role_name,String(word),String(ref))))
    haskey(memory["observations"],key) && return false
    memory["observations"][key]=(text=String(word),active=Dict(String(ref)=>1.))
    link["used_since_sleep"]=true
    symbol_record!(memory,"name_used";source=String(source),role=role_name,
        word=String(word),ref=String(ref),us=now)
    true
end

# Completed sleep only; at most once per simulation day. This deliberately
# preserves target MBs, predictive outcomes and H. A forgotten relation cannot
# be selected, but a fresh real observation may relearn it. Pending semantic
# trials protect their entire word until their original result is resolved.
function symbol_sleep_forget!(memory,day;retention=SYMBOL_FORGETTING_RULES.retention,
        minimum_support=SYMBOL_FORGETTING_RULES.minimum_support)
    day isa Integer && !(day isa Bool) && day>=0 || error("invalid symbol sleep day")
    0<retention<1 && isfinite(retention) || error("invalid symbol retention")
    minimum_support>0 && isfinite(minimum_support) || error("invalid symbol support floor")
    sleep_state=get!(() -> D("last_day"=>nothing,"reviews"=>0,"forgotten_links"=>0),memory,"forgetting")
    previous=sleep_state["last_day"]
    previous===nothing || day>=previous || error("symbol sleep day rewind")
    empty_result=(applied=false,decayed=0,retained=0,pending=0,forgotten=NamedTuple[])
    previous==day && return empty_result
    decayed=0;retained=0;protected=0;forgotten=NamedTuple[]
    pending=memory["pending"]
    pending_components=pending===nothing ? Set{Tuple{String,String}}() :
        Set((use.word,use.ref) for use in symbol_expression_uses(memory,pending.word,pending.ref))
    for word in sort!(collect(keys(memory["words"])))
        node=memory["words"][word]
        for ref in sort!(collect(keys(node["links"])))
            link=node["links"][ref];symbol_link_active(link) || continue
            if pending!==nothing && (pending.word==word || (word,ref) in pending_components)
                protected+=1;continue
            elseif get(link,"used_since_sleep",false)
                retained+=1
            else
                link["support"]*=retention;decayed+=1
                if link["support"]<minimum_support
                    link["active"]=false
                    push!(forgotten,(word=String(word),ref=String(ref)))
                end
            end
            link["used_since_sleep"]=false
        end
    end
    sleep_state["last_day"]=Int(day);sleep_state["reviews"]+=1
    sleep_state["forgotten_links"]+=length(forgotten)
    result=(applied=true,decayed=decayed,retained=retained,pending=protected,forgotten=forgotten)
    symbol_record!(memory,"sleep_name_review";day=Int(day),decayed,retained,
        pending=protected,forgotten=copy(forgotten))
    result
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
            link["active"]=true
            link["used_since_sleep"]=true
        end
    end
    symbol_record!(memory,"association_observed";origin=String(origin),source=String(event_id),words,active=copy(local_active))
    true
end

function symbol_distribution(memory,word;context=Dict())
    symbol_is_compound(word) && return symbol_expression_distribution(memory,word;context)
    node=get(memory["words"],word,nothing)
    node===nothing && return NamedTuple[]
    local_context=symbol_activations(memory,context)
    refs=sort!([ref for ref in keys(node["links"]) if haskey(memory["targets"],ref) && symbol_link_active(node["links"][ref])])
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
    composition=get(get(memory,"compositions",D()),String(ref),nothing)
    if composition!==nothing
        expression=join([symbol_name!(memory,component) for component in composition["components"]]," ")
        symbol_expression_valid(expression) || error("composed name exceeds expression bounds")
        return expression
    end
    # 暫定固定の語形規則だけを設定経路へ委譲する。意味・H・実使用は本人MBに残す。
    # Collisions concern this owner's active names only; ambiguity remains legal.
    word=configured_symbol_new_word(memory["rng"],candidate ->
        haskey(memory["words"],candidate) &&
        any(symbol_link_active,values(memory["words"][candidate]["links"]));
        profile=get(memory,"word_profile","hiragana"))
    named_link=symbol_link!(symbol_node!(memory,word),String(ref))
    named_link["support"]+=1.;named_link["active"]=true
    symbol_record!(memory,"self_named";word,ref=String(ref),word_profile=get(memory,"word_profile","hiragana"))
    word
end

function symbol_begin!(memory,word,source;context=Dict())
    memory["pending"]===nothing || error("a symbol interpretation is already pending")
    haskey(memory["completed"],source) && error("symbol trial source already completed")
    rows=symbol_distribution(memory,word;context)
    isempty(rows) && return nothing
    node=symbol_is_compound(word) ? symbol_expression_node!(memory,word) : memory["words"][word]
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
    symbol_is_compound(trial.word) && return symbol_expression_feedback!(memory,source,trial,observed)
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
    snapshot=D("owner"=>memory["owner"],"word_profile"=>get(memory,"word_profile","hiragana"),
        "target_refs"=>sort!(collect(keys(memory["targets"]))),
        "words"=>D(word=>D("links"=>deepcopy(node["links"]),"loop"=>loop_snapshot(node["loop"]))
            for (word,node) in memory["words"]),
        "pending"=>memory["pending"],"observations"=>length(memory["observations"]),
        "completed"=>length(memory["completed"]),"records"=>deepcopy(memory["records"]),
        "forgetting"=>deepcopy(get(memory,"forgetting",nothing)))
    if haskey(memory,"compositions")
        snapshot["compositions"]=deepcopy(memory["compositions"])
        snapshot["phrase_nodes"]=D(text=>D("loop"=>loop_snapshot(node["loop"]))
            for (text,node) in get(memory,"phrase_nodes",D()))
    end
    snapshot
end

include("symbol_expressions.jl")
