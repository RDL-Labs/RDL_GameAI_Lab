# 暫定固定。通常LWのsocial_vocabulary_runtimeからも使用。setup!(..., false)が既定。
# 教官の5日教材・共同注視・ジェスチャーの意味分類は作者設定。見えた動作を
# 本人の通信経験MBへ射影し、聞いた語との関係だけを共通symbol学習へ渡す。
# 言語から正解roleを逆引きしない。拠点名は本人のplace_mbに結びつける。
# 将来は通常の実演・共同注意・本人の目的/経験による分類へ置換する。
# 教示記録はstate.social_vocabulary_training、語の支持/H/使用はsymbol memory。
# 本アダプターは教材・食料を生成せず、受諾や物の受渡しも強制しない。
const SOCIAL_VOCABULARY_TRAINING_RULES=(days=5,day_us=86_400_000_000,
    rounds=2,lesson_step_us=1_000_000,records=SYMBOL_RELATION_RULES.records)
const SOCIAL_VOCABULARY_TRAINING_TERMS=(
    (concept="camp",motion=:point_place,text="ひだまり"),
    (concept="request",motion=:reach,text="ほしい"),
    (concept="offer",motion=:show,text="わたせる"),
    (concept="exchange",motion=:alternate,text="かわり"),
    (concept="accept",motion=:nod,text="いい"),
    (concept="decline",motion=:shake,text="いや"),
    (concept="wait",motion=:palm,text="まつ"))
const SOCIAL_VOCABULARY_TRAINING_DAYS=(
    ("camp",),("request","offer"),("exchange","accept"),("decline","wait"))

function configured_social_training_settings(days,start_us,day_us)
    days isa Integer && !(days isa Bool) && days>0 || error("positive training days required")
    start_us isa Integer && !(start_us isa Bool) && start_us>=0 || error("invalid training start")
    day_us isa Integer && !(day_us isa Bool) && day_us>0 || error("invalid training day length")
    # Calendar arithmetic must not silently wrap on restore or custom input.
    Base.checked_add(start_us,Base.checked_mul(days,day_us))
end

function configured_social_training_setup!(state,enabled=false;
        days=SOCIAL_VOCABULARY_TRAINING_RULES.days,start_us=0,
        day_us=SOCIAL_VOCABULARY_TRAINING_RULES.day_us)
    enabled isa Bool || error("social training flag must be Bool")
    if !enabled
        haskey(state,"social_vocabulary_training") && (state["social_vocabulary_training"]["enabled"]=false)
        return nothing
    end
    configured_symbol_mb_enabled(state) || error("social training requires owner symbol MB")
    finish_us=configured_social_training_settings(days,start_us,day_us)
    training=get!(() -> D("enabled"=>true,"refs"=>D(),"seen"=>D(),"records"=>Any[]),
        state,"social_vocabulary_training")
    training["enabled"]=true;training["days"]=Int(days)
    training["start_us"]=Int(start_us);training["day_us"]=Int(day_us);training["finish_us"]=Int(finish_us)
    nothing # Re-enabling/reloading never injects words or resets evidence/RNG.
end

configured_social_training_enabled(state)=configured_symbol_mb_enabled(state) &&
    get(get(state,"social_vocabulary_training",D()),"enabled",false)
configured_social_training_ref(state,concept)=
    get(get(get(state,"social_vocabulary_training",D()),"refs",D()),String(concept),nothing)

# Calendar of teaching opportunities, NOT a table supplied to the listener.
# Days >=5 review all topics. Truncating to 3 days actually removes day4/5 lessons.
function configured_social_training_schedule(;days=SOCIAL_VOCABULARY_TRAINING_RULES.days,
        camp_name="ひだまり",terms=SOCIAL_VOCABULARY_TRAINING_TERMS,
        start_us=0,day_us=SOCIAL_VOCABULARY_TRAINING_RULES.day_us,
        rounds=SOCIAL_VOCABULARY_TRAINING_RULES.rounds)
    configured_social_training_settings(days,start_us,day_us)
    rounds isa Integer && !(rounds isa Bool) && rounds>0 || error("positive lesson rounds required")
    symbol_valid_word(camp_name) || error("invalid camp name")
    Set(row.concept for row in terms)==Set(row.concept for row in SOCIAL_VOCABULARY_TRAINING_TERMS) &&
        length(terms)==length(SOCIAL_VOCABULARY_TRAINING_TERMS) || error("invalid training topics")
    all(row->symbol_valid_word(row.text),terms) || error("invalid training word")
    lessons=NamedTuple[]
    for day in 1:days
        topics=day<=length(SOCIAL_VOCABULARY_TRAINING_DAYS) ?
            SOCIAL_VOCABULARY_TRAINING_DAYS[day] : Tuple(row.concept for row in terms)
        slot=0
        for round in 1:rounds,concept in topics
            slot+=1;term=only(filter(row->row.concept==concept,terms))
            offset=Base.checked_mul(slot,SOCIAL_VOCABULARY_TRAINING_RULES.lesson_step_us)
            offset<day_us || error("lessons exceed the configured day")
            push!(lessons,(day=day,concept=String(concept),text=concept=="camp" ? String(camp_name) : String(term.text),
                motion=term.motion,round=round,us=start_us+(day-1)*day_us+offset))
        end
    end
    lessons
end

function configured_social_training_record!(state,event,now;kwargs...)
    records=state["social_vocabulary_training"]["records"]
    push!(records,D("event"=>event,"us"=>now,(String(k)=>v for (k,v) in kwargs)...))
    length(records)>SOCIAL_VOCABULARY_TRAINING_RULES.records && popfirst!(records)
    nothing
end

function configured_social_training_audible(state,w,event;attending=true)
    attending || return false
    actor=state["actor"]
    haskey(w.positions,actor) && haskey(w.positions,event.speaker) && get(w.hearing,actor,false) || return false
    origin=w.positions[event.speaker];position=w.positions[actor]
    acoustic=ALPHABET_LANGUAGE_RULES
    received_sound_strength(acoustic.volume,hypot(origin[1]-position[1],origin[2]-position[2]);
        reference_distance=acoustic.reference_distance)>=acoustic.word_strength
end

# Fixed pose classification, deliberately separate from lexical recognition.
# Payload/evidence belong to this observer. No teacher ref or private intention.
function configured_social_training_evidence!(state,map,event,demo)
    map["actor"]==state["actor"] || error("social training map owner mismatch")
    term=findfirst(row->row.motion==demo.motion,SOCIAL_VOCABULARY_TRAINING_TERMS)
    term===nothing && return nothing
    concept=SOCIAL_VOCABULARY_TRAINING_TERMS[term].concept
    ref=configured_social_training_ref(state,concept)
    if concept=="camp"
        place=get(map,"place_mb",nothing);frame=get(map,"current",nothing)
        place!==nothing && frame!==nothing && get(map,"current_us",nothing)==event.us &&
            haskey(place["members"],frame.key) || return nothing
        if ref===nothing
            payload=D("owner"=>state["actor"],"kind"=>"configured_social_experience",
                "concept"=>concept,"place_mb"=>place,"evidence"=>Any[])
            ref=configured_symbol_mb_bind!(state,"place","training:camp",payload)
        else
            state["symbol_mb_language"]["memory"]["targets"][ref]["place_mb"]===place ||
                error("training camp reference belongs to another map")
        end
    elseif ref===nothing
        payload=D("owner"=>state["actor"],"kind"=>"configured_social_experience",
            "concept"=>concept,"evidence"=>Any[])
        ref=configured_symbol_mb_bind!(state,"communication",concept,payload)
    end
    state["social_vocabulary_training"]["refs"][concept]=ref
    evidence=state["symbol_mb_language"]["memory"]["targets"][ref]["evidence"]
    push!(evidence,D("source"=>event.id,"peer"=>event.speaker,"us"=>event.us,"motion"=>String(demo.motion)))
    length(evidence)>SOCIAL_VOCABULARY_TRAINING_RULES.records && popfirst!(evidence)
    ref
end

function configured_social_training_observe!(state,map,w,yaw,event,demo;attending=true,illumination=1.,peer_ids=IDS,
        visual_obstacles=w.obstacles,lighting=nothing)
    result(status;ref=nothing,learned=false)=(status=status,ref=ref,learned=learned)
    configured_social_training_enabled(state) || return result("disabled")
    training=state["social_vocabulary_training"]
    training["start_us"]<=event.us<training["finish_us"] || return result("outside_training")
    attending && demo!==nothing && demo.speaker==event.speaker && demo.us==event.us || return result("unobserved")
    observation=(speaker=event.speaker,text=event.text,us=event.us,motion=demo.motion)
    previous=get(training["seen"],event.id,nothing)
    if previous!==nothing
        previous==observation || error("conflicting training event")
        return result("duplicate")
    end
    actor=state["actor"]
    peers=social_sight(w,actor,yaw,event.us;illumination,peer_ids,visual_obstacles,lighting)["peers"]
    any(row->row["ref"]==event.speaker,peers) || return result("unobserved")
    configured_social_training_audible(state,w,event;attending) || return result("unheard")
    ref=configured_social_training_evidence!(state,map,event,demo)
    ref===nothing && return result("no_evidence")
    training["seen"][event.id]=observation
    learned=symbol_observe!(state["symbol_mb_language"]["memory"],event.id,event.text,Dict(ref=>1.))
    configured_social_training_record!(state,"lesson_observed",event.us;source=event.id,peer=event.speaker,
        text=event.text,ref,learned)
    result(learned ? "learned" : "no_word";ref,learned)
end

# Use learned vocabulary after the course too. A word is only an interpretation;
# the caller still evaluates what to offer/accept/wait for through its own MB.
function configured_social_training_emit!(state,concept,id,now)
    configured_social_training_enabled(state) || return nothing
    ref=configured_social_training_ref(state,concept);ref===nothing && return nothing
    expression=configured_symbol_mb_known_expression(state,ref);expression===nothing && return nothing
    packet=(id=String(id),speaker=String(state["actor"]),text=String(expression),us=Int(now))
    symbol_mark_used!(state["symbol_mb_language"]["memory"],expression,ref;source=id,role="spoken",now)
    packet
end

function configured_social_training_hear!(state,w,event;attending=true)
    result(status;ref=nothing,concept=nothing)=(status=status,ref=ref,concept=concept)
    configured_social_training_enabled(state) || return result("disabled")
    event!==nothing && configured_social_training_audible(state,w,event;attending) || return result("unheard")
    configured_social_training_interpret!(state,event)
end

# Camp callers already apply audibility. Meaning still comes only from the
# listener's word-to-MB relations, never from the sender's private role.
function configured_social_training_interpret!(state,event)
    result(status;ref=nothing,concept=nothing)=(status=status,ref=ref,concept=concept)
    configured_social_training_enabled(state) || return result("disabled")
    event===nothing && return result("unheard")
    memory=state["symbol_mb_language"]["memory"]
    memory["pending"]===nothing || return result("busy")
    source="social-vocabulary:"*String(state["actor"])*":"*String(event.id)
    haskey(memory["completed"],source) && return result("duplicate")
    interpretation=symbol_begin!(memory,event.text,source)
    interpretation===nothing && return result("unknown")
    symbol_mark_used!(memory,event.text,interpretation.ref;source=event.id,role="heard",now=event.us)
    # Hearing alone provides no outcome evidence that our interpretation is true.
    symbol_feedback!(memory,source,nothing)
    payload=memory["targets"][interpretation.ref]
    concept=payload isa AbstractDict && get(payload,"owner",nothing)==state["actor"] &&
        get(payload,"kind",nothing)=="configured_social_experience" ? get(payload,"concept",nothing) : nothing
    configured_social_training_record!(state,"word_interpreted",event.us;source=event.id,
        peer=event.speaker,text=event.text,ref=interpretation.ref,concept)
    result(concept===nothing ? "unresolved" : "interpreted";ref=interpretation.ref,concept)
end
