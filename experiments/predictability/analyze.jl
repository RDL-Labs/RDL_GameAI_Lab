module PredictabilityRunAnalysis
using JSON3, Statistics

dict_read(path)=JSON3.read(read(path,String),Dict{String,Any})
number_or_missing(row,key)=haskey(row,key) && row[key] isa Real ? row[key] : nothing
format_number(value;digits=2)=value===nothing ? "未計測" : string(round(value;digits))
format_counts(counters)=counters===nothing ? "未計測" : isempty(counters) ? "なし" :
    join((string(key)*"="*string(counters[key]) for key in sort!(collect(keys(counters));by=string)),", ")
function numeric_counters(state)
    state===nothing && return nothing
    snapshot=get(state,"snapshot",state)
    snapshot isa AbstractDict || return nothing
    counters=Dict{String,Any}(string(key)=>value for (key,value) in snapshot if value isa Real && !(value isa Bool))
    for group in ("counters","counts")
        nested=get(snapshot,group,nothing)
        nested isa AbstractDict || continue
        for (key,value) in nested
            value isa Real && !(value isa Bool) && (counters[group*"."*string(key)]=value)
        end
    end
    counters
end
function time_of_day(us,day,day_us)
    # Midnight-ending events belong to the day just executed, not next day 0.
    seconds=(us-(day-1)*day_us)/1e6
    (seconds=seconds,minutes=seconds/60,day_fraction=seconds/(day_us/1e6))
end
function analyze_run(directory;reference=nothing)
    output=abspath(directory)
    input=dict_read(joinpath(output,"input.json"))
    result=dict_read(joinpath(output,"run/result.json"))
    summary=dict_read(joinpath(output,"run/summary.json"))
    actors=String.(input["scene"]["experimental_actor_ids"])
    day_us=input["clock"]["day_us"]
    night_start_seconds=input["clock"]["phase_boundaries_us"][3]/1e6
    night_ticks=Int(day_us/1e6-night_start_seconds)
    daily_rows=Any[]
    action_previous=Dict(actor=>Dict{String,Any}() for actor in actors)
    prediction_previous=Dict(actor=>Dict{String,Any}() for actor in actors)
    prediction_count_keys=("evaluations","start_evaluations","continuation_evaluations",
        "departures","returns","interruptions","learning_updates")
    # The checkpoint is written before its own save duration is known. A resumed
    # result can retain null for that day; the append-only timing file is canonical.
    timing_file=joinpath(output,"checkpoints/performance.jsonl")
    timing_rows=Dict{Int,Any}()
    if isfile(timing_file)
        for line in eachline(timing_file)
            isempty(strip(line)) && continue
            timing=JSON3.read(line,Dict{String,Any})
            haskey(timing,"day") && (timing_rows[Int(timing["day"])]=get(timing,"performance",timing))
        end
    end
    for (day_number,day) in enumerate(result["daily"])
        metrics=get(timing_rows,day_number,get(day,"performance",nothing))
        nighttime=get(day,"night_activity",nothing)
        home=get(day,"home_activity",Dict{String,Any}())
        home_events=get(home,"events",Any[])
        camp_events=get(get(day,"camp_activity",Dict{String,Any}()),"events",Any[])
        actor_rows=Dict{String,Any}()
        for actor in actors
            day_counts=day["counts"][actor]
            delta=Dict(key=>value-get(action_previous[actor],key,0) for (key,value) in day_counts)
            action_previous[actor]=day_counts
            events=[merge(event,Dict("time_of_day"=>time_of_day(event["us"],day_number,day_us)))
                for event in home_events if event["actor"]==actor]
            departures=filter(event->event["kind"]=="departures",events)
            returns=filter(event->event["kind"]=="returns",events)
            unloads=filter(event->event["kind"]=="unload",events)
            camp=[merge(event,Dict("time_of_day"=>time_of_day(event["us"],day_number,day_us)))
                for event in camp_events if event["actor"]==actor]
            actor_night=nighttime===nothing ? nothing : get(nighttime,actor,nothing)
            if actor_night!==nothing && haskey(actor_night,"inside_ticks") && haskey(actor_night,"outside_ticks")
                actor_night["coverage_ticks"]=actor_night["inside_ticks"]+actor_night["outside_ticks"]
                actor_night["expected_night_ticks"]=night_ticks
                actor_night["coverage_complete"]=actor_night["coverage_ticks"]==night_ticks
            end
            physical=get(get(day,"physical",Dict()),actor,nothing)
            prediction=get(get(day,"predictability",Dict()),actor,nothing)
            prediction_delta=prediction===nothing ? nothing : Dict(key=>prediction[key]-get(prediction_previous[actor],key,0)
                for key in prediction_count_keys if haskey(prediction,key))
            prediction===nothing || (prediction_previous[actor]=prediction)
            actor_rows[actor]=Dict("actions"=>delta,"center_departures"=>departures,"center_returns"=>returns,
                "camp_departures"=>filter(event->event["kind"]=="departure",camp),
                "camp_returns"=>filter(event->event["kind"]=="return",camp),
                "camp_observed"=>haskey(day,"camp_activity"),
                "unloads"=>unloads,"night"=>actor_night,"physical"=>physical,
                "predictability"=>prediction,"prediction_count_delta"=>prediction_delta)
        end
        push!(daily_rows,Dict("day"=>day_number,"performance"=>metrics,"actors"=>actor_rows))
    end
    final_prediction=get(last(result["daily"]),"predictability",Dict())
    learning=Dict(actor=>get(final_prediction,actor,get(result["mb_map"][actor],"predictability",nothing)) for actor in actors)
    learning_counters=Dict(actor=>numeric_counters(learning[actor]) for actor in actors)
    measurement=get(summary,"measurement",nothing)
    reference_summary=reference===nothing ? nothing : dict_read(joinpath(reference,"run/summary.json"))
    reference_measurement=reference_summary===nothing ? nothing : get(reference_summary,"measurement",nothing)
    report=Dict("days"=>length(daily_rows),"actors"=>actors,"day_seconds"=>day_us/1e6,
        "night_start_seconds"=>night_start_seconds,"night_seconds"=>night_ticks,
        "measurement"=>measurement,"reference_measurement"=>reference_measurement,"daily"=>daily_rows,
        "predictability"=>learning,"predictability_counters"=>learning_counters,
        "definitions"=>Dict("center_departure"=>"existing home_activity 1.25 radius crossing; may be movement inside camp",
            "camp_departure"=>"camp_activity departure crossing the runtime camp_inside boundary, including houses",
            "night"=>"tick counters measured by runtime observer; no event interpolation",
            "timing"=>"daily performance supplied by runtime; missing remains missing",
            "comparison"=>"different behavior and source may change total work; unpaired runtime is not isolated optimization gain"))
    mkpath(joinpath(output,"analysis"))
    write(joinpath(output,"analysis/report.json"),JSON3.write(report))
    open(joinpath(output,"analysis/report.md"),"w") do io
        println(io,"# 予測可能性接続版：",length(daily_rows),"日集計\n")
        println(io,"夜は一日内 ",night_start_seconds," 秒から。出発欄は個人宅を含む拠点半径の退出。中心半径1.25の退出はJSONへ別保存する。\n")
        println(io,"| 日 | 演算・日末処理秒 | 保存秒 | 合計秒 | 拠点退出数 | 荷下ろし回数 | 夜間拠点外tick（全個体） | 夜間距離 |")
        println(io,"| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
        for day in daily_rows
            metrics=day["performance"]
            total=metrics===nothing ? nothing : get(metrics,"total_seconds",nothing)
            save=metrics===nothing ? nothing : get(metrics,"checkpoint_seconds",nothing)
            simulation=metrics===nothing ? nothing : get(metrics,"simulation_seconds",nothing)
            rows=collect(values(day["actors"]))
            outside=all(row->row["night"]!==nothing && haskey(row["night"],"outside_ticks"),rows) ? sum(row["night"]["outside_ticks"] for row in rows) : nothing
            distance=all(row->row["night"]!==nothing && haskey(row["night"],"distance"),rows) ? sum(row["night"]["distance"] for row in rows) : nothing
            departures=all(row->row["camp_observed"],rows) ? sum(length(row["camp_departures"]) for row in rows) : nothing
            println(io,"| ",day["day"]," | ",format_number(simulation)," | ",format_number(save)," | ",format_number(total)," | ",
                departures===nothing ? "未計測" : departures," | ",sum(length(row["unloads"]) for row in rows),
                " | ",outside===nothing ? "未計測" : outside," | ",format_number(distance)," |")
        end
        println(io,"\n## 日別・個体別の出発時刻\n")
        println(io,"一日の開始からのシミュレーション秒。実際の拠点境界の退出で、出発候補を考えた時刻とは別。境界の往復も各1回として残す。\n")
        println(io,"| 日 | 個体 | 退出時刻 秒 | 拠点帰還回数 |")
        println(io,"| --- | --- | --- | ---: |")
        for day in daily_rows, actor in actors
            row=day["actors"][actor]
            departures=row["camp_departures"]
            timestamps=!row["camp_observed"] ? "未計測" : isempty(departures) ? "なし" : join(
                (format_number(event["time_of_day"].seconds;digits=0)*
                 (event["time_of_day"].seconds>=night_start_seconds ? "（夜）" : "") for event in departures),", ")
            returns=row["camp_observed"] ? string(length(row["camp_returns"])) : "未計測"
            println(io,"| ",day["day"]," | ",actor," | ",timestamps," | ",returns," |")
        end
        println(io,"\n## 夜間の行動と認知状態\n")
        println(io,"行動欄は通常・集中時の選択行動、認知省略中はsleep/house_idle等のゲート名。認知欄と同じtickを含むため両者を足さない。位置はtick終了時の拠点内外。\n")
        println(io,"| 日 | 個体 | 行動回数 | 認知状態tick | 拠点内 / 外tick | 距離 | 全夜計測 |")
        println(io,"| --- | --- | --- | --- | --- | ---: | --- |")
        for day in daily_rows, actor in actors
            row=day["actors"][actor]["night"]
            actions=row===nothing ? nothing : get(row,"counts",nothing)
            cognition=row===nothing ? nothing : get(row,"cognition",nothing)
            inside=row===nothing ? nothing : get(row,"inside_ticks",nothing)
            outside=row===nothing ? nothing : get(row,"outside_ticks",nothing)
            distance=row===nothing ? nothing : get(row,"distance",nothing)
            coverage=row===nothing || !haskey(row,"coverage_complete") ? "未計測" : row["coverage_complete"] ? "一致" : "不足/超過"
            println(io,"| ",day["day"]," | ",actor," | ",format_counts(actions)," | ",format_counts(cognition),
                " | ",format_number(inside;digits=0)," / ",format_number(outside;digits=0),
                " | ",format_number(distance)," | ",coverage," |")
        end
        println(io,"\n## 予測・学習カウンタ\n")
        println(io,"状態の数値項目を名称ごとに記載。恐怖、H、経験件数、選択回数は異なる指標。詳細な試行・予測記録はJSONに保存する。\n")
        println(io,"| 個体 | 保存された数値項目 |")
        println(io,"| --- | --- |")
        for actor in actors
            println(io,"| ",actor," | ",format_counts(learning_counters[actor])," |")
        end
        println(io,"\n日別の増分。予測側のdepartures/returnsは本人の観測で始めた試行・帰還であり、世界側の拠点境界カウンタと同一ではない。\n")
        println(io,"| 日 | 個体 | 当日の予測・学習件数 |")
        println(io,"| --- | --- | --- |")
        for day in daily_rows, actor in actors
            println(io,"| ",day["day"]," | ",actor," | ",format_counts(day["actors"][actor]["prediction_count_delta"])," |")
        end
        println(io,"\n## 計測範囲\n")
        if measurement!==nothing
            println(io,"run_integrated：",format_number(measurement["call_seconds"]),"秒、累積割当 ",
                format_number(measurement["allocated_bytes"]/1e9)," GB、GC ",format_number(measurement["gc_seconds"]),"秒。")
            println(io,"コンパイルと日次保存を含み、最終JSON書き出しを除く。累積割当は同時使用量ではない。")
        end
        if reference_measurement!==nothing
            println(io,"\n旧実行の参考時間：",format_number(reference_measurement["call_seconds"]),"秒。照明・経験・行動条件が異なり、夜間の同じtick集計もないため改善率を算出しない。")
        end
        println(io,"\n日別・個体別の時刻、実行行動、身体、夜間ゲートと学習記録は report.json。")
        println(io,"通常生活の単発試験で、旧実行との時間差を新機能だけの費用や改善率とはしない。")
    end
    println("Analysis written: ",joinpath(output,"analysis/report.json"))
    report
end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (1,2) || error("RUN_DIRECTORY [REFERENCE_RUN_DIRECTORY]")
    PredictabilityRunAnalysis.analyze_run(ARGS[1];reference=length(ARGS)==2 ? ARGS[2] : nothing)
end
