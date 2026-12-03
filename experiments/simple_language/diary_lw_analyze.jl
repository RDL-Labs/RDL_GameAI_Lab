module DiaryLWAnalysis
using JSON3

read_json(path)=JSON3.read(read(path,String),Dict{String,Any})
format_number(value;digits=2)=value===nothing ? "未計測" : string(round(value;digits))
counter_delta(current,previous)=Dict(String(key)=>value-get(previous,key,0) for (key,value) in current
    if value isa Real && !(value isa Bool))
numeric_sum(rows,key)=all(row->get(row,key,nothing) isa Real,rows) ? sum(row[key] for row in rows) : nothing

function timing_by_day(output)
    timings=Dict{Int,Any}()
    path=joinpath(output,"checkpoints/performance.jsonl")
    isfile(path) || return timings
    for line in eachline(path)
        isempty(strip(line)) && continue
        row=JSON3.read(line,Dict{String,Any})
        timings[Int(row["day"])]=get(row,"performance",row)
    end
    timings
end

function collect_run(output;require_diaries=false)
    input=read_json(joinpath(output,"input.json"))
    result=read_json(joinpath(output,"run/result.json"))
    actors=String.(input["scene"]["experimental_actor_ids"])
    previous_actions=Dict(actor=>Dict{String,Any}() for actor in actors)
    previous_language=Dict(actor=>Dict{String,Any}() for actor in actors)
    previous_meals=Dict(actor=>0 for actor in actors)
    timings=timing_by_day(output)
    daily_rows=Any[];diary_rows=Any[]
    for (day_number,day) in enumerate(result["daily"])
        actor_rows=Dict{String,Any}()
        for actor in actors
            actions=get(get(day,"counts",Dict()),actor,Dict())
            action_delta=counter_delta(actions,previous_actions[actor]);previous_actions[actor]=actions
            incidental=get(get(day,"incidental_items",Dict()),actor,Dict())
            language=get(get(incidental,"alphabet_language",Dict()),"counters",Dict())
            language_delta=counter_delta(language,previous_language[actor]);previous_language[actor]=language
            digestion=get(get(day,"digestion",Dict()),actor,Dict())
            eaten=get(digestion,"eaten",nothing)
            meals=eaten===nothing ? nothing : eaten-previous_meals[actor]
            eaten===nothing || (previous_meals[actor]=eaten)
            nutrients=get(digestion,"macronutrients",Dict())
            physical=get(get(day,"physical",Dict()),actor,Dict())
            diary=get(get(day,"symbol_diary",Dict()),actor,nothing)
            require_diaries && diary===nothing && error("missing diary: day=$day_number actor=$actor")
            diary_summary=nothing
            if diary!==nothing
                created_names=get(diary,"created_names",Any[])
                entries=get(diary,"entries",Any[])
                unexpressed=sum(length(get(entry,"unexpressed",Any[])) for entry in entries;init=0)
                scopes=Dict{String,Int}()
                for entry in entries, annotation in get(entry,"annotations",Any[])
                    scope=String(annotation["scope"]);scopes[scope]=get(scopes,scope,0)+1
                end
                diary_summary=Dict("status"=>get(diary,"status","written"),
                    "entry_count"=>length(entries),"token_count"=>length(split(diary["text"])),
                    "active_word_count"=>length(diary["available_vocabulary"]),
                    "new_name_relations"=>length(created_names),
                    "new_word_forms"=>length(Set(row["word"] for row in created_names)),
                    "unexpressed_count"=>unexpressed,"expression_scope_counts"=>scopes,
                    "metrics"=>get(diary,"metrics",nothing))
                # Full text for every owner/day; bulky per-word distributions remain
                # in run/result.json. Naming provenance and omissions stay available.
                push!(diary_rows,Dict("day"=>day_number,"actor"=>actor,"text"=>diary["text"],
                    "revised_text"=>get(diary,"revised_text",diary["text"]),
                    "revised_entries"=>get(diary,"revised_entries",nothing),
                    "revision_history"=>get(diary,"revision_history",Any[]),
                    "revision_as_of_day"=>get(diary,"revision_as_of_day",nothing),
                    "start_us"=>diary["start_us"],"end_us"=>diary["end_us"],
                    "readout_rule"=>get(diary,"readout_rule",nothing),"summary"=>diary_summary,
                    "created_names"=>created_names,"available_vocabulary"=>diary["available_vocabulary"],
                    "entries"=>[Dict("source"=>entry["source"],"us"=>entry["us"],"text"=>entry["text"],
                        "unexpressed"=>get(entry,"unexpressed",Any[]),
                        "expressions"=>[Dict("expression"=>annotation["expression"],"ref"=>annotation["ref"],
                            "scope"=>annotation["scope"]) for annotation in get(entry,"annotations",Any[])]) for entry in entries]))
            end
            actor_rows[actor]=Dict("actions"=>action_delta,"language_counters"=>language_delta,
                "spoken"=>sum(value for (key,value) in language_delta if endswith(key,"_spoken");init=0),
                "understood"=>sum(value for (key,value) in language_delta if endswith(key,"_understood");init=0),
                "meals"=>meals,"alive"=>get(nutrients,"alive",nothing),
                "body_energy"=>get(nutrients,"energy",nothing),"personal_stock"=>get(physical,"personal_stock",nothing),
                "inventory"=>get(physical,"inventory",nothing),"energy_residual"=>get(digestion,"energy_residual",nothing),
                "diary"=>diary_summary)
        end
        rows=collect(values(actor_rows))
        push!(daily_rows,Dict("day"=>day_number,"performance"=>get(timings,day_number,get(day,"performance",nothing)),
            "meals"=>numeric_sum(rows,"meals"),"spoken"=>numeric_sum(rows,"spoken"),
            "understood"=>numeric_sum(rows,"understood"),
            "new_name_relations"=>sum(row["diary"]===nothing ? 0 : row["diary"]["new_name_relations"] for row in rows),
            "diary_seconds"=>all(row->row["diary"]!==nothing && row["diary"]["metrics"]!==nothing &&
                haskey(row["diary"]["metrics"],"seconds"),rows) ? sum(row["diary"]["metrics"]["seconds"] for row in rows) : nothing,
            "actors"=>actor_rows))
    end
    (input=input,actors=actors,daily=daily_rows,diaries=diary_rows,
        meetings=[day["symbol_diary_meeting"] for day in result["daily"] if haskey(day,"symbol_diary_meeting")])
end

function comparable_inputs(current,reference)
    normalized=deepcopy(current);baseline=deepcopy(reference)
    for input in (normalized,baseline)
        pop!(input["config"],"days",nothing)
        pop!(input["scene"],"symbol_diary",nothing)
        pop!(input["scene"],"symbol_diary_naming",nothing)
        for key in ("symbol_diary_teacher_api","symbol_diary_meeting_period_days","symbol_diary_meeting_topics_per_actor","symbol_diary_teacher_model",
                "symbol_diary_combinations","symbol_diary_teacher_minutes")
            pop!(input["scene"],key,nothing)
        end
    end
    normalized==baseline
end

function analyze_run(directory;reference=nothing)
    output=abspath(directory)
    current=collect_run(output;require_diaries=true)
    baseline=reference===nothing ? nothing : collect_run(abspath(reference))
    expected_diaries=length(current.actors)*length(current.daily)
    length(current.diaries)==expected_diaries || error("incomplete diary export")
    baseline===nothing || current.actors==baseline.actors || error("reference roster mismatch")
    input_matches=baseline===nothing ? nothing : comparable_inputs(current.input,baseline.input)
    report=Dict("days"=>length(current.daily),"actors"=>current.actors,"diary_count"=>length(current.diaries),
        "reference_run"=>reference===nothing ? nothing : abspath(reference),
        "same_input_except_days_and_diary_flags"=>input_matches,"daily"=>current.daily,
        "same_input_except_experiment_flags"=>input_matches,
        "reference_daily"=>baseline===nothing ? nothing : baseline.daily,
        "definitions"=>Dict("new_name_relations"=>"created_names receipts; a word/ref pair, not group agreement",
            "new_word_forms"=>"distinct spellings among that owner's daily naming receipts",
            "meals"=>"difference of cumulative digestion.eaten from previous day",
            "communication"=>"daily increments of owner alphabet_language counters; spoken/understood sum keys ending _spoken/_understood",
            "runtime"=>"checkpoint performance.jsonl takes precedence over daily snapshot; includes save only in total_seconds",
            "diaries"=>"full diary texts and compact provenance in diaries.json; full semantic annotations in run/result.json",
            "comparison"=>"single fresh run; naming can change later behavior; time difference is not isolated diary overhead"))
    meetings=current.meetings
    report["meetings"]=meetings
    report["minutes"]=[Dict("day"=>meeting["day"],"report"=>meeting["teacher_minutes"])
        for meeting in meetings if haskey(meeting,"teacher_minutes")]
    report["revised_diary_count"]=count(row->row["revised_text"]!=row["text"],current.diaries)
    analysis=joinpath(output,"analysis");mkpath(analysis)
    write(joinpath(analysis,"report.json"),JSON3.write(report))
    write(joinpath(analysis,"diaries.json"),JSON3.write(Dict("run"=>output,"diary_count"=>length(current.diaries),"rows"=>current.diaries)))
    if !isempty(meetings)
        write(joinpath(analysis,"meetings.json"),JSON3.write(meetings))
        open(joinpath(analysis,"meetings.md"),"w") do io
            println(io,"# 日記の発表合意会\n\n教官APIは公開特徴への呼び名を提案。本人の確認が揃った議題だけ採用する。\n")
            for meeting in meetings
                println(io,"## ",meeting["day"],"日目\n\n状態：",meeting["status"],"。\n")
                api=meeting["api"]
                api===nothing || println(io,"API試行：",api["attempts"],"、キャッシュ：",api["cache_hit"],"、usage：`",JSON3.write(api["usage"]),"`。\n")
                if haskey(meeting,"teacher_minutes")
                    minutes=meeting["teacher_minutes"]
                    println(io,"観察者用議事録：",minutes["status"],"、API試行：",minutes["attempts"],"、usage：`",JSON3.write(minutes["usage"]),"`。\n")
                end
                for topic in meeting["topics"]
                    println(io,"- 公開特徴 `",JSON3.write(topic["descriptor"]),"` → **",get(topic,"word",nothing),"**（",topic["status"],"）")
                    println(io,"  参加者判断：`",JSON3.write(topic["participants"]),"`。採用：",join(topic["adopted_by"],", "),"。\n")
                end
                meeting["status"]=="unavailable" && println(io,"提案取得を保留：`",JSON3.write(api),"`。\n")
            end
        end
    end
    if !isempty(report["minutes"])
        open(joinpath(analysis,"minutes.md"),"w") do io
            println(io,"# 教官会議の議事録一覧\n\n各会議後の観察者用要約。本人の発言や学習入力ではありません。\n")
            for entry in report["minutes"]
                minutes=entry["report"]
                println(io,"## ",entry["day"],"日目\n\n作成状態：",minutes["status"],"。\n")
                if minutes["status"]=="validated"
                    relative=replace(relpath(joinpath(minutes["output_dir"],"minutes.md"),analysis),'\\'=>'/')
                    println(io,"[事実表と議事録の原本](<",relative,">)\n")
                    println(io,minutes["minutes"]["summary"],"\n")
                    for topic in minutes["minutes"]["topics"]
                        println(io,"- ",something(topic["word"],"提案なし"),"（",topic["status"],"）：",topic["note"])
                    end
                    println(io)
                else
                    println(io,"記録：`",get(minutes,"reason",nothing),"`。生活・会議の結果を変更しません。\n")
                end
            end
        end
    end
    open(joinpath(analysis,"diaries.md"),"w") do io
        println(io,"# 通常LW：日記全文（",length(current.diaries),"件）\n")
        println(io,"本文は本人の記憶から取り出した記号の断片。未命名の記憶には暫定の本人語を付ける。文法・出来事・他者の意味を補わず、合意を自動成立させない。\n")
        println(io,"日末に保持している記号使用・最終実食・行動結果の代表記憶の抜粋であり、一日の全経験ではない。空欄は出来事がなかったことを意味しない。日付・ID・件数・由来は観察者注記。\n")
        isempty(meetings) || println(io,"合意を本人が採用した表現は、共通名（当時の呼び名）で表示。原文も各欄に保持し、経験の内容は書き換えない。\n")
        for diary in current.diaries
            summary=diary["summary"]
            println(io,"## ",diary["day"],"日目 / ",diary["actor"],"\n")
            println(io,"状態：",summary["status"],"。断片 ",summary["entry_count"],"、新規の語と参照の関係 ",summary["new_name_relations"],
                "、新語形 ",summary["new_word_forms"],"、有効語彙 ",summary["active_word_count"],"、未表現 ",summary["unexpressed_count"],"。\n")
            diary_display=diary["revised_text"]
            isempty(diary_display) ? println(io,"本文：空欄。\n") : println(io,"```text\n",diary_display,"\n```\n")
            diary_display==diary["text"] || println(io,"<details><summary>当時の原文</summary>\n\n```text\n",diary["text"],"\n```\n\n</details>\n")
            if !isempty(diary["created_names"])
                println(io,"今回付けた呼び名：",join(unique(String(row["word"]) for row in diary["created_names"]),"、"),"。本人の暫定名であり共有合意ではない。\n")
            end
        end
    end
    open(joinpath(analysis,"report.md"),"w") do io
        println(io,"# 日記を有効にした通常LW：",length(current.daily),"日集計\n")
        println(io,"日記 ",length(current.diaries),"件を diaries.md / diaries.json に保存。本文の省略なし。詳しい意味候補と合意根拠は run/result.json。\n")
        baseline===nothing || println(io,"比較元：`",abspath(reference),"`。日数と日記・会議の実験フラグを除く入力一致：",input_matches,"。\n")
        println(io,"日別時間は日末処理・保存を含む。日記処理秒はその内数。新しい語が後の行動を変え得るため、比較元との差を日記だけの費用としない。\n")
        println(io,"| 日 | 合計秒 | 比較元秒 | 日記秒 | 食事 / 比較元 | 発話 / 比較元 | 理解 / 比較元 | 新規命名関係 |")
        println(io,"| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
        for day in current.daily
            reference_day=baseline===nothing || day["day"]>length(baseline.daily) ? nothing : baseline.daily[day["day"]]
            performance=day["performance"]
            reference_performance=reference_day===nothing ? nothing : reference_day["performance"]
            total=performance===nothing ? nothing : get(performance,"total_seconds",nothing)
            reference_total=reference_performance===nothing ? nothing : get(reference_performance,"total_seconds",nothing)
            comparisons=[format_number(day[key];digits=0)*" / "*format_number(reference_day===nothing ? nothing : reference_day[key];digits=0)
                for key in ("meals","spoken","understood")]
            println(io,"| ",day["day"]," | ",format_number(total)," | ",format_number(reference_total)," | ",format_number(day["diary_seconds"];digits=4),
                " | ",join(comparisons," | ")," | ",day["new_name_relations"]," |")
        end
        println(io,"\n## 個体別の食事・会話・新語\n")
        println(io,"食事は digestion.eaten の日差分。発話・理解は本人の言語カウンタの日差分で、同じやり取りを参加者間で重複して数える場合がある。\n")
        println(io,"| 日 | 個体 | 食事 | 発話 | 理解 | 新規命名関係 / 語形 | 有効語彙 | 生存 | 身体エネルギー |")
        println(io,"| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | ---: |")
        for day in current.daily,actor in current.actors
            row=day["actors"][actor];diary=row["diary"]
            println(io,"| ",day["day"]," | ",actor," | ",format_number(row["meals"];digits=0)," | ",row["spoken"]," | ",row["understood"],
                " | ",diary["new_name_relations"]," / ",diary["new_word_forms"]," | ",diary["active_word_count"]," | ",row["alive"],
                " | ",format_number(row["body_energy"])," |")
        end
        println(io,"\n日別・個体別の行動、全言語カウンタ、在庫、身体、比較元の同指標は report.json。新語数を経験の学習量や合意語数と同一視しない。")
    end
    println("Diary analysis written: ",analysis)
    report
end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (1,2) || error("RUN_DIRECTORY [REFERENCE_RUN_DIRECTORY]")
    DiaryLWAnalysis.analyze_run(ARGS[1];reference=length(ARGS)==2 ? ARGS[2] : nothing)
end
