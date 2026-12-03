# 暫定固定: 教官APIへ公開された特徴を短い日本語へ言い換える説明層。
# scene.symbol_diary_teacher_api=false（既定OFF）の教官要求からのみ利用する。
# 公開済みの行動/結果/外見/修飾以外を参照しない。名前の正解表、個体MB、
# 物品ID、在庫、栄養・レシピ・世界の正解には接続しない。説明は候補語でも
# 合意でもなく、個体へ知識として注入しない。未登録の意味は不明のまま残す。
# 将来は本人による発表・実演からの説明へ置換する。表示語の選択は教官側。

"""Project only the declared public descriptor fields into a fresh dictionary.

Unknown descriptor types become an explicit unknown descriptor. Extra keys are
discarded rather than serialized into an API request. Unknown codes inside a
recognized type remain data; the explanation function does not invent meanings.
"""
function configured_symbol_teacher_public_descriptor(descriptor;allow_new_combinations=false)
    descriptor isa AbstractDict || error("public descriptor must be an object")
    teacher_type=get(descriptor,"type",nothing)
    teacher_type isa AbstractString || return D("type"=>"unknown")
    teacher_fields=teacher_type=="action_outcome" ? ("action","outcome") :
        teacher_type=="appearance" ? ("appearance",) :
        teacher_type=="modifier" ? ("modifier",) :
        allow_new_combinations && teacher_type=="action" ? ("action",) :
        allow_new_combinations && teacher_type=="stage" ? ("stage",) : ()
    isempty(teacher_fields) && return D("type"=>"unknown")
    teacher_descriptor=D("type"=>String(teacher_type))
    for teacher_field in teacher_fields
        teacher_value=get(descriptor,teacher_field,nothing)
        teacher_value isa AbstractString && !isempty(teacher_value) ||
            error("invalid public descriptor field: $teacher_field")
        teacher_descriptor[teacher_field]=String(teacher_value)
    end
    teacher_descriptor
end

# These sentences explain only codes already carried by public reports. In
# particular, a process outcome is not promoted to successful acquisition.
const CONFIGURED_SYMBOL_TEACHER_ACTION_EXPLANATIONS=Dict(
    ("deposit","performed")=>(kind="action_result",description="持っていた物を保管場所へ置いた経験。",limits=("何を何個置いたかや、所有者はこの特徴だけでは分からない。",)),
    ("retrieve","performed")=>(kind="action_result",description="保管されていた物を取り出した経験。",limits=("取り出した品目や数量はこの特徴だけでは分からない。",)),
    ("eat","ate")=>(kind="action_result",description="食べ物を食べて摂取した経験。",limits=("食材、味、満腹になったかはこの特徴だけでは分からない。",)),
    ("rest","performed")=>(kind="action_result",description="休息した経験。",limits=("睡眠や十分な回復が成立したとは限らない。",)),
    ("fish","fishing")=>(kind="ongoing_action",description="釣りをしている途中の経験。",limits=("魚を釣り上げた結果や収量を表してはいない。",)),
    ("walk","blocked")=>(kind="action_result",description="歩こうとしたが、移動を阻まれた経験。",limits=("障害の種類、危険の有無、目的全体の失敗はこの特徴だけでは分からない。",)),
    ("process_food","processing")=>(kind="ongoing_action",description="食品を加工している途中の経験。",limits=("加工の完了、加工法、原料を表してはいない。",)),
    ("pickup","picked_up")=>(kind="action_result",description="そこにあった物を拾った経験。",limits=("拾った品目や食べられるかはこの特徴だけでは分からない。",)),
    ("scan","performed")=>(kind="action_result",description="周囲を見回した経験。",limits=("新しい物の発見や目的達成を表してはいない。",)),
    ("process_food","processed")=>(kind="action_result",description="食品の加工が完了した経験。",limits=("どんな食品や加工法だったか、味や品質はこの特徴だけでは分からない。",)),
    ("walk","performed")=>(kind="action_result",description="歩いて移動した経験。",limits=("目的地への到着や探索成果を表してはいない。",)))

const CONFIGURED_SYMBOL_TEACHER_APPEARANCE_EXPLANATIONS=Dict(
    "red_round_fruit"=>"赤く丸い、果実のような外見の物。",
    "brown_capped_ovoid"=>"茶色で卵形に近く、帽子のような部分が付いた外見の物。",
    "brown_meal"=>"茶色い食べ物のような外見の物。",
    "silver_fish"=>"銀色で、魚のような形に見える物。",
    "roasted_fish"=>"焼き色が付いた、魚のような外見の物。")

const CONFIGURED_SYMBOL_TEACHER_MODIFIER_EXPLANATIONS=Dict(
    "processed"=>"対象が加工されたものだという、公開された修飾情報。",
    "roasted"=>"対象が焼かれたものだという、公開された修飾情報。",
    "salted"=>"対象に塩が加わっているという、公開された修飾情報。")

# 暫定固定・局所専用: allow_new_combinations=false（既定）。明示ONのfixtureが
# 提案前から持つ行為/段階の部品だけを説明する。processed等の結果から汎用の
# 完了概念を自動学習する機能ではなく、構成関係もこの表から補わない。
# 将来は本人の経験による部品の獲得と、公開説明の学習へ置換する。
const CONFIGURED_SYMBOL_TEACHER_COMPONENT_ACTION_EXPLANATIONS=Dict(
    "process_food"=>"食品を加工する行為についての公開された部品。",
    "fish"=>"釣りをする行為についての公開された部品。")
const CONFIGURED_SYMBOL_TEACHER_STAGE_EXPLANATIONS=Dict(
    "ongoing"=>"行為が途中にあるという、公開された段階の部品。",
    "completed"=>"行為が完了したという、公開された段階の部品。")

"""Explain a public topic, preserving distinctions and uncertainty.

The fresh output contains no proposed spelling and no private identifiers. It
only helps an API teacher read a report; it cannot decide the owner's meaning.
"""
function configured_symbol_teacher_topic_explanation(descriptor;allow_new_combinations=false)
    teacher_descriptor=configured_symbol_teacher_public_descriptor(descriptor;allow_new_combinations)
    teacher_type=teacher_descriptor["type"]
    teacher_kind="unknown";teacher_status="unknown"
    teacher_description="公開された特徴の意味を説明できない。既存の発表内容以上の意味を補わない。"
    teacher_limits=String["未登録の特徴から意味、行為の成功、物の正体を推測で確定しない。"]
    teacher_fields=String[]
    if teacher_type=="action_outcome"
        teacher_fields=["action","outcome"]
        teacher_explanation=get(CONFIGURED_SYMBOL_TEACHER_ACTION_EXPLANATIONS,
            (teacher_descriptor["action"],teacher_descriptor["outcome"]),nothing)
        if teacher_explanation!==nothing
            teacher_kind=teacher_explanation.kind;teacher_status="known"
            teacher_description=teacher_explanation.description
            teacher_limits=collect(teacher_explanation.limits)
        end
    elseif teacher_type=="appearance"
        teacher_kind="object_appearance";teacher_fields=["appearance"]
        teacher_explanation=get(CONFIGURED_SYMBOL_TEACHER_APPEARANCE_EXPLANATIONS,
            teacher_descriptor["appearance"],nothing)
        if teacher_explanation!==nothing
            teacher_status="known";teacher_description=teacher_explanation
            teacher_limits=["見た目だけでは材料、加工の構成、栄養、所有者を確定しない。既存の呼び名や構成は公開済みの別の証拠を用いる。"]
        end
    elseif teacher_type=="modifier"
        teacher_kind="modifier";teacher_fields=["modifier"]
        teacher_explanation=get(CONFIGURED_SYMBOL_TEACHER_MODIFIER_EXPLANATIONS,
            teacher_descriptor["modifier"],nothing)
        if teacher_explanation!==nothing
            teacher_status="known";teacher_description=teacher_explanation
            teacher_limits=["この修飾を付ける対象や構成関係は、公開済みの別の証拠が必要。"]
        end
    elseif teacher_type=="action"
        teacher_kind="action_component";teacher_fields=["action"]
        teacher_explanation=get(CONFIGURED_SYMBOL_TEACHER_COMPONENT_ACTION_EXPLANATIONS,
            teacher_descriptor["action"],nothing)
        if teacher_explanation!==nothing
            teacher_status="known";teacher_description=teacher_explanation
            teacher_limits=["行為の途中か完了か、成果が得られたかはこの部品だけでは分からない。段階との構成には公開済みの別の関係が必要。"]
        end
    elseif teacher_type=="stage"
        teacher_kind="stage_component";teacher_fields=["stage"]
        teacher_explanation=get(CONFIGURED_SYMBOL_TEACHER_STAGE_EXPLANATIONS,
            teacher_descriptor["stage"],nothing)
        if teacher_explanation!==nothing
            teacher_status="known";teacher_description=teacher_explanation
            teacher_limits=["行為の種類、成功、収量、品質、親目的の達成はこの段階だけでは分からない。行為との構成には公開済みの別の関係が必要。"]
        end
    end
    D("kind"=>teacher_kind,"description_ja"=>teacher_description,
        "known_limits"=>teacher_limits,"source_fields"=>teacher_fields,
        "explanation_status"=>teacher_status,"origin"=>"configured_public_descriptor_gloss")
end
