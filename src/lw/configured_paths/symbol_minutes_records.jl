# 観察者用の記録射影。通常LWはscene.symbol_diary_teacher_minutes=falseが既定。
# 明示ONのときだけ会議後の保存記録を読み、
# 本人MB・学習・RNGへ書き戻さない。API実行は別入口のenabled=falseが既定。
# 暫定固定の教室による確認/合意も、その公開結果として扱い自然な会話と混同しない。
# 将来の実会話ログも、公開された確認と通知を同じ境界へ射影する。
isdefined(@__MODULE__,:configured_symbol_teacher_minutes) || include("symbol_teacher_minutes.jl")

function configured_symbol_minutes_diary_record(meeting;meeting_id="diary-meeting:"*string(meeting["day"]))
    presentations=meeting["presentations"]
    topic_rows=get(meeting,"topics",Any[])
    all(row->any(p->p["topic_id"]==row["topic_id"],presentations),topic_rows) || error("unpublished meeting result")
    topics=Any[]
    for presentation in presentations
        matched=filter(row->row["topic_id"]==presentation["topic_id"],topic_rows)
        length(matched)<=1 || error("duplicate meeting result")
        topic=isempty(matched) ? nothing : only(matched)
        topic===nothing || topic["descriptor"]==presentation["descriptor"] || error("meeting topic/result mismatch")
        # Failed proposal batches have presentations but no topic outcomes.
        # Keep every agenda item, without using a rejected proposal as a name.
        push!(topics,D("topic_id"=>presentation["topic_id"],"descriptor"=>deepcopy(presentation["descriptor"]),
            "word"=>topic===nothing ? nothing : get(topic,"word",nothing),
            "confirmed_by"=>topic===nothing ? String[] : copy(topic["confirmed_by"]),
            "adopted_by"=>topic===nothing ? String[] : copy(topic["adopted_by"])))
    end
    D("meeting_id"=>String(meeting_id),"day"=>meeting["day"],"members"=>copy(meeting["members"]),
        "status"=>meeting["status"],"topics"=>topics)
end

# 暫定固定: observer output only, after meeting_finish! has saved a separate
# deepcopy of its actual outcomes. This adapter receives no owner/teacher/RNG
# objects; the only write is to the caller's daily diagnostic row. A restored
# completed meeting reuses the API's validated content cache. No simulation
# time/cost is added; future owner-readable minutes need separate interpretation.
function configured_symbol_minutes_diary_attach!(meeting;enabled=false,output_dir,
        model=CONFIGURED_SYMBOL_TEACHER_MODEL,send=nothing,pause=sleep)
    enabled isa Bool || error("invalid diary minutes flag")
    enabled || return nothing
    meeting===nothing && return nothing
    haskey(meeting,"teacher_minutes") && return meeting["teacher_minutes"]
    minute_record=configured_symbol_minutes_diary_record(meeting)
    minute_result=configured_symbol_teacher_minutes(minute_record;enabled=true,output_dir,model,send,pause)
    meeting["teacher_minutes"]=minute_result
    minute_result
end

function configured_symbol_minutes_local_record(report,presentations,members;meeting_id)
    members=String.(collect(members))
    proposals=get(report["api"],"proposals",Any[])
    adopted_rows=get(report,"adoption",Any[])
    report["api"]["status"]=="validated" || (isempty(proposals) && isempty(adopted_rows)) ||
        error("unvalidated local meeting has proposal outcomes")
    topics=Any[]
    for presentation in presentations
        proposed=filter(row->row["topic_id"]==presentation["topic_id"],proposals)
        length(proposed)<=1 || error("duplicate local proposal")
        word=isempty(proposed) ? nothing : only(proposed)["word"]
        matched=word===nothing ? Any[] : filter(row->row["word"]==word,adopted_rows)
        length(matched)<=1 || error("duplicate local result")
        adopted=isempty(matched) ? nothing : only(matched)
        confirmed=String[]
        if adopted!==nothing
            adopted["descriptor"]==presentation["descriptor"] || error("local topic/result mismatch")
            for actor in members
                own_result=get(adopted["owners"],actor,nothing)
                # Only the published point-back result. Do not expose reasons
                # for silence, private interpretation refs, probability or H.
                if own_result!==nothing && get(own_result,"status",nothing)=="confirmed"
                    own_result["owner"]==actor && own_result["word"]==word || error("local confirmation does not match proposal")
                    push!(confirmed,actor)
                end
            end
        end
        push!(topics,D("topic_id"=>presentation["topic_id"],"descriptor"=>deepcopy(presentation["descriptor"]),
            "word"=>word,"confirmed_by"=>confirmed,
            "adopted_by"=>adopted===nothing ? String[] : copy(adopted["adopted_by"])))
    end
    D("meeting_id"=>String(meeting_id),"day"=>nothing,"members"=>members,
        "status"=>report["api"]["status"]=="validated" ? "completed" : "unavailable","topics"=>topics)
end
