# 暫定固定: scene.symbol_diary=false / symbol_diary_naming=false (既定OFF)。
# 日末に本人の保存済み語使用・最終実食・行動結果の代表記憶だけを読む。
# 各(action,outcome)の最新一例と対象ごとの最新言及を選ぶのは固定の出力規則で、
# 自律的な想起・執筆・一般動詞の獲得ではない。外界/他者の私的状態は読まない。
# 命名ON時だけ、既存の特定経験payloadへ記号参照を置き、既存symbol_name!を使う。
# この参照は元のgeneral記憶窓から消えた後もpayloadを保持する。保持範囲は拡がるが、
# 内容・報酬・H・試行は更新しない。実際に書いた表現はwritten使用として睡眠保持へ接続。
# 日末一回の執筆は引き続き暫定固定。日記の使用記録を次の日記の経験へ再投入しない。
# can_write=falseは認知停止を表し、記憶収集/登録/命名を全て省く。
# 将来は本人の想起要求・保持容量・表現選択へ置換。通常の睡眠完了処理とは別の境界。

function configured_symbol_diary_setup!(state,enabled;name_missing=false)
    enabled isa Bool && name_missing isa Bool || error("invalid symbol diary flags")
    !name_missing || enabled || error("symbol diary naming requires diary")
    channel=get(state,"symbol_mb_language",nothing)
    runtime=channel===nothing ? nothing : get(channel,"diary_runtime",nothing)
    if !enabled
        runtime===nothing || (runtime["enabled"]=false)
        return nothing # An OFF fresh run acquires no diary state.
    end
    configured_symbol_mb_enabled(state) || error("symbol diary requires owner symbol MB")
    state["actor"]==channel["memory"]["owner"] || error("symbol diary memory owner mismatch")
    runtime=get!(() -> D("enabled"=>true,"name_missing"=>name_missing,"last_day"=>nothing,
        "latest"=>nothing,"counts"=>D("days"=>0,"written"=>0,"incapacitated"=>0,
            "new_names"=>0,"entries"=>0,"duplicates"=>0,"registered_episode_targets"=>0)),
        channel,"diary_runtime")
    runtime["enabled"]=true;runtime["name_missing"]=name_missing
    nothing
end

configured_symbol_diary_time_in(us,start_us,end_us;execution=false)=
    us isa Integer && !(us isa Bool) &&
    (execution ? start_us<us<=end_us : start_us<=us<end_us)

# Flatten NamedTuples too, keeping the public snapshot ordinary JSON data.
function configured_symbol_diary_json(value)
    if value isa AbstractDict || value isa NamedTuple
        return D(String(key)=>configured_symbol_diary_json(entry) for (key,entry) in pairs(value))
    elseif value isa AbstractVector || value isa Tuple
        return Any[configured_symbol_diary_json(entry) for entry in value]
    end
    value
end

function configured_symbol_diary_materials(state,map,general,start_us,end_us;bind_missing=false)
    owner=String(state["actor"]);channel=state["symbol_mb_language"];memory=channel["memory"]
    owner==memory["owner"]==map["actor"] || error("symbol diary material owner mismatch")
    materials=NamedTuple[];source_counts=D("language_use"=>0,"latest_taste"=>0,"general_episode"=>0)
    grouped_uses=Dict{Tuple{Int,String,String},Vector{Any}}()
    # Capture these receipts before naming can append to the bounded symbol ring.
    for receipt in memory["records"]
        get(receipt,"event",nothing) in ("name_used","expression_used") || continue
        # Writing retains words, but is not another outside event to narrate.
        # In particular yesterday's end_us lies in today's language-use window.
        get(receipt,"role",nothing)=="written" && continue
        us=get(receipt,"us",nothing)
        configured_symbol_diary_time_in(us,start_us,end_us) || continue
        source=String(receipt["source"]);isempty(source) && error("symbol diary use source missing")
        role=String(receipt["role"])
        role in ("spoken","heard") || error("symbol diary invalid use role")
        push!(get!(() -> Any[],grouped_uses,(Int(us),source,role)),receipt)
    end
    for use_key in sort!(collect(keys(grouped_uses)))
        receipts=grouped_uses[use_key]
        compounds=filter(receipt->receipt["event"]=="expression_used",receipts)
        components=Set(String(component.ref) for receipt in compounds for component in receipt["components"])
        refs=String[String(receipt["ref"]) for receipt in compounds]
        append!(refs,String[String(receipt["ref"]) for receipt in receipts if
            receipt["event"]=="name_used" && !(String(receipt["ref"]) in components)])
        isempty(refs) && continue
        push!(materials,(owner=owner,source=use_key[2]*":"*use_key[3],us=use_key[1],
            refs=refs,source_kind="language_use"))
        source_counts["language_use"]+=1
    end

    # Collect and validate all current-day sources before any target registration.
    tastes=NamedTuple[]
    for (taste_key,taste) in get(map,"food_taste_experiences",D())
        us=get(taste,"last_us",nothing)
        get(taste,"samples",0)>0 && configured_symbol_diary_time_in(us,start_us,end_us) || continue
        push!(tastes,(key=String(taste_key),memory=taste,us=Int(us)))
    end
    sort!(tastes;by=taste->(taste.us,taste.key))
    episode_sources=Dict{String,Any}();duplicate_sources=0
    for collection in ("retained","history"),episode in get(general,collection,Any[])
        get(episode,"actor",nothing)==owner || error("symbol diary general owner mismatch")
        configured_symbol_diary_time_in(get(episode,"executed_us",nothing),start_us,end_us;execution=true) || continue
        source=String(episode["id"]);isempty(source) && error("symbol diary general source missing")
        if haskey(episode_sources,source)
            duplicate_sources+=1
            continue # Keep the first original payload; retained precedes history.
        end
        episode_sources[source]=episode
    end
    representatives=Dict{Tuple{String,String},Any}()
    for episode in values(episode_sources)
        episode_key=(String(episode["action"]),String(episode["outcome"]))
        previous_episode=get(representatives,episode_key,nothing)
        if previous_episode===nothing ||
            (episode["executed_us"],String(episode["id"]))>
            (previous_episode["executed_us"],String(previous_episode["id"]))
            representatives[episode_key]=episode
        end
    end
    representative_omissions=length(episode_sources)-length(representatives)
    registered_episode_targets=0
    for episode in sort!(collect(values(representatives));by=episode->(episode["executed_us"],episode["id"]))
        source=String(episode["id"])
        key="diary-runtime:"*source
        ref=configured_symbol_mb_ref(state,"episode",key)
        if bind_missing && !haskey(memory["targets"],ref)
            configured_symbol_mb_bind!(state,"episode",key,episode)
            registered_episode_targets+=1
        end
        # An existing binding is intentionally preserved, including after restore.
        # With naming OFF, an unbound ref remains an explicit expression omission.
        push!(materials,(owner=owner,source=source,us=Int(episode["executed_us"]),
            refs=String[ref],source_kind="general_episode"))
        source_counts["general_episode"]+=1
    end

    for taste in tastes
        refs=sort!(String[String(ref) for (ref,payload) in memory["targets"] if
            payload isa AbstractDict && taste.key in get(payload,"taste_sources",String[])])
        if isempty(refs) && bind_missing
            own_kind=get(taste.memory,"kind",nothing)
            # Existing owner-taste bridge only; no food catalogue/world lookup.
            if own_kind isa Integer && !(own_kind isa Bool)
                configured_symbol_mb_sync_food!(state,map;kind=own_kind)
                refs=sort!(String[String(ref) for (ref,payload) in memory["targets"] if
                    payload isa AbstractDict && taste.key in get(payload,"taste_sources",String[])])
            end
        end
        isempty(refs) && push!(refs,"unlinked-own-taste:"*taste.key)
        push!(materials,(owner=owner,source="own-taste:"*taste.key,us=taste.us,
            refs=refs,source_kind="latest_taste"))
        source_counts["latest_taste"]+=1
    end

    # Fixed compact readout: a target occurs only at its latest retained mention.
    # Separate events remain source annotations; this creates no causal grammar.
    sort!(materials;by=entry->(entry.us,entry.source,entry.source_kind))
    latest_ref=Dict{String,Int}();duplicate_refs=0
    for (index,entry) in enumerate(materials),ref in entry.refs
        haskey(latest_ref,ref) && (duplicate_refs+=1)
        latest_ref[ref]=index
    end
    experiences=NamedTuple[]
    for (index,entry) in enumerate(materials)
        refs=unique(String[ref for ref in entry.refs if latest_ref[ref]==index])
        isempty(refs) && continue
        push!(experiences,(owner=entry.owner,source=entry.source,us=entry.us,refs=refs))
    end
    (experiences=experiences,source_counts=source_counts,duplicate_sources=duplicate_sources,
        duplicate_refs=duplicate_refs,representative_omissions=representative_omissions,
        registered_episode_targets=registered_episode_targets,material_entries=length(materials))
end

function configured_symbol_diary_finish!(state,map,general,day,day_us;can_write=true)
    channel=get(state,"symbol_mb_language",nothing)
    runtime=channel===nothing ? nothing : get(channel,"diary_runtime",nothing)
    runtime!==nothing && runtime["enabled"] || return nothing
    day isa Integer && !(day isa Bool) && day>0 || error("invalid symbol diary day")
    day_us isa Integer && !(day_us isa Bool) && day_us>0 || error("invalid symbol diary day duration")
    can_write isa Bool || error("invalid symbol diary cognition gate")
    previous_day=runtime["last_day"]
    previous_day===nothing || day>=previous_day || error("symbol diary day rewind")
    previous_day==day && return deepcopy(runtime["latest"])
    configured_symbol_mb_enabled(state) || error("symbol diary requires owner symbol MB")
    owner=String(state["actor"])
    owner==channel["memory"]["owner"] || error("symbol diary memory owner mismatch")
    started_ns=time_ns();gc_before=Base.gc_num()
    start_us=(Int(day)-1)*Int(day_us);end_us=Int(day)*Int(day_us)
    naming_enabled=runtime["name_missing"]
    metrics=D("source_counts"=>D("language_use"=>0,"latest_taste"=>0,"general_episode"=>0),
        "duplicate_sources"=>0,"duplicate_refs"=>0,"duplicates"=>0,"representative_omissions"=>0,
        "material_entries"=>0,"registered_episode_targets"=>0,"new_names"=>0,"active_words"=>0)
    diary_row=if !can_write
        # No source reads or lexical computation while cognition is stopped.
        D("owner"=>owner,"start_us"=>start_us,"end_us"=>end_us,"text"=>"",
            "entries"=>Any[],"available_vocabulary"=>String[],"created_names"=>Any[],
            "naming_enabled"=>naming_enabled,"naming_applied"=>false,"learning_applied"=>false,
            "vocabulary_use_applied"=>false,"vocabulary_use_counts"=>D("expressions"=>0,"word_links"=>0),
            "experience_learning_applied"=>false,"readout_rule"=>"owner-retained-diary-runtime-v1")
    else
        material=configured_symbol_diary_materials(state,map,general,start_us,end_us;bind_missing=naming_enabled)
        # 暫定固定: scene.symbol_diary_combinations=false by default. Only ON
        # supplies declared action/stage composition for this owner's retained
        # references; this is initial teaching, not acquired general grammar.
        configured_symbol_diary_combinations_sync!(state,
            String[ref for experience in material.experiences for ref in experience.refs])
        # All source filters already chose their correct interval. Execution
        # receipts at the day's endpoint are valid without importing old uses.
        diary=SymbolDiary.diary_write!(state,material.experiences;start_us,end_us,
            name_missing=naming_enabled,end_inclusive=true)
        for key in ("source_counts","duplicate_sources","duplicate_refs","representative_omissions",
            "registered_episode_targets","material_entries")
            metrics[key]=getproperty(material,Symbol(key))
        end
        metrics["duplicates"]=material.duplicate_sources+material.duplicate_refs
        metrics["new_names"]=length(diary.created_names)
        metrics["active_words"]=length(diary.available_vocabulary)
        configured_symbol_diary_json(diary)
    end
    diary_row["day"]=Int(day);diary_row["status"]=can_write ? "written" : "incapacitated"
    diary_row["scope"]="retained_owner_language_uses_latest_tastes_and_action_outcome_examples"
    diary_row["selection_rule"]="latest_per_action_outcome_then_latest_per_target"
    diary_row["metrics"]=metrics
    counters=runtime["counts"]
    counters["days"]+=1;counters[diary_row["status"]]+=1
    counters["new_names"]+=metrics["new_names"];counters["entries"]+=length(diary_row["entries"])
    counters["duplicates"]+=metrics["duplicates"]
    counters["registered_episode_targets"]+=metrics["registered_episode_targets"]
    runtime["last_day"]=Int(day);runtime["latest"]=deepcopy(diary_row)
    gc_difference=Base.GC_Diff(Base.gc_num(),gc_before)
    metrics["seconds"]=(time_ns()-started_ns)/1e9
    metrics["bytes"]=gc_difference.allocd;metrics["gc_seconds"]=gc_difference.total_time/1e9
    for key in ("seconds","bytes","gc_seconds")
        runtime["latest"]["metrics"][key]=metrics[key]
    end
    diary_row
end

function configured_symbol_diary_snapshot(state)
    channel=get(state,"symbol_mb_language",nothing)
    runtime=channel===nothing ? nothing : get(channel,"diary_runtime",nothing)
    runtime!==nothing && runtime["enabled"] || return nothing
    deepcopy(runtime["latest"])
end
