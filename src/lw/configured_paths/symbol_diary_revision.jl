# 暫定固定: 日記会議後の表示改訂。元の本文/注記/経験は保存し、本人が実際に
# 採用した生きた合意だけで「新語（元の語）」を描画する。既定OFFの会議経路から
# 呼ぶ。文字列全置換、経験学習、語の使用実績、RNG操作は行わない。
# 繰返し改訂も括弧は常に初出本文を参照。失われた合意は現在表示に復活させず、
# 以前の改訂は日付付き履歴に保持する。将来は本人による読み直し・修訂行為へ置換。

configured_symbol_diary_revision_field(row,key,default=nothing)=row isa NamedTuple ?
    get(row,Symbol(key),default) : get(row,String(key),default)

function configured_symbol_diary_revision_view(row,state)
    revised_entries=Any[];changes=Any[]
    for entry in row["entries"]
        revised_annotations=Any[];displayed=String[]
        for annotation in configured_symbol_diary_revision_field(entry,"annotations",Any[])
            ref=String(configured_symbol_diary_revision_field(annotation,"ref"))
            original=String(configured_symbol_diary_revision_field(annotation,"expression"))
            agreement=SymbolDiary.diary_agreement(state,ref,"home")
            expression=agreement===nothing ? original : String(agreement.word)
            rendered=expression==original ? original : expression*"（"*original*"）"
            note=D("ref"=>ref,"original_expression"=>original,"expression"=>expression,
                "display_text"=>rendered,"agreement"=>configured_symbol_diary_json(agreement),
                "meaning_ref"=>SymbolDiary.diary_meaning_ref(state,ref,"home"))
            push!(revised_annotations,note);push!(displayed,rendered)
            if expression!=original
                push!(changes,D("source"=>configured_symbol_diary_revision_field(entry,"source"),
                    "ref"=>ref,"meaning_ref"=>note["meaning_ref"],"old_word"=>original,
                    "word"=>expression,"proposal_id"=>agreement.proposal_id,
                    "announcement"=>agreement.announcement,"confirmed_us"=>agreement.confirmed_us))
            end
        end
        # An original empty/omitted observation stays omitted. An old entry with
        # no annotations is preserved verbatim; no unknown expression is filled.
        text=isempty(revised_annotations) ? String(configured_symbol_diary_revision_field(entry,"text","")) : join(displayed," ")
        push!(revised_entries,D("source"=>configured_symbol_diary_revision_field(entry,"source"),
            "us"=>configured_symbol_diary_revision_field(entry,"us"),"text"=>text,
            "annotations"=>revised_annotations,
            "unexpressed"=>deepcopy(configured_symbol_diary_revision_field(entry,"unexpressed",Any[]))))
    end
    (text=join([entry["text"] for entry in revised_entries if !isempty(entry["text"])],"\n"),
        entries=revised_entries,changes=changes)
end

function configured_symbol_diary_revise!(daily,states,day;eligible=actor->true)
    day isa Integer && !(day isa Bool) && day>0 || error("invalid diary revision day")
    revised_rows=0;changed_expressions=0
    for (diary_day,day_row) in enumerate(daily)
        diary_day>day && break
        rows=get(day_row,"symbol_diary",nothing);rows===nothing && continue
        for actor in sort!(String.(collect(keys(rows))))
            haskey(states,actor) && eligible(actor) || continue
            state=states[actor];configured_symbol_mb_enabled(state) || continue
            row=rows[actor]
            get(row,"owner",nothing)==actor==state["actor"] || error("diary revision owner mismatch")
            get(row,"status","written")=="written" || continue
            revision_view=configured_symbol_diary_revision_view(row,state)
            previous_text=get(row,"revised_text",row["text"])
            previous_changes=get(row,"revision_changes",Any[])
            changed=previous_text!=revision_view.text || previous_changes!=revision_view.changes
            row["revised_text"]=revision_view.text;row["revised_entries"]=revision_view.entries
            row["revision_changes"]=revision_view.changes;row["revision_as_of_day"]=Int(day)
            row["revision_rule"]="current_owner_live_agreement_with_original_spelling"
            history=get!(() -> Any[],row,"revision_history")
            if changed
                push!(history,D("as_of_day"=>Int(day),"text"=>revision_view.text,
                    "changes"=>deepcopy(revision_view.changes),"entries"=>deepcopy(revision_view.entries)))
                revised_rows+=1;changed_expressions+=length(revision_view.changes)
            end
        end
    end
    D("as_of_day"=>Int(day),"revised_rows"=>revised_rows,"changed_expressions"=>changed_expressions)
end
