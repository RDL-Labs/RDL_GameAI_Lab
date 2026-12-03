# 暫定固定: diary_compose!(...; name_missing=false) から呼ぶ。
# 既定OFF。日記材料として与えた本人MBに呼び名がなければ既存symbol_name!で
# 語形を作る。対象/経験/関係そのものを生成・補完せず、成功・報酬・Hを更新しない。
# 新しい語と対象の初期支持は既存命名規則の値。命名RNGは消費するが、日記を
# heard/spoken の経験として再学習しない。由来は本人channelのdiary_naming.originsへ。
# 通常LWはscene.symbol_diary_naming=falseが既定。明示ONの日末記憶表現だけで使う。
# 将来は想起・表現の要求からの命名判断へ置換する。
# Included inside SymbolDiary; LW is the loaded owner API.

function configured_diary_active_pairs(memory)
    Set((String(word),String(ref)) for (word,node) in memory["words"]
        for (ref,link) in node["links"] if LW.symbol_link_active(link))
end

function configured_diary_name_missing!(state, initial_diary; group)
    channel=state["symbol_mb_language"];memory=channel["memory"]
    state["actor"]==initial_diary.owner==memory["owner"] || error("diary naming owner mismatch")
    created_names=Any[]
    for entry in initial_diary.entries, omission in entry.unexpressed
        ref=omission.ref
        haskey(memory["targets"],ref) || continue # not a licence to create an unknown MB
        diary_known_expression(state,ref;group)===nothing || continue
        previous_pairs=configured_diary_active_pairs(memory)
        # Reuses existing atomic meanings and known composition. If one
        # constituent lacks a name, that constituent is named, not redefined.
        LW.symbol_name!(memory,ref)
        new_pairs=setdiff(configured_diary_active_pairs(memory),previous_pairs)
        naming_state=get!(() -> LW.D("origins"=>Dict{Tuple{String,String},Any}()),channel,"diary_naming")
        for (word,named_ref) in sort!(collect(new_pairs))
            origin=(word=word,ref=named_ref,origin="diary_self_named",source=entry.source,
                recalled_ref=ref,experience_us=entry.us,named_us=initial_diary.end_us)
            # Preserve the first provenance even if a forgotten spelling is
            # later coined again. A new naming receipt is still returned below.
            get!(naming_state["origins"],(word,named_ref),origin)
            push!(created_names,origin)
        end
    end
    created_names
end
