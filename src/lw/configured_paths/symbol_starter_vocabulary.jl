# 暫定固定: scene.symbol_starter_vocabulary=false（初期既定）。人と教官へ
# 六つの食品外見・呼び名・runtime食品参照を初期知識として一度だけ与える。
# 学習前提を緩める設定で、観測・実食・名称合意の成果とは数えない。
# 味、需要、レシピ、場所、相手の在庫を与えず、受信時にこの表を逆引きしない。
# 将来は共同注意・教示で獲得する知識へ置換。初期化後の名前は通常のMB関係で、
# H・別名・睡眠整理に従い、日次setupや復元、OFF→ONで再注入しない。
const SYMBOL_STARTER_VOCABULARY_RULES=(version="food-six-v1",support=2.)
# Support is a provisional initial association strength, not two observed events.
# Both forms obey their existing profile; English-style entries are model names.
const SYMBOL_STARTER_VOCABULARY=(
    (kind=RDLBody.FRUIT_FOOD,appearance="red_round_fruit",hiragana="くだもの",english="frut"),
    (kind=RDLBody.RAW_ACORN,appearance="brown_capped_ovoid",hiragana="どんぐり",english="akorun"),
    (kind=RDLBody.ACORN_MEAL,appearance="brown_meal",hiragana="こな",english="mel"),
    (kind=RDLBody.FISH_FOOD,appearance="silver_fish",hiragana="なまうお",english="fish"),
    (kind=RDLBody.COOKED_FISH,appearance="roasted_fish",hiragana="やきうお",english="rosh"),
    (kind=RDLBody.SALTED_FISH,appearance="salt_grilled_fish",hiragana="しおやき",english="salifish"))

function configured_symbol_starter_setup!(state,enabled;now=nothing)
    (enabled===nothing || enabled isa Bool) || error("symbol starter vocabulary flag must be Bool or nothing")
    channel=get(state,"symbol_mb_language",nothing)
    starter=channel===nothing ? nothing : get(channel,"starter_vocabulary",nothing)
    # Omitted input preserves restored settings; OFF removes no acquired knowledge.
    enabled===nothing && return nothing
    if !enabled
        starter===nothing || (starter["enabled"]=false)
        return nothing
    end
    configured_symbol_mb_enabled(state) || error("symbol starter vocabulary requires owner MB language")
    if starter!==nothing && starter["applied"]
        starter["enabled"]=true
        return nothing
    end
    memory=channel["memory"];profile=memory["word_profile"]
    for entry in SYMBOL_STARTER_VOCABULARY
        RDLBody.FOOD_APPEARANCE[entry.kind]==entry.appearance || error("starter food appearance changed")
        word=profile=="hiragana" ? entry.hiragana : entry.english
        symbol_valid_word(word) || error("invalid starter word: $word")
    end
    starter=D("enabled"=>true,"applied"=>false,"version"=>SYMBOL_STARTER_VOCABULARY_RULES.version,
        "profile"=>profile,"records"=>Any[])
    channel["starter_vocabulary"]=starter
    for entry in SYMBOL_STARTER_VOCABULARY
        word=profile=="hiragana" ? entry.hiragana : entry.english
        ref,object_record=configured_symbol_mb_object!(state,entry.appearance)
        # Explicit initial recognition shortcut for these six objects only.
        # The ordinary taste bridge may add other known kinds later.
        channel["kind_refs"][entry.kind]=ref
        link=symbol_link!(symbol_node!(memory,word),ref)
        link["support"]+=SYMBOL_STARTER_VOCABULARY_RULES.support
        link["active"]=true
        # No observed samples, actual-use marker, outcome reward or H reset.
        record=D("word"=>word,"ref"=>ref,"kind"=>entry.kind,"appearance"=>entry.appearance,
            "support"=>SYMBOL_STARTER_VOCABULARY_RULES.support,"origin"=>"configured_initial_knowledge")
        push!(starter["records"],record)
        symbol_record!(memory,"configured_starter_name";word,ref,
            support=SYMBOL_STARTER_VOCABULARY_RULES.support,version=starter["version"],us=now)
        configured_alphabet_record!(state,"configured_starter_name",now;word,ref,version=starter["version"])
    end
    starter["applied"]=true
    nothing
end
