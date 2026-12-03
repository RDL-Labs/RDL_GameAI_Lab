# 暫定固定・局所専用: enabled=false が既定。通常LWからはinclude/呼出ししない。
# 本人が先に持つ構成MBと既知語を、公表可能な語の選択肢へ射影する。
# 行為/段階の分解・初期語彙・指し返し機会は実験教材で与える設定であり、
# APIから意味構造を教え込む経路ではない。将来は本人の発表/共同注意へ置換する。
# 文字数・語数・支持量・選択は既存symbol系を共用し、独自の成功報酬は足さない。

function configured_symbol_combination_local_words(memory,ref)
    sort!([String(word) for (word,node) in memory["words"] if
        configured_symbol_teacher_expression_terms(word,memory["word_profile"])!==nothing &&
        !occursin(' ',word) && haskey(node["links"],ref) && symbol_link_active(node["links"][ref])])
end

function configured_symbol_combination_local_descriptor(memory,ref)
    payload=get(memory["targets"],ref,nothing)
    payload isa AbstractDict && haskey(payload,"public_descriptor") || return nothing
    # The fixture explicitly attaches public facets to already owned concepts.
    # Other target fields, histories, H and private references are never sent.
    configured_symbol_teacher_public_descriptor(payload["public_descriptor"];allow_new_combinations=true)
end

function configured_symbol_combination_local_public(state,refs;enabled=false)
    enabled || return nothing
    memory=state["symbol_mb_language"]["memory"]
    topics=Any[];names=Dict{String,Any}()
    for ref in refs
        descriptor=configured_symbol_combination_local_descriptor(memory,ref)
        descriptor===nothing && continue
        key="combination-topic:"*bytes2hex(sha256(configured_symbol_teacher_canonical(descriptor)))
        components=Any[]
        relation=get(get(memory,"compositions",D()),ref,nothing)
        if relation!==nothing && relation["support"]>0
            for component_ref in relation["components"]
                component_descriptor=configured_symbol_combination_local_descriptor(memory,component_ref)
                words=configured_symbol_combination_local_words(memory,component_ref)
                component_descriptor===nothing || isempty(words) ||
                    push!(components,D("descriptor"=>component_descriptor,"words"=>words))
            end
            length(components)==length(relation["components"]) || empty!(components)
        end
        # No phrase is prewritten: the teacher chooses a word from each slot.
        options=isempty(components) ? Any[] : [D("components"=>components)]
        push!(topics,D("topic_id"=>key,"descriptor"=>descriptor,"known_expressions"=>Any[],
            "allowed_compositions"=>options,"speakers"=>Any[]))
        for target in [ref;relation===nothing ? String[] : relation["components"]]
            public_descriptor=configured_symbol_combination_local_descriptor(memory,target)
            public_descriptor===nothing && continue
            for word in configured_symbol_combination_local_words(memory,target)
                row=D("word"=>word,"descriptor"=>public_descriptor)
                names[configured_symbol_teacher_canonical(row)]=row
            end
        end
    end
    sort!(topics;by=topic->topic["topic_id"])
    (topics=topics,names=[names[key] for key in sort!(collect(keys(names)))])
end

# own_observed is the receiver's comparison evidence, not an API target/ref.
# The fixture supplies public demonstration/point receipts as a declared shortcut.
# Unknown words/relations are deferred; wrong but interpretable expressions get
# ordinary local comparison feedback. No retries until the intended answer wins.
function configured_symbol_combination_local_confirm!(state,source,word,own_observed;
        enabled=false,now=1,group="home")
    enabled || return D("status"=>"disabled")
    memory=state["symbol_mb_language"]["memory"]
    observed=own_observed===nothing ? nothing : symbol_activations(memory,own_observed)
    receipt=(word=String(word),observed=deepcopy(observed),now=now,group=String(group))
    previous=get(get(state,"configured_combination_local",D()),source,nothing)
    if previous!==nothing
        previous["receipt"]==receipt || error("conflicting local combination receipt")
        return deepcopy(previous["result"])
    end
    result=D("status"=>"deferred","word"=>String(word),"source"=>String(source),"owner"=>state["actor"])
    if memory["pending"]!==nothing
        result["reason"]="interpretation_busy"
    elseif !configured_symbol_teacher_expression_valid(word,memory["word_profile"])
        result["reason"]="invalid_form"
    elseif observed===nothing || isempty(observed)
        result["reason"]="no_own_comparison"
    else
        decision=symbol_begin!(memory,word,source)
        if decision===nothing
            result["reason"]="unknown_word_or_relation"
        else
            symbol_feedback!(memory,source,observed)
            point=(id=source*":"*state["actor"]*":point",actor=state["actor"],text=word,
                display=source*":demonstration",us=now,status="performed",gesture="point")
            confirmed=configured_symbol_agreement_confirm!(state,group,source,decision;now,receipt=point)
            result["status"]=confirmed ? "confirmed" : "mismatch"
            result["decision_ref"]=decision.ref
            result["probability"]=decision.probability
            if confirmed
                result["confirmation_id"]=point.id
                symbol_mark_used!(memory,word,decision.ref;source=point.id,role="spoken",now)
            end
        end
    end
    get!(() -> D(),state,"configured_combination_local")[source]=D("receipt"=>receipt,"result"=>deepcopy(result))
    result
end
