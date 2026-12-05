# 暫定固定: scene.symbol_diary_teacher_api=false (既定OFF)。3日ごとの日末に
# 各自の日記から最大2議題を発表する仮想教室。集合移動・所要時間・身体費用は
# 未モデル化。発表特徴は本人の保存済み経験(action,outcome)と観測外見だけ。
# これは自律的な分類/発話の完成ではなく、公開発表への固定射影と共同注意。
# APIは公開された議題への語形候補だけを返す。意味や採否を正解として渡さない。
# 各自が自分の記憶で対応を確かめ、既存の解釈/比較/指し返し/合意告知を通す。
# 個別経験のpayload/Hは不変。分類MBは自分の証拠への参照であり経験の統合ではない。
# 将来は想起目的、参加動機、公開特徴の構成、一般化と費用の通常MBへ置き換える。
const SYMBOL_DIARY_MEETING_RULES=(period_days=3,max_topics_per_actor=2)

function configured_symbol_diary_meeting_setup!(teacher,states,enabled;
        period_days=SYMBOL_DIARY_MEETING_RULES.period_days,
        max_topics_per_actor=SYMBOL_DIARY_MEETING_RULES.max_topics_per_actor,
        allow_new_combinations=false)
    enabled isa Bool && allow_new_combinations isa Bool || error("invalid diary meeting flag")
    if !enabled
        teacher!==nothing && haskey(teacher,"symbol_diary_meeting") &&
            (teacher["symbol_diary_meeting"]["enabled"]=false)
        return nothing
    end
    teacher!==nothing && states!==nothing || error("diary meeting requires teacher and participants")
    period_days isa Integer && !(period_days isa Bool) && period_days>0 || error("invalid diary meeting period")
    max_topics_per_actor isa Integer && !(max_topics_per_actor isa Bool) && max_topics_per_actor>0 || error("invalid diary topic limit")
    Set(keys(states))==Set(IDS) || error("diary meeting actor roster mismatch")
    for actor in IDS
        state=states[actor]
        configured_symbol_mb_enabled(state) && state["actor"]==actor==state["symbol_mb_language"]["memory"]["owner"] ||
            error("diary meeting requires owner symbol memory")
    end
    control=get!(() -> D("enabled"=>true,"period_days"=>Int(period_days),
        "max_topics_per_actor"=>Int(max_topics_per_actor),"meetings"=>D(),"published_names"=>Any[],
        "counters"=>D("meetings"=>0,"topics"=>0,"agreed"=>0,"deferred"=>0,"api_requests"=>0)),
        teacher,"symbol_diary_meeting")
    (control["period_days"],control["max_topics_per_actor"])==(period_days,max_topics_per_actor) ||
        error("diary meeting settings changed across restoration")
    control["enabled"]=true
    # Do not add a key to an OFF/legacy control: old saved outputs stay identical.
    (allow_new_combinations || haskey(control,"allow_new_combinations")) &&
        (control["allow_new_combinations"]=allow_new_combinations)
    for actor in IDS
        get!(() -> D("topics"=>D(),"episode_refs"=>D()),states[actor]["symbol_mb_language"],"diary_topics")
    end
    nothing
end

# Deliberate public-report vocabulary, never an inventory/world/peer-MB lookup.
function configured_symbol_diary_descriptor(state,ref)
    channel=state["symbol_mb_language"];payload=get(channel["memory"]["targets"],ref,nothing)
    payload isa AbstractDict || return nothing
    domain=get(channel["domains"],ref,nothing)
    if domain=="episode" && get(payload,"actor",nothing)==state["actor"] &&
            get(payload,"action",nothing) isa AbstractString && get(payload,"outcome",nothing) isa AbstractString
        return D("type"=>"action_outcome","action"=>String(payload["action"]),"outcome"=>String(payload["outcome"]))
    elseif domain=="object" && get(payload,"appearance",nothing) isa AbstractString
        return D("type"=>"appearance","appearance"=>String(payload["appearance"]))
    end
    nothing
end

function configured_symbol_diary_descriptor_key(descriptor)
    content=descriptor["type"]=="action_outcome" ?
        ("action_outcome",descriptor["action"],descriptor["outcome"]) : descriptor["type"]=="modifier" ?
        ("modifier",descriptor["modifier"]) : descriptor["type"]=="action" ?
        ("action",descriptor["action"]) : descriptor["type"]=="stage" ?
        ("stage",descriptor["stage"]) : ("appearance",descriptor["appearance"])
    "diary-topic:"*bytes2hex(sha256(repr(content)))
end

function configured_symbol_diary_topic_ref(state,ref)
    channel=get(state,"symbol_mb_language",nothing);channel===nothing && return ref
    own=get(channel,"diary_topics",nothing);own===nothing && return ref
    descriptor=configured_symbol_diary_descriptor(state,ref);descriptor===nothing && return ref
    topic=get(own["topics"],configured_symbol_diary_descriptor_key(descriptor),nothing)
    topic===nothing && return ref
    # 暫定固定: the opt-in owner category already describes these retained
    # episodes. Use its one composition before agreement without duplicating it
    # on every episode; this is configured classification, not a learned grammar.
    if configured_symbol_diary_combinations_enabled(state)
        relation=get(get(channel["memory"],"compositions",D()),topic["ref"],nothing)
        relation!==nothing && relation["support"]>0 &&
            symbol_target_named(channel["memory"],topic["ref"]) && return topic["ref"]
    end
    configured_symbol_agreement_word(state,topic["ref"];group="home")===nothing ? ref : topic["ref"]
end

# Public component descriptions come only from this owner's retained targets.
# A known recipe/food registry is not consulted to fill an absent component.
function configured_symbol_diary_component_descriptor(state,ref)
    descriptor=configured_symbol_diary_descriptor(state,ref)
    descriptor!==nothing && return descriptor
    descriptor=configured_symbol_diary_combinations_component_descriptor(state,ref)
    descriptor!==nothing && return descriptor
    channel=state["symbol_mb_language"];payload=get(channel["memory"]["targets"],ref,nothing)
    get(channel["domains"],ref,nothing)=="modifier" && payload isa AbstractDict &&
        get(payload,"modifier",nothing) isa AbstractString || return nothing
    D("type"=>"modifier","modifier"=>String(payload["modifier"]))
end

# 暫定固定の公開発表: report the ordered expression actually written in the
# owner's diary, only if its component annotations still match a live known
# composition. This reads memory without naming, teaching or adding grammar.
function configured_symbol_diary_known_expression(state,annotation)
    expression=get(annotation,"expression",nothing)
    terms=symbol_expression_terms(expression)
    terms!==nothing && 2<=length(terms)<=SYMBOL_EXPRESSION_RULES.max_terms || return nothing
    ref=String(get(annotation,"meaning_ref",annotation["ref"]))
    memory=state["symbol_mb_language"]["memory"]
    haskey(get(memory,"compositions",D()),ref) || return nothing
    uses=symbol_expression_uses(memory,expression,ref)
    recorded_terms=get(annotation,"terms",Any[])
    length(uses)==length(terms)==length(recorded_terms) || return nothing
    components=Any[]
    for (term,use,recorded) in zip(terms,uses,recorded_terms)
        term==use.word==get(recorded,"word",nothing) && use.ref==get(recorded,"ref",nothing) || return nothing
        descriptor=configured_symbol_diary_component_descriptor(state,use.ref)
        descriptor===nothing && return nothing
        push!(components,D("word"=>String(term),"descriptor"=>descriptor))
    end
    D("word"=>String(expression),"components"=>components)
end

function configured_symbol_diary_meeting_materials(state,daily,day,period_days)
    actor=state["actor"];grouped=D()
    for diary_day in max(1,day-period_days+1):day
        diary=get(get(daily[diary_day],"symbol_diary",D()),actor,nothing)
        diary===nothing && continue
        for entry in diary["entries"],annotation in entry["annotations"]
            ref=String(annotation["ref"])
            descriptor=configured_symbol_diary_descriptor(state,ref)
            # After adoption, a diary may explicitly point to the category MB.
            if descriptor===nothing
                for topic in values(get(get(state["symbol_mb_language"],"diary_topics",D()),"topics",D()))
                    topic["ref"]==ref && (descriptor=topic["descriptor"];break)
                end
            end
            descriptor===nothing && continue
            key=configured_symbol_diary_descriptor_key(descriptor)
            topic=get!(() -> D("topic_id"=>key,"descriptor"=>descriptor,"old_words"=>Set{String}(),
                "occurrence_days"=>Set{Int}(),"occurrences"=>0,"known_expressions"=>D()),grouped,key)
            push!(topic["old_words"],String(annotation["expression"]))
            push!(topic["occurrence_days"],diary_day);topic["occurrences"]+=1
            known_expression=configured_symbol_diary_known_expression(state,annotation)
            if known_expression!==nothing
                topic["known_expressions"][configured_symbol_teacher_canonical(known_expression)]=known_expression
            end
            if configured_symbol_diary_combinations_enabled(state)
                allowed=get!(() -> D(),topic,"allowed_compositions")
                meaning_ref=configured_symbol_diary_topic_ref(state,ref)
                for composition in configured_symbol_diary_combinations_public(state,meaning_ref)
                    allowed[configured_symbol_teacher_canonical(composition)]=composition
                end
            end
        end
    end
    own_topics=get(get(state["symbol_mb_language"],"diary_topics",D()),"topics",D())
    for (key,topic) in grouped
        own=get(own_topics,key,nothing)
        topic["agreed"]=own!==nothing && configured_symbol_agreement_word(state,own["ref"];group="home")!==nothing
        topic["known_expressions"]=[topic["known_expressions"][expression_key] for expression_key in sort!(collect(keys(topic["known_expressions"])))]
        haskey(topic,"allowed_compositions") && (topic["allowed_compositions"]=
            [topic["allowed_compositions"][composition_key] for composition_key in sort!(collect(keys(topic["allowed_compositions"])))])
    end
    sort!(collect(values(grouped));by=topic->(topic["agreed"],-length(topic["occurrence_days"]),-topic["occurrences"],topic["topic_id"]))
end

function configured_symbol_diary_meeting_own_refs(state,descriptor,daily,day)
    owner=state["actor"];memory=state["symbol_mb_language"]["memory"]
    # Only retained symbol targets that also appeared in this owner's diary can
    # certify experience of a presented topic. Teacher/public peer refs are absent.
    own_diary_refs=Set{String}()
    for diary_day in 1:day
        diary=get(get(daily[diary_day],"symbol_diary",D()),owner,nothing)
        diary===nothing && continue
        for entry in diary["entries"],annotation in entry["annotations"]
            push!(own_diary_refs,String(annotation["ref"]))
        end
    end
    for topic in values(get(get(state["symbol_mb_language"],"diary_topics",D()),"topics",D()))
        topic["ref"] in own_diary_refs && union!(own_diary_refs,topic["evidence_refs"])
    end
    sort!([ref for ref in own_diary_refs if haskey(memory["targets"],ref) &&
        configured_symbol_diary_descriptor(state,ref)==descriptor])
end

function configured_symbol_diary_meeting_projection!(state,descriptor,evidence_refs)
    isempty(evidence_refs) && return nothing
    channel=state["symbol_mb_language"];own=channel["diary_topics"]
    key=configured_symbol_diary_descriptor_key(descriptor)
    if haskey(own["topics"],key)
        topic=own["topics"][key]
        union!(topic["evidence_refs"],evidence_refs);sort!(topic["evidence_refs"])
    else
        if descriptor["type"]=="appearance"
            ref=first(evidence_refs)
        else
            payload=D("owner"=>state["actor"],"descriptor"=>deepcopy(descriptor),
                "evidence_refs"=>copy(evidence_refs),"kind"=>"configured_diary_topic")
            ref=configured_symbol_mb_bind!(state,"action",key,payload)
        end
        topic=D("ref"=>ref,"descriptor"=>deepcopy(descriptor),"evidence_refs"=>copy(evidence_refs))
        own["topics"][key]=topic
    end
    if descriptor["type"]=="action_outcome"
        # Keep the category's evidence projection current; original MBs are intact.
        channel["memory"]["targets"][topic["ref"]]["evidence_refs"]=copy(topic["evidence_refs"])
    end
    for ref in evidence_refs;own["episode_refs"][ref]=topic["ref"];end
    configured_symbol_diary_combinations_project!(state,topic)
    topic["ref"]
end

# A still-live agreement can be publicly reaffirmed from its actual earlier
# comparison receipt. Do not manufacture another support sample or RNG draw.
function configured_symbol_diary_meeting_existing_decision(state,ref,word)
    configured_symbol_agreement_word(state,ref;group="home")==word || return nothing
    agreement_group=configured_symbol_agreement_group(state,"home")
    relation=agreement_group["relations"][ref]
    own_confirmation_id=get(relation["confirmation_ids"],state["actor"],nothing)
    own_confirmation=get(agreement_group["confirmations"],own_confirmation_id,nothing)
    own_confirmation===nothing && return nothing
    (ref=String(ref),word=String(word),source=own_confirmation.meaning_source)
end

configured_symbol_diary_meeting_no_proposal(presentations,published_names;profile)=
    D("status"=>"unavailable","proposals"=>Any[],"reason"=>"no_provider","usage"=>nothing,
        "request_hash"=>nothing,"cache_hit"=>false,"attempts"=>0)

# Fixed public glossary accompanying the presentations: only actually written
# diary terms, never a private vocabulary dump or a global food-name table.
function configured_symbol_diary_meeting_glossary(states,daily,day,period_days,eligible_ids)
    published=D()
    for actor in eligible_ids,diary_day in max(1,day-period_days+1):day
        state=states[actor]
        diary=get(get(daily[diary_day],"symbol_diary",D()),actor,nothing)
        diary===nothing && continue
        for entry in diary["entries"],annotation in entry["annotations"],term in get(annotation,"terms",Any[])
            ref=String(term["ref"]);descriptor=configured_symbol_diary_component_descriptor(state,ref)
            descriptor===nothing && continue
            word=String(term["word"]);key=repr((word,configured_symbol_diary_descriptor_key(descriptor)))
            published[key]=D("descriptor"=>descriptor,"word"=>word,"source"=>"published_diary_term")
        end
    end
    [published[key] for key in sort!(collect(keys(published)))]
end

function configured_symbol_diary_meeting_finish!(teacher,states,daily,day,day_us;
        eligible=a->true,propose=configured_symbol_diary_meeting_no_proposal)
    control=teacher===nothing ? nothing : get(teacher,"symbol_diary_meeting",nothing)
    control!==nothing && control["enabled"] || return nothing
    day isa Integer && !(day isa Bool) && 0<day<=length(daily) || error("invalid diary meeting day")
    day_us isa Integer && !(day_us isa Bool) && day_us>0 || error("invalid diary meeting duration")
    day%control["period_days"]==0 || return nothing
    day_key=string(day)
    haskey(control["meetings"],day_key) && return deepcopy(control["meetings"][day_key])
    !isempty(control["meetings"]) && day<maximum(parse.(Int,collect(keys(control["meetings"])))) && error("diary meeting rewind")
    now=Int(day*day_us);eligible_ids=String[a for a in IDS if eligible(a)]
    allow_new_combinations=get(control,"allow_new_combinations",false)
    profiles=unique(String(get(states[a]["symbol_mb_language"]["memory"],"word_profile","hiragana")) for a in IDS)
    length(profiles)==1 || error("diary meeting mixed word profiles require explicit translation")
    grouped=D()
    for actor in eligible_ids
        candidates=configured_symbol_diary_meeting_materials(states[actor],daily,day,control["period_days"])
        for topic in Iterators.take(candidates,control["max_topics_per_actor"])
            key=topic["topic_id"]
            combined=get!(() -> D("topic_id"=>key,"descriptor"=>deepcopy(topic["descriptor"]),
                "old_words"=>Set{String}(),"occurrence_days"=>Set{Int}(),"speakers"=>D(),"known_expressions"=>D()),grouped,key)
            union!(combined["old_words"],topic["old_words"]);union!(combined["occurrence_days"],topic["occurrence_days"])
            for expression in topic["known_expressions"]
                combined["known_expressions"][configured_symbol_teacher_canonical(expression)]=deepcopy(expression)
            end
            if allow_new_combinations
                allowed=get!(() -> D(),combined,"allowed_compositions")
                for composition in get(topic,"allowed_compositions",Any[])
                    allowed[configured_symbol_teacher_canonical(composition)]=deepcopy(composition)
                end
            end
            combined["speakers"][actor]=D("actor"=>actor,"old_words"=>sort!(collect(topic["old_words"])),
                "occurrence_days"=>sort!(collect(topic["occurrence_days"])))
        end
    end
    presentations=Any[]
    for key in sort!(collect(keys(grouped)))
        topic=grouped[key];existing_words=Any[]
        for actor in IDS
            own=get(states[actor]["symbol_mb_language"]["diary_topics"]["topics"],key,nothing)
            push!(existing_words,own===nothing ? nothing : configured_symbol_agreement_word(states[actor],own["ref"];group="home"))
        end
        all(word->word!==nothing,existing_words) && length(unique(existing_words))==1 && continue
        push!(presentations,D("topic_id"=>key,"descriptor"=>topic["descriptor"],
            "old_words"=>sort!(collect(topic["old_words"])),"occurrence_days"=>sort!(collect(topic["occurrence_days"])),
            "known_expressions"=>[topic["known_expressions"][expression_key] for expression_key in sort!(collect(keys(topic["known_expressions"])))],
            "speakers"=>[topic["speakers"][actor] for actor in sort!(collect(keys(topic["speakers"])))]))
        allow_new_combinations && (presentations[end]["allowed_compositions"]=
            [topic["allowed_compositions"][composition_key] for composition_key in sort!(collect(keys(topic["allowed_compositions"])))])
    end
    row=D("day"=>Int(day),"us"=>now,"members"=>collect(IDS),"eligible"=>eligible_ids,
        "presentations"=>presentations,"topics"=>Any[],"status"=>"no_topics","api"=>nothing,
        "fixed_scaffold"=>"virtual_day_end_public_descriptors_and_point_back")
    if !isempty(presentations)
        published_names=deepcopy(control["published_names"])
        append!(published_names,configured_symbol_diary_meeting_glossary(states,daily,day,control["period_days"],eligible_ids))
        row["published_names"]=deepcopy(published_names)
        response=propose(deepcopy(presentations),published_names;profile=only(profiles))
        row["api"]=deepcopy(response);control["counters"]["api_requests"]+=1
        row["status"]=get(response,"status",nothing)=="validated" ? "completed" : "unavailable"
        proposal_rows=get(response,"proposals",Any[])
        proposal_words=D()
        for proposal in proposal_rows
            key=String(proposal["topic_id"])
            haskey(proposal_words,key) && error("duplicate diary teacher proposal")
            any(packet->packet["topic_id"]==key,presentations) || error("teacher proposed unpublished diary topic")
            word=proposal["word"]
            valid=configured_symbol_teacher_expression_valid(word,only(profiles))
            valid || error("teacher proposal violates shared word profile")
            proposal_words[key]=String(word)
        end
        if row["status"]=="completed"
            for presentation in presentations
                key=presentation["topic_id"];word=get(proposal_words,key,nothing)
                topic_row=D("topic_id"=>key,"descriptor"=>deepcopy(presentation["descriptor"]),
                    "word"=>word,"status"=>"deferred","participants"=>D(),"confirmed_by"=>String[],"adopted_by"=>String[])
                push!(row["topics"],topic_row)
                if word===nothing
                    topic_row["reason"]="no_proposal";continue
                end
                proposal_id="diary-meeting:$day:"*key;display=proposal_id*":public-presentation"
                confirmations=Dict{String,String}();own_decisions=D()
                for actor in IDS
                    state=states[actor];memory=state["symbol_mb_language"]["memory"]
                    if !(actor in eligible_ids)
                        topic_row["participants"][actor]="incapacitated";continue
                    elseif memory["pending"]!==nothing
                        topic_row["participants"][actor]="interpretation_busy";continue
                    end
                    evidence=configured_symbol_diary_meeting_own_refs(state,presentation["descriptor"],daily,day)
                    if isempty(evidence)
                        topic_row["participants"][actor]="no_own_evidence";continue
                    end
                    own_ref=configured_symbol_diary_meeting_projection!(state,presentation["descriptor"],evidence)
                    configured_symbol_agreement_setup!(state,true;group="home",members=IDS,
                        allow_member_join=true,now)
                    source=proposal_id*":"*actor
                    # Two distinct virtual classroom presentations. First provides
                    # the public label; the second is interpreted then compared
                    # against this owner's own evidence. No correctness retry.
                    decision=configured_symbol_diary_meeting_existing_decision(state,own_ref,word)
                    if decision===nothing
                        symbol_observe_expression!(memory,source*":present",word,Dict(own_ref=>1.))
                        decision=symbol_begin!(memory,word,source*":confirm")
                        decision===nothing || symbol_feedback!(memory,decision.source,Dict(own_ref=>1.))
                    end
                    if decision===nothing
                        topic_row["participants"][actor]="uninterpretable";continue
                    end
                    if decision.ref!=own_ref
                        topic_row["participants"][actor]="reference_mismatch";continue
                    end
                    receipt=(id=source*":point",actor=actor,text=word,display=display,us=now,status="performed",gesture="point")
                    if configured_symbol_agreement_confirm!(state,"home",proposal_id,decision;now,receipt)
                        confirmations[actor]=receipt.id;own_decisions[actor]=decision
                        symbol_mark_used!(memory,word,own_ref;source=receipt.id,role="spoken",now)
                        topic_row["participants"][actor]="confirmed"
                    else
                        topic_row["participants"][actor]="unconfirmed"
                    end
                end
                topic_row["confirmed_by"]=sort!(collect(keys(confirmations)))
                if Set(keys(confirmations))==Set(IDS)
                    source=proposal_id*":announcement"
                    for actor in IDS
                        accepted=configured_symbol_agreement_announce!(states[actor],"home",proposal_id,word,confirmations;
                            source,now,receipt=(id=source,observer=actor,display=display,heard=true,us=now))
                        if accepted
                            push!(topic_row["adopted_by"],actor)
                            symbol_mark_used!(states[actor]["symbol_mb_language"]["memory"],word,own_decisions[actor].ref;
                                source,role="heard",now)
                        end
                    end
                    if Set(topic_row["adopted_by"])==Set(IDS)
                        topic_row["status"]="agreed"
                        push!(control["published_names"],D("topic_id"=>key,"descriptor"=>deepcopy(presentation["descriptor"]),
                            "word"=>word,"day"=>Int(day),"members"=>collect(IDS),"source"=>"group_agreement"))
                    end
                end
            end
        end
    end
    counters=control["counters"];counters["meetings"]+=1;counters["topics"]+=length(row["topics"])
    counters["agreed"]+=count(topic->topic["status"]=="agreed",row["topics"])
    counters["deferred"]+=count(topic->topic["status"]!="agreed",row["topics"])
    control["meetings"][day_key]=deepcopy(row)
    row
end

function configured_symbol_diary_meeting_snapshot(teacher)
    control=teacher===nothing ? nothing : get(teacher,"symbol_diary_meeting",nothing)
    control!==nothing && control["enabled"] || return nothing
    deepcopy(control)
end
