# 暫定固定・局所専用。通常LWにはincludeしない（既定OFF）。
# Caller loads LW, trade_observation.jl and voice_dialogue.jl in its own module.
# point/show/? の役割、確認の便益・費用、発話機会は仮置き。将来は本人の
# 関係MB・目的・会話経験による生成/見込みへ置換する。A-Zの対応は共有しない。
const ALPHABET_GESTURE_LOCAL = (
    alphabet=collect('A':'Z'), point_half_angle_deg=30., volume=1.,
    clarification_value=2., show_value=1., repeat_value=.3,
    question_cost=VOICE_DIALOGUE.reply_cost, show_cost=.4, repeat_cost=.2,
)

mutable struct ConfiguredAlphabetMind
    vocabulary::ObservedVocabulary
    production::Dict{String,String}
    invention_rng::Random.Xoshiro
    response::LW.BasicLoop
    repair::LW.BasicLoop
end
function configured_alphabet_mind(id;seed=1)
    ConfiguredAlphabetMind(ObservedVocabulary(),Dict{String,String}(),Random.Xoshiro(seed),
        LW.BasicLoop("$id:alphabet-response";probabilistic=true,seed),
        LW.BasicLoop("$id:alphabet-repair";probabilistic=true,seed=seed+1))
end

# Only visible properties enter the association. No food kind, name, world ID,
# owner, receiver's answer or sender's intended meaning is part of the key.
configured_alphabet_appearance(row)=String(JSON3.write((color=row["color"],
    size=row["size"],light=row["light_source"])))

function configured_alphabet_word!(mind,own_observed_appearance)
    get!(mind.production,own_observed_appearance) do
        unused=String[string(c) for c in ALPHABET_GESTURE_LOCAL.alphabet
            if !(string(c) in values(mind.production))]
        isempty(unused) && (unused=string.(ALPHABET_GESTURE_LOCAL.alphabet))
        rand(mind.invention_rng,unused)
    end
end

# event.raised_ref is the PUBLIC pose of a visibly raised object, not a hidden
# referent supplied to the learner. This local approximation has no hand geometry.
# Validate visibility and actual possession before projecting its appearance.
# point's world bearing is public too; only objects lying in that cone qualify.
function configured_alphabet_observe(items,w,listener,yaw,event;attending=true)
    attending || return nothing
    # Existing voice adapter can write live utterance MBs when bound. This local
    # projection (including word-only probes) must stay read-only.
    UTTERANCE_LIVE_CONTEXT[]===nothing || error("alphabet local experiment requires unbound live utterance context")
    heard=voice_observation(w,event.source,listener,event.text;
        volume=ALPHABET_GESTURE_LOCAL.volume,attending=true)
    text=heard===nothing ? "" : heard.text
    peers=LW.social_sight(w,listener,yaw,0;illumination=1.)["peers"]
    speaker_visible=any(row->row["ref"]==event.source,peers)
    motion=speaker_visible ? event.motion : nothing
    appearances=String[]
    if motion in (:point,:show)
        rows=LW.item_visible(items,w,(0.,0.),listener,yaw,0;
            open_stores=false,illumination=1.)["visible"]
        origin=w.positions[event.source]
        for row in rows
            indicated=if motion==:show
                row["ref"]==event.raised_ref && row["holder"]==event.source &&
                    row["location"]==LW.ITEM_HELD
            else
                # World geometry is used by the sensor, never by the learning rule.
                position=LW.item_position(items["items"][row["ref"]],w)
                dx,dz=position[1]-origin[1],position[2]-origin[2]
                bearing=atand(dx,dz)
                # Held items share the actor origin in the current world model.
                iszero(hypot(dx,dz)) || abs(mod(bearing-event.bearing+180,360)-180)<=
                    ALPHABET_GESTURE_LOCAL.point_half_angle_deg
            end
            indicated && push!(appearances,configured_alphabet_appearance(row))
        end
    end
    isempty(text) && motion===nothing && return nothing
    (id=event.id,text=text,motion=motion,appearances=unique(appearances))
end

function configured_alphabet_response!(mind,observation,id;question_enabled=true)
    observation===nothing && return (method="unobserved",probabilities=Dict{String,Float64}())
    words=String.(split(observation.text))
    isempty(words) && return (method="no_word",probabilities=Dict{String,Float64}())
    predictions=[observed_word_prediction(mind.vocabulary,word) for word in words]
    confidence=minimum(p.status=="provisional" ? p.share : 0. for p in predictions)
    # 暫定固定の情報取得見込み。正解対象を見ず本人の確信と費用だけで比較。
    scores=Pair{String,Float64}["continue"=>confidence]
    question_enabled && push!(scores,"question"=>
        ALPHABET_GESTURE_LOCAL.clarification_value*(1-confidence)-ALPHABET_GESTURE_LOCAL.question_cost)
    voice_select!(mind.response,scores,id)
end

function configured_alphabet_repair!(mind,question,id)
    question===nothing && return (method="unobserved",probabilities=Dict{String,Float64}())
    question.motion==:question || return (method="no_question",probabilities=Dict{String,Float64}())
    voice_select!(mind.repair,["leave"=>0.,
        "repeat"=>ALPHABET_GESTURE_LOCAL.repeat_value-ALPHABET_GESTURE_LOCAL.repeat_cost,
        "show"=>ALPHABET_GESTURE_LOCAL.show_value-ALPHABET_GESTURE_LOCAL.show_cost],id)
end
