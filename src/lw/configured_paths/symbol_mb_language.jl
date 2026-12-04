# 暫定固定: scene.symbol_mb_language=false（既定）。alphabet_trade_languageの
# 任意接続で、教官への注視と物/場所/作業/加工系列の提示順を作者が設定する。
# 対象は本人の観測記憶と実際に成立したprocessing_mb。話題/注視roleは固定の
# ジェスチャー相当であり、自由な話題形成・動詞理解を実装済みとはしない。
# 将来は目的・共同注意・教示経験からの話題選択へ置換する。
# 通常観測の食品表利用は教師自身の所持品を知覚へ射影する境界。
# 別途symbol_starter_vocabularyを明示ONにすると六食品の初期知識を設定する。
# 聞き手の意味は本人MBから選び、world kindへの逆引きはしない。
isdefined(@__MODULE__,:symbol_memory) || include("../learning/symbol_relations.jl")
const SYMBOL_MB_LANGUAGE_RULES=(teacher_samples=2,records=ALPHABET_LANGUAGE_RULES.records)

configured_symbol_mb_enabled(state)=get(get(state,"symbol_mb_language",D()),"enabled",false)
function configured_symbol_mb_setup!(state,enabled;seed=1,word_profile=nothing)
    enabled isa Bool || error("symbol MB language flag must be Bool")
    symbol_profile=word_profile===nothing ? nothing : configured_symbol_word_profile(word_profile)
    if enabled
        symbol_channel=get!(() -> D("enabled"=>true,"memory"=>symbol_memory(state["actor"];seed,
                word_profile=symbol_profile===nothing ? "hiragana" : symbol_profile),
            "objects"=>D(),"places"=>D(),"actions"=>D(),"domains"=>D(),
            "kind_refs"=>Dict{Int,String}(),"teacher_samples"=>D(),
            "observation_frames"=>D(),"interpretations"=>0),state,"symbol_mb_language")
        symbol_channel["enabled"]=true
        # 暫定固定の命名設定のみ。既存語・参照・H・未決試行・RNGを初期化しない。
        symbol_profile===nothing ? get!(symbol_channel["memory"],"word_profile","hiragana") :
            (symbol_channel["memory"]["word_profile"]=symbol_profile)
    elseif haskey(state,"symbol_mb_language")
        state["symbol_mb_language"]["enabled"]=false
    end
    nothing
end

function configured_symbol_mb_ref(state,domain,key)
    state["actor"]*":symbol-target:"*domain*":"*bytes2hex(sha256(String(key)))
end
function configured_symbol_mb_bind!(state,domain,key,payload)
    channel=state["symbol_mb_language"]
    ref=configured_symbol_mb_ref(state,domain,key)
    symbol_register!(channel["memory"],ref,payload)
    channel["domains"][ref]=String(domain)
    ref
end

# Shared readout of an already declared owner category. The category projection
# remains configured; reading a name does not classify, teach or register an MB.
function configured_symbol_mb_meaning_ref(state,ref,group="home")
    group=="home" && isdefined(@__MODULE__,:configured_symbol_diary_topic_ref) || return String(ref)
    resolved=configured_symbol_diary_topic_ref(state,ref)
    resolved isa AbstractString || error("symbol topic reference must be a string")
    memory=state["symbol_mb_language"]["memory"]
    haskey(memory["targets"],ref) && haskey(memory["targets"],resolved) || return String(ref)
    String(resolved)
end

# Owner-local, still-live agreement; a teacher roster is not evidence that the
# owner heard an agreement. Preserve the existing diary/group preference.
function configured_symbol_mb_agreement(state,ref,group)
    ref=configured_symbol_mb_meaning_ref(state,ref,group)
    agreement_group=String(group)
    word=configured_symbol_agreement_word(state,ref;group=agreement_group)
    if word===nothing && group=="home"
        word=configured_symbol_requested_runtime_word(state,ref;group)
        if word!==nothing
            agreement_group=state["symbol_requested_runtime"]["groups"][ref]
        end
    end
    word===nothing && return nothing
    relation=configured_symbol_agreement_group(state,agreement_group)["relations"][ref]
    (word=String(word),context=String(group),agreement_group=agreement_group,
        proposal_id=relation["proposal_id"],announcement=relation["announcement"],
        confirmed_us=relation["confirmed_us"],
        historical_confirmed_by=copy(relation["confirmed_by"]))
end

"Read an existing expression for an owner MB, without naming, teaching or recording use."
function configured_symbol_mb_known_expression(state,ref;group="home",ancestors=Set{String}())
    memory=state["symbol_mb_language"]["memory"]
    haskey(memory["targets"],ref) && !(ref in ancestors) || return nothing
    ref=configured_symbol_mb_meaning_ref(state,ref,group)
    ref in ancestors && return nothing
    agreement=configured_symbol_mb_agreement(state,ref,group)
    agreement!==nothing && return agreement.word
    candidates=NamedTuple[]
    for word in sort!(collect(keys(memory["words"])))
        symbol_valid_word(word) || continue
        for row in symbol_distribution(memory,word)
            row.ref==ref && push!(candidates,(word=word,score=row.score))
        end
    end
    if !isempty(candidates)
        sort!(candidates;by=row->(-row.score,row.word))
        return String(first(candidates).word)
    end
    composition=get(get(memory,"compositions",D()),ref,nothing)
    composition===nothing && return nothing
    terms=String[]
    for component in composition["components"]
        term=configured_symbol_mb_known_expression(state,component;group,
            ancestors=union(ancestors,Set([String(ref)])))
        term===nothing && return nothing # Unknown components are not fabricated.
        push!(terms,term)
    end
    expression=join(terms," ")
    symbol_expression_valid(expression) && symbol_expression_live(memory,expression,ref) ? expression : nothing
end

function configured_symbol_mb_object!(state,appearance)
    channel=state["symbol_mb_language"]
    record=get!(() -> D("appearance"=>String(appearance),"samples"=>0,
        "taste_sources"=>String[],"last_us"=>nothing),channel["objects"],String(appearance))
    ref=configured_symbol_mb_bind!(state,"object",appearance,record)
    ref,record
end

# The input is an actual observer-bound visual packet. No teacher private
# reference, material ID or desired meaning enters these owner-local records.
function configured_symbol_mb_observation!(state,map,packet,now)
    active=Dict(domain=>Dict{String,Float64}() for domain in ("object","place","action","episode"))
    configured_symbol_mb_enabled(state) && packet!==nothing || return active
    packet["observer"]==state["actor"]==map["actor"] || error("symbol observation owner")
    packet["capture_us"]==now && packet["source"]=="ob:$now:$(state["actor"])" || error("symbol observation source")
    channel=state["symbol_mb_language"]
    signature=(us=Int(now),appearance=packet["appearance"],place=packet["place"],activity=packet["activity"])
    previous=get(channel["observation_frames"],packet["peer"],nothing)
    previous!==nothing && previous.us>now && error("symbol observation time rewind")
    new_frame=previous!=signature
    previous!==nothing && previous.us==now && previous!=signature && error("conflicting symbol observation frame")
    channel["observation_frames"][packet["peer"]]=signature
    object_ref,object_record=configured_symbol_mb_object!(state,packet["appearance"])
    if new_frame
        object_record["samples"]+=1;object_record["last_us"]=Int(now)
    end
    active["object"][object_ref]=1.
    place_record=get!(() -> D("feature"=>String(packet["place"]),"samples"=>0,"last_us"=>nothing),
        channel["places"],String(packet["place"]))
    if new_frame;place_record["samples"]+=1;place_record["last_us"]=Int(now);end
    active["place"][configured_symbol_mb_bind!(state,"place",packet["place"],place_record)]=1.
    if packet["activity"]=="processing"
        action_record=get!(() -> D("activity"=>"processing","samples"=>0,"last_us"=>nothing),
            channel["actions"],"processing")
        if new_frame;action_record["samples"]+=1;action_record["last_us"]=Int(now);end
        active["action"][configured_symbol_mb_bind!(state,"action","processing",action_record)]=1.
    end
    # Only a sequence that the learner itself actually observed is eligible.
    # Lost onset/occlusion cannot be repaired by the teacher's private trace.
    for (key,relation) in get(get(map,"processing_mb",D()),"relations",D())
        relation["demonstrations"]>0 && relation["place"]==packet["place"] &&
            relation["output"]==packet["appearance"] || continue
        active["episode"][configured_symbol_mb_bind!(state,"episode",key,relation)]=1.
    end
    active
end

# Requested kind is only a runtime handle from the caller's own plan. It is
# linked through actual personal taste records. Optional declared starter
# knowledge can already contain six initial kind refs; this bridge adds no
# unseen catalogue entries. No all-MB scan occurs per tick.
function configured_symbol_mb_sync_food!(state,map;kind=nothing)
    configured_symbol_mb_enabled(state) || return nothing
    get(map,"actor",state["actor"])==state["actor"] || error("symbol taste memory owner")
    channel=state["symbol_mb_language"]
    for (key,experience) in get(map,"food_taste_experiences",D())
        own_kind=get(experience,"kind",nothing)
        own_kind isa Integer && !(own_kind isa Bool) && get(experience,"samples",0)>0 || continue
        kind===nothing || own_kind==kind || continue
        appearance=get(experience,"appearance",nothing)
        appearance isa AbstractString || continue
        ref,record=configured_symbol_mb_object!(state,appearance)
        key in record["taste_sources"] || push!(record["taste_sources"],String(key))
        channel["kind_refs"][Int(own_kind)]=ref
    end
    nothing
end

function configured_symbol_mb_word!(state,map,kind;group="home")
    kind isa Integer && !(kind isa Bool) || return nothing
    configured_symbol_mb_sync_food!(state,map;kind)
    channel=state["symbol_mb_language"]
    ref=get(channel["kind_refs"],Int(kind),nothing)
    ref===nothing && return nothing
    # Requested meetings retain unique proposal/group identities. Only a name
    # actually heard and still agreed by THIS owner may serve its home context.
    if isdefined(@__MODULE__,:configured_symbol_requested_runtime_word)
        requested_word=configured_symbol_requested_runtime_word(state,ref;group)
        requested_word===nothing || return requested_word
    end
    # 暫定固定の明示合意context優先。意味の支持量/Hや以前の別名は変更しない。
    # 合意を観測していない、再検討中、別集団の場合は従来の本人命名へ戻る。
    agreed_word=configured_symbol_agreement_word(state,ref;group)
    agreed_word===nothing || return agreed_word
    memory=channel["memory"]
    previously_named=symbol_target_named(memory,ref)
    word=symbol_name!(memory,ref)
    # Naming during candidate construction is not an actually spoken utterance.
    previously_named || configured_alphabet_record!(state,"symbol_named",get(map,"current_us",nothing);word,ref)
    word
end

function configured_symbol_mb_kind!(state,map,word;cache=nothing,use_source=nothing,use_us=nothing,use_peer=nothing)
    word isa AbstractString || return nothing
    cache!==nothing && haskey(cache,word) && return cache[word]
    configured_symbol_mb_sync_food!(state,map)
    channel=state["symbol_mb_language"];memory=channel["memory"]
    repair_decode=isdefined(@__MODULE__,:configured_symbol_repair_enabled) &&
        configured_symbol_repair_enabled(state) && use_source!==nothing && use_us!==nothing && use_peer!==nothing
    repair_id=repair_decode ? String(use_source)*":word:"*String(word) : nothing
    decoded=repair_decode ? get!(() -> D(),state["symbol_repair"],"packet_decodes") : nothing
    if repair_decode && haskey(decoded,repair_id)
        previous=decoded[repair_id]
        previous.peer==use_peer && previous.word==word || error("conflicting repair packet identity")
        cache===nothing || (cache[String(word)]=previous.kind)
        return previous.kind
    end
    repair_decode && (!symbol_expression_valid(word) || memory["pending"]!==nothing) && return nothing
    channel["interpretations"]+=1
    source="symbol-decode:$(state["actor"]):$(channel["interpretations"])"
    # One interpretation per packet word is cached by the packet adapter. A
    # refusal or a missing ingredient says nothing about semantic correctness.
    # One interpretation, also used by the repair adapter. Ordinary terms have
    # no pointed display: neither refusal nor absent stock is meaning feedback.
    decision=repair_decode ? configured_symbol_repair_listen!(state,
        (id=repair_id,speaker=String(use_peer),text=String(word),us=Int(use_us))) :
        symbol_begin!(memory,String(word),source)
    kind=nothing
    if decision!==nothing
        use_source===nothing || symbol_mark_used!(memory,decision.word,decision.ref;
            source=use_source,role="heard",now=use_us)
        matches=sort!([candidate for (candidate,ref) in channel["kind_refs"] if ref==decision.ref])
        # Several local runtime categories can share one appearance. Preserve
        # that ambiguity instead of arbitrarily selecting a catalogue entry.
        length(matches)==1 && (kind=only(matches))
        repair_decode || symbol_feedback!(memory,source,nothing)
    end
    if repair_decode
        configured_symbol_repair_compare!(state,repair_id,nothing;now=Int(use_us),comparable=false)
        decoded[repair_id]=(peer=String(use_peer),word=String(word),kind=kind)
    end
    cache===nothing || (cache[String(word)]=kind)
    kind
end

# 暫定整理設定: scene.symbol_unused_name_decay=true（本人MB記号ON時）。
# 実際の睡眠完了時だけ、1日最大1回、使わない呼び名を弱める。
# 対象MB/意味履歴を消さず想起から外す。将来は個体別保持・睡眠配分へ置換。
function configured_symbol_mb_sleep!(state,day,now;enabled=true)
    enabled isa Bool || error("invalid symbol name decay flag")
    enabled && state!==nothing && configured_symbol_mb_enabled(state) || return nothing
    result=symbol_sleep_forget!(state["symbol_mb_language"]["memory"],day)
    result.applied || return result
    configured_symbol_agreement_forget!(state,result.forgotten;now)
    configured_alphabet_record!(state,"sleep_name_review",now;day=Int(day),
        decayed=result.decayed,retained=result.retained,pending=result.pending,
        forgotten=collect(result.forgotten))
    result
end

function configured_symbol_mb_teacher_setup!(station,seed;word_profile=nothing)
    configured_symbol_mb_setup!(station,true;seed,word_profile)
    get!(() -> D("actor"=>station["actor"]),station,"symbol_teacher_map")
    get!(() -> 0,station,"symbol_teacher_sequence")
    nothing
end

function configured_symbol_mb_teacher_emit!(station,now)
    station["status"] in ("before","working","after","complete") || return nothing
    station["last_tick_us"]==now || return nothing
    actor=station["actor"];position=station["position"]
    # Boundary projection of the teacher's OWN currently displayed material.
    # No inventory enumeration, hidden recipe or recipient meaning is supplied.
    own_kind=station["foods"].inventory[station["internal_actor"]][station["lesson_index"]]
    facility_views=food_facility_visuals(station["facilities"])
    isempty(facility_views) && return nothing
    nearest=argmin([hypot(f.x-position[1],f.z-position[2]) for f in facility_views])
    own_packet=D("observer"=>actor,"peer"=>actor,"source"=>"ob:$now:$actor",
        "capture_us"=>Int(now),"appearance"=>RDLBody.FOOD_APPEARANCE[own_kind],
        "place"=>"visible_facility:"*String(facility_views[nearest].color),
        "activity"=>station["status"]=="working" ? "processing" : "not_processing")
    own_map=station["symbol_teacher_map"]
    processing_observe!(own_map,own_packet,now)
    active=configured_symbol_mb_observation!(station,own_map,own_packet,now)
    # 暫定固定の教示順。完成直後は、実際に観測された変化を一まとまりとして
    # 示す。その他は可視の物/場所/作業を順番に注視するジェスチャー相当。
    # role is public scaffolding, not a private target ref or a word dictionary.
    roles=[role for role in ("object","place","action","episode") if !isempty(active[role])]
    isempty(roles) && return nothing
    station["symbol_teacher_sequence"]+=1
    role=station["status"]=="after" && !isempty(active["episode"]) ?
        (station["phase_ticks"]==1 ? "episode" : "object") :
        roles[mod1(station["symbol_teacher_sequence"],length(roles))]
    ref=first(sort!(collect(keys(active[role]))))
    word=symbol_name!(station["symbol_mb_language"]["memory"],ref)
    station["alphabet_teacher"]["emitted"]+=1
    (id="symbol-teacher:$actor:$now",speaker=actor,text=word,us=Int(now),
        position=position,attention_role=role)
end

function configured_symbol_mb_teacher_observe!(state,map,packet,emission,w,actor,now)
    packet!==nothing && emission!==nothing || return false
    map===nothing && error("symbol teacher observation requires owner memory")
    packet["peer"]==emission.speaker && packet["capture_us"]==emission.us==now || return false
    w.hearing[actor] || return false
    position=w.positions[actor]
    strength=received_sound_strength(ALPHABET_LANGUAGE_RULES.volume,
        hypot(position[1]-emission.position[1],position[2]-emission.position[2]);
        reference_distance=ALPHABET_LANGUAGE_RULES.reference_distance)
    strength>=ALPHABET_LANGUAGE_RULES.word_strength || return false
    active=configured_symbol_mb_observation!(state,map,packet,now)
    local_active=get(active,emission.attention_role,Dict{String,Float64}())
    isempty(local_active) && return false
    channel=state["symbol_mb_language"];memory=channel["memory"]
    sample_key=emission.speaker*":"*emission.text*":"*emission.attention_role
    get(channel["teacher_samples"],sample_key,0)>=SYMBOL_MB_LANGUAGE_RULES.teacher_samples && return false
    source="teacher-meaning:"*emission.id
    haskey(memory["completed"],source) && return false
    haskey(memory["observations"],(:observation,emission.id)) && return false
    decision=symbol_begin!(memory,emission.text,source)
    if decision===nothing
        symbol_observe_expression!(memory,emission.id,emission.text,local_active)
    else
        # Comparable re-presentation, not successful trade or teacher truth.
        # feedback itself records this frame once; no duplicate observe call.
        symbol_feedback!(memory,source,local_active)
    end
    channel["teacher_samples"][sample_key]=get(channel["teacher_samples"],sample_key,0)+1
    configured_alphabet_record!(state,"learned_observation",now;source=emission.id,
        word=emission.text,domain=emission.attention_role,active=copy(local_active))
    true
end

function configured_symbol_mb_snapshot(state)
    channel=state["symbol_mb_language"];memory=channel["memory"]
    evidence=D();known=D();distributions=D()
    for word in sort!(collect(keys(memory["words"])))
        rows=symbol_distribution(memory,word)
        distributions[word]=rows
        evidence[word]=D(row.ref=>row.support for row in rows)
        isempty(rows) && continue
        strongest=first(sort!(copy(rows);by=row->(-row.probability,row.ref)))
        payload=memory["targets"][strongest.ref]
        known[word]=get(payload,"appearance",strongest.ref)
    end
    alphabet=state["alphabet_language"]
    snapshot=D("enabled"=>alphabet["enabled"],"word_profile"=>get(memory,"word_profile","hiragana"),
        "evidence"=>evidence,"known_words"=>known,
        "known_words_semantics"=>"best owner-local hypothesis, not confirmed shared meaning",
        "seen_count"=>length(memory["observations"]),"counters"=>copy(alphabet["counters"]),
        "records"=>deepcopy(alphabet["records"]),
        "symbol_mb"=>D("targets_by_domain"=>D(domain=>sort!([ref for (ref,kind) in channel["domains"] if kind==domain])
            for domain in ("object","place","action","episode")),
            "word_distributions"=>distributions,"kind_refs"=>copy(channel["kind_refs"]),
            "interpretations"=>channel["interpretations"],"memory"=>symbol_snapshot(memory)))
    agreements=configured_symbol_agreement_snapshot(state)
    agreements===nothing || (snapshot["symbol_mb"]["name_agreements"]=agreements)
    if any(==("modifier"),values(channel["domains"]))
        snapshot["symbol_mb"]["targets_by_domain"]["modifier"]=sort!([ref for (ref,domain) in channel["domains"] if domain=="modifier"])
    end
    starter=get(channel,"starter_vocabulary",nothing)
    starter===nothing || (snapshot["symbol_mb"]["starter_vocabulary"]=deepcopy(starter))
    snapshot
end

isdefined(@__MODULE__,:configured_symbol_agreement_setup!) || include("symbol_name_agreement.jl")
include("symbol_starter_vocabulary.jl")
