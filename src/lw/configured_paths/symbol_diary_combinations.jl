# 暫定固定: scene.symbol_diary_combinations=false (既定OFF)。行為/段階の
# 概念と四語を初期教材として一度だけ与える。自然な意味獲得の成果ではない。
# 本人に実際に残る日記用episode(action,outcome)だけを既存の分類MBへ射影し、
# その分類一か所に構成を置く。同じ意味の各episodeへ重複候補を作らない。
# 世界の正解・他者MBは参照せず、元episode/Hを変更しない。日記への分類参照と
# 初期支持は設定上の近道。将来は本人の分類、段階概念、共同注意からの獲得へ置換。
# 語/構成の初期支持は既存SYMBOL_EXPRESSION_RULES.initial_supportを共用する。
# 再setup・保存復元・OFF→ON・睡眠忘却後にも語を再注入しない。
const SYMBOL_DIARY_COMBINATION_VERSION="owner-action-stage-initial-v1"
const SYMBOL_DIARY_COMBINATION_LEXEMES=(
    (key="process",domain="action",field="action",value="process_food",hiragana="つくる",english="make"),
    (key="fish",domain="action",field="action",value="fish",hiragana="つる",english="angul"),
    (key="ongoing",domain="stage",field="stage",value="ongoing",hiragana="とちゅう",english="ongo"),
    (key="completed",domain="stage",field="stage",value="completed",hiragana="おわり",english="over"))

configured_symbol_diary_combinations_enabled(state)=
    get(get(get(state,"symbol_mb_language",D()),"diary_combinations",D()),"enabled",false)

function configured_symbol_diary_combinations_setup!(state,enabled;now=nothing)
    enabled isa Bool || error("invalid diary combinations flag")
    channel=get(state,"symbol_mb_language",nothing)
    initial=channel===nothing ? nothing : get(channel,"diary_combinations",nothing)
    if !enabled
        initial===nothing || (initial["enabled"]=false)
        return nothing
    end
    configured_symbol_mb_enabled(state) || error("diary combinations require owner symbol memory")
    memory=channel["memory"]
    memory["owner"]==state["actor"] || error("diary combinations memory owner mismatch")
    if initial!==nothing && initial["applied"]
        initial["enabled"]=true
        return nothing
    end
    profile=memory["word_profile"]
    for entry in SYMBOL_DIARY_COMBINATION_LEXEMES
        word=profile=="hiragana" ? entry.hiragana : entry.english
        configured_symbol_teacher_expression_valid(word,profile) || error("invalid diary component word")
    end
    initial=D("enabled"=>true,"applied"=>false,"version"=>SYMBOL_DIARY_COMBINATION_VERSION,
        "profile"=>profile,"records"=>Any[],"component_refs"=>D(),"projections"=>D(),
        "origin"=>"configured_initial_knowledge")
    channel["diary_combinations"]=initial
    get!(() -> D("topics"=>D(),"episode_refs"=>D()),channel,"diary_topics")
    for entry in SYMBOL_DIARY_COMBINATION_LEXEMES
        descriptor=D("type"=>entry.domain,entry.field=>entry.value)
        payload=D("owner"=>state["actor"],"public_descriptor"=>descriptor,
            "origin"=>"configured_initial_knowledge","version"=>initial["version"])
        ref=configured_symbol_mb_bind!(state,entry.domain,"diary-initial:"*entry.key,payload)
        initial["component_refs"][entry.key]=ref
        word=profile=="hiragana" ? entry.hiragana : entry.english
        link=symbol_link!(symbol_node!(memory,word),ref)
        link["support"]+=SYMBOL_EXPRESSION_RULES.initial_support;link["active"]=true
        push!(initial["records"],D("word"=>word,"ref"=>ref,"component"=>entry.key,
            "support"=>SYMBOL_EXPRESSION_RULES.initial_support,"origin"=>"configured_initial_knowledge"))
        symbol_record!(memory,"configured_diary_component_name";word,ref,
            support=SYMBOL_EXPRESSION_RULES.initial_support,version=initial["version"],us=now)
    end
    initial["applied"]=true
    nothing
end

function configured_symbol_diary_combinations_keys(descriptor)
    get(descriptor,"type",nothing)=="action_outcome" || return nothing
    pair=(descriptor["action"],descriptor["outcome"])
    pair==("process_food","processing") ? ("process","ongoing") :
        pair==("process_food","processed") ? ("process","completed") :
        pair==("fish","fishing") ? ("fish","ongoing") : nothing
end

function configured_symbol_diary_combinations_project!(state,topic)
    configured_symbol_diary_combinations_enabled(state) || return nothing
    component_keys=configured_symbol_diary_combinations_keys(topic["descriptor"])
    component_keys===nothing && return nothing
    channel=state["symbol_mb_language"];memory=channel["memory"];initial=channel["diary_combinations"]
    # The generic topic projection may also handle appearances. Here only real,
    # retained owner episodes with precisely this public descriptor are evidence.
    evidence=[ref for ref in topic["evidence_refs"] if
        configured_symbol_diary_descriptor(state,ref)==topic["descriptor"]]
    isempty(evidence) && return nothing
    topic_ref=topic["ref"]
    haskey(initial["projections"],topic_ref) && return nothing
    components=String[initial["component_refs"][key] for key in component_keys]
    all(ref->haskey(memory["targets"],ref),components) || return nothing
    symbol_composition!(memory,topic_ref,components)
    initial["projections"][topic_ref]=D("components"=>components,"initial_evidence_refs"=>copy(evidence),
        "origin"=>"configured_owner_episode_category","version"=>initial["version"])
    nothing
end

# Called after the ordinary diary source collection/binding, before readout.
# Merely passing an unbound, foreign, unsupported or private concept creates no MB.
function configured_symbol_diary_combinations_sync!(state,refs)
    configured_symbol_diary_combinations_enabled(state) || return nothing
    for ref in sort!(unique(String.(collect(refs))))
        descriptor=configured_symbol_diary_descriptor(state,ref)
        descriptor===nothing && continue
        configured_symbol_diary_combinations_keys(descriptor)===nothing && continue
        configured_symbol_diary_meeting_projection!(state,descriptor,String[ref])
    end
    nothing
end

function configured_symbol_diary_combinations_component_descriptor(state,ref)
    configured_symbol_diary_combinations_enabled(state) || return nothing
    channel=state["symbol_mb_language"];initial=channel["diary_combinations"]
    ref in values(initial["component_refs"]) || return nothing
    payload=get(channel["memory"]["targets"],ref,nothing)
    payload isa AbstractDict && get(payload,"owner",nothing)==state["actor"] || return nothing
    configured_symbol_teacher_public_descriptor(payload["public_descriptor"];allow_new_combinations=true)
end

# Publish slots, not a prewritten whole phrase or a private vocabulary dump.
function configured_symbol_diary_combinations_public(state,ref)
    configured_symbol_diary_combinations_enabled(state) || return Any[]
    memory=state["symbol_mb_language"]["memory"]
    relation=get(get(memory,"compositions",D()),ref,nothing)
    relation!==nothing && relation["support"]>0 || return Any[]
    components=Any[]
    for component_ref in relation["components"]
        descriptor=configured_symbol_diary_component_descriptor(state,component_ref)
        descriptor===nothing && return Any[]
        words=sort!(String[word for (word,node) in memory["words"] if
            !occursin(' ',word) && configured_symbol_teacher_expression_valid(word,memory["word_profile"]) &&
            haskey(node["links"],component_ref) && symbol_link_active(node["links"][component_ref])])
        isempty(words) && return Any[]
        push!(components,D("descriptor"=>descriptor,"words"=>words))
    end
    Any[D("components"=>components)]
end
