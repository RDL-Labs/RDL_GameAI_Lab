# 暫定固定: scene.alphabet_trade_language=false (既定)。研修中の教官が
# 実際に提示中の食品をscene.symbol_word_profile（既定hiragana）の語形で呼ぶ。
# hiragana=最大4拍、english=最大4音節の英語風造語。既存語は切替後も保持。
# 語形はsymbol_word_forms.jlの暫定固定。役割・注視・提示機会は既存研修設定。
# 通常の学習は可視appearanceと聞こえた文字の共起を保持。別途明示ONの
# symbol_starter_vocabularyは六語の初期知識だけを与える設定経路。
# 将来は自由な命名、提示/質問、通常の共同注意・意味修復へ置換する。
using Random
isdefined(@__MODULE__,:received_sound_strength) || include("../../perception/sound_level.jl")
# Existing local TRADE_OBSERVATION's provisional >=2 samples / >=0.7 share.
# Keep the normal LW implementation independent of experiments/ includes.
# Teaching keeps 2 real frames per appearance; records retain 128 recent events.
# Acoustic units: volume 1, reference distance 4 world units, strength >=0.15.
# These are experimental recognition/teaching settings, not measured physiology.
const ALPHABET_LANGUAGE_RULES=(minimum_samples=2.,minimum_share=.7,records=128,
    teacher_samples_per_appearance=2,volume=1.,reference_distance=4.,word_strength=.15)
include("symbol_mb_language.jl")
include("social_vocabulary_training.jl")

configured_alphabet_enabled(state)=get(get(state,"alphabet_language",D()),"enabled",false)
function configured_alphabet_setup!(state,enabled;symbol_mb=false,seed=1,word_profile=nothing)
    enabled isa Bool || error("alphabet language flag must be Bool")
    symbol_mb isa Bool && (!symbol_mb || enabled) || error("symbol MB language requires alphabet language")
    saved_symbol_profile=get(get(state,"alphabet_language",D()),"word_profile",
        get(get(get(state,"symbol_mb_language",D()),"memory",D()),"word_profile","hiragana"))
    symbol_profile=configured_symbol_word_profile(word_profile===nothing ? saved_symbol_profile : word_profile)
    if enabled
        alphabet_memory=get!(() -> D("enabled"=>true,"evidence"=>D(),"seen"=>Set{String}(),
            "teacher_samples"=>D(),"counters"=>D(),"records"=>Any[]),state,"alphabet_language")
        alphabet_memory["enabled"]=true
        alphabet_memory["word_profile"]=symbol_profile
    elseif haskey(state,"alphabet_language")
        state["alphabet_language"]["enabled"]=false
    end
    configured_symbol_mb_setup!(state,symbol_mb;seed,word_profile=symbol_profile)
    nothing
end

# 暫定固定: scene.symbol_word_profile selects only the author-defined naming form.
# Omitted selection preserves restored settings (old states default to hiragana).
# Apply the profile without copying vocabulary or RNG; the separately declared
# starter option adds initial priors once to each owner's independent memory.
# Future phonotactic preferences may be learned locally instead of scene-specified.
function configured_alphabet_population_setup!(states,teacher,ids,seed;enabled,symbol_mb,word_profile=nothing,
        starter_vocabulary=nothing,unseeded_actors=())
    enabled isa Bool || error("alphabet language flag must be Bool")
    symbol_mb isa Bool && (!symbol_mb || enabled) || error("symbol MB language requires alphabet language")
    (starter_vocabulary===nothing || starter_vocabulary isa Bool) || error("invalid symbol starter vocabulary flag")
    starter_vocabulary===true && !symbol_mb && error("symbol starter vocabulary requires owner MB language")
    # 暫定固定: scene.symbol_unseeded_actors=[]。加入者の初期語彙注入だけを
    # 除外する実験設定。取得済み語彙は消さず、以後の観察/使用も制限しない。
    # 将来は教示・共同注意からの初期知識獲得へ置換する。
    all(actor->actor in ids,unseeded_actors) || error("unknown unseeded actor")
    length(unique(unseeded_actors))==length(unseeded_actors) || error("duplicate unseeded actor")
    symbol_profile=word_profile===nothing ? nothing : configured_symbol_word_profile(word_profile)
    if states!==nothing
        for actor in ids
            configured_alphabet_setup!(states[actor],enabled;symbol_mb,seed,word_profile=symbol_profile)
            configured_symbol_starter_setup!(states[actor],actor in unseeded_actors ? false : starter_vocabulary)
        end
    end
    enabled && configured_alphabet_teacher_setup!(teacher,seed;symbol_mb,word_profile=symbol_profile)
    teacher===nothing || configured_symbol_starter_setup!(teacher,starter_vocabulary)
    nothing
end
function configured_alphabet_record!(state,event,now;kwargs...)
    configured_alphabet_enabled(state) || return
    memory=state["alphabet_language"];counts=memory["counters"]
    counts[event]=get(counts,event,0)+1
    push!(memory["records"],D("event"=>event,"us"=>now,(string(k)=>v for (k,v) in kwargs)...))
    length(memory["records"])>ALPHABET_LANGUAGE_RULES.records && popfirst!(memory["records"])
    nothing
end
function configured_alphabet_prediction(state,word)
    configured_alphabet_enabled(state) || return nothing
    evidence=get(state["alphabet_language"]["evidence"],word,D())
    isempty(evidence) && return nothing
    ordered=sort!(collect(pairs(evidence));by=p->(-p.second,p.first))
    samples=sum(values(evidence));share=first(ordered).second/samples
    samples>=ALPHABET_LANGUAGE_RULES.minimum_samples && share>=ALPHABET_LANGUAGE_RULES.minimum_share || return nothing
    (appearance=String(first(ordered).first),samples=Float64(samples),share=Float64(share))
end
function configured_alphabet_learn!(state,id,word,appearance,now)
    configured_alphabet_enabled(state) || return false
    configured_symbol_mb_enabled(state) && error("symbol MB mode requires owner-local observation activations")
    symbol_valid_word(word) || return false
    memory=state["alphabet_language"]
    id in memory["seen"] && return false
    push!(memory["seen"],String(id))
    evidence=get!(() -> D(),memory["evidence"],String(word))
    evidence[appearance]=get(evidence,appearance,0.)+1.
    configured_alphabet_record!(state,"learned_observation",now;word=String(word),appearance=String(appearance),source=id)
    true
end
function configured_alphabet_word(state,map,kind)
    configured_alphabet_enabled(state) || return nothing
    configured_symbol_mb_enabled(state) && return configured_symbol_mb_word!(state,map,kind)
    kind isa Integer && 1<=kind<=length(RDLBody.FOOD_APPEARANCE) || return nothing
    appearance=RDLBody.FOOD_APPEARANCE[kind]
    matches=Any[]
    for word in keys(state["alphabet_language"]["evidence"])
        prediction=configured_alphabet_prediction(state,word)
        prediction!==nothing && prediction.appearance==appearance &&
            push!(matches,(word=word,share=prediction.share,samples=prediction.samples))
    end
    isempty(matches) ? nothing : first(sort!(matches;by=p->(-p.share,-p.samples,p.word))).word
end
function configured_alphabet_kind(state,map,word;cache=nothing,use_source=nothing,use_us=nothing,use_peer=nothing)
    configured_symbol_mb_enabled(state) && return configured_symbol_mb_kind!(state,map,word;cache,use_source,use_us,use_peer)
    word isa AbstractString || return nothing
    prediction=configured_alphabet_prediction(state,word)
    prediction===nothing && return nothing
    # Registry lookup decodes a privately learned visual category into a runtime
    # handle; it does not enumerate desires or supply a meaning for unseen words.
    findfirst(==(prediction.appearance),RDLBody.FOOD_APPEARANCE)
end
function configured_alphabet_snapshot(state)
    haskey(state,"alphabet_language") || return nothing
    configured_symbol_mb_enabled(state) && return configured_symbol_mb_snapshot(state)
    memory=state["alphabet_language"]
    known=D()
    for word in keys(memory["evidence"])
        prediction=configured_alphabet_prediction(state,word)
        prediction===nothing || (known[word]=prediction.appearance)
    end
    D("enabled"=>memory["enabled"],"word_profile"=>get(memory,"word_profile","hiragana"),
        "evidence"=>deepcopy(memory["evidence"]),
        "known_words"=>known,"seen_count"=>length(memory["seen"]),
        "counters"=>copy(memory["counters"]),"records"=>deepcopy(memory["records"]))
end

function configured_alphabet_teacher_setup!(station,seed;symbol_mb=false,word_profile=nothing)
    symbol_mb isa Bool || error("symbol MB language flag must be Bool")
    saved_symbol_profile=get(get(station,"alphabet_teacher",D()),"word_profile",
        get(get(get(station,"symbol_mb_language",D()),"memory",D()),"word_profile","hiragana"))
    symbol_profile=configured_symbol_word_profile(word_profile===nothing ? saved_symbol_profile : word_profile)
    teacher_memory=get!(() -> D("production"=>D(),"rng"=>Random.Xoshiro(seed),"emitted"=>0),station,"alphabet_teacher")
    teacher_memory["word_profile"]=symbol_profile
    if symbol_mb
        configured_symbol_mb_teacher_setup!(station,seed;word_profile=symbol_profile)
    else
        configured_symbol_mb_setup!(station,false;seed,word_profile=symbol_profile)
    end
    nothing
end
function configured_alphabet_teacher_emit!(station,now)
    configured_symbol_mb_enabled(station) && return configured_symbol_mb_teacher_emit!(station,now)
    station["status"] in ("before","working","after","complete") || return nothing
    station["last_tick_us"]==now || return nothing
    memory=station["alphabet_teacher"]
    kind=station["foods"].inventory[station["internal_actor"]][station["lesson_index"]]
    appearance=RDLBody.FOOD_APPEARANCE[kind] # speaker's own currently held object
    word=get!(memory["production"],appearance) do
        configured_symbol_new_word(memory["rng"],candidate -> candidate in values(memory["production"]);
            profile=get(memory,"word_profile","hiragana"))
    end
    memory["emitted"]+=1
    # No kind/appearance/recipe hidden in the acoustic packet.
    (id="alphabet-teacher:$(station["actor"]):$now",speaker=station["actor"],
        text=word,us=Int(now),position=station["position"])
end
function configured_alphabet_teacher_observe!(state,packet,emission,w,actor,now;map=nothing)
    configured_alphabet_enabled(state) && packet!==nothing && emission!==nothing || return false
    configured_symbol_mb_enabled(state) &&
        return configured_symbol_mb_teacher_observe!(state,map,packet,emission,w,actor,now)
    packet["peer"]==emission.speaker && packet["capture_us"]==emission.us==now || return false
    w.hearing[actor] || return false
    position=w.positions[actor]
    strength=received_sound_strength(ALPHABET_LANGUAGE_RULES.volume,
        hypot(position[1]-emission.position[1],position[2]-emission.position[2]);
        reference_distance=ALPHABET_LANGUAGE_RULES.reference_distance)
    strength>=ALPHABET_LANGUAGE_RULES.word_strength || return false
    appearance=packet["appearance"];memory=state["alphabet_language"]
    # The lesson already holds the same object across adjacent frames. Keep two
    # observed samples, not a growing per-tick history throughout the work.
    get(memory["teacher_samples"],appearance,0)>=ALPHABET_LANGUAGE_RULES.teacher_samples_per_appearance && return false
    configured_alphabet_learn!(state,emission.id,emission.text,appearance,now) || return false
    memory["teacher_samples"][appearance]=get(memory["teacher_samples"],appearance,0)+1
    true
end
