using JSON3, Serialization
include(joinpath(@__DIR__,"../../src/lw/LW.jl"))
isdefined(LW,:configured_social_training_setup!) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/social_vocabulary_training.jl"))
include("social_vocabulary_training_fixture.jl")
include("social_vocabulary_trade_probe.jl")

function social_training_report(directory=@__DIR__)
    short=social_training_fixture(;days=3)
    full=social_training_fixture(;days=5)
    # The clock advances between authored lessons. This is not a life-loop run.
    course_seconds=@elapsed begin
        social_training_run!(short)
        social_training_run!(full)
    end
    learned=Dict(actor=>Dict(concept=>LW.configured_symbol_mb_known_expression(full.states[actor],ref)
        for (concept,ref) in full.states[actor]["social_vocabulary_training"]["refs"])
        for actor in full.learners)
    probes=Any[]
    probe_seconds=@elapsed for scenario in ("reciprocal","unfavorable","unavailable"),seed in 1:8
        push!(probes,social_vocabulary_trade_probe(full.states,full.world;
            proposer=full.learners[1],responder=full.learners[2],seed,
            now=5*SVT_FIXTURE_RULES.day_us,scenario))
    end
    summary=Dict(scenario=>Dict(status=>count(probe->probe["scenario"]==scenario && probe["status"]==status,probes)
        for status in sort!(unique(probe["status"] for probe in probes if probe["scenario"]==scenario)))
        for scenario in ("reciprocal","unfavorable","unavailable"))
    result=(scope="local lesson calendar and authored exchange encounters; not a full LW life simulation",
        starting_commit="e9d8e04",julia=string(VERSION),threads=Threads.nthreads(),api_used=false,
        teacher=full.teacher,learners=full.learners,camp_name=SVT_FIXTURE_RULES.camp_name,
        fixed="timetable,gestures and semantic projection,joint attention; trade stock/taste/contact/dispatch",
        short_daily=short.daily,full_daily=full.daily,learned=learned,summary=summary,probes=probes,
        course_seconds_including_compilation=course_seconds,probe_seconds_including_compilation=probe_seconds)
    mkpath(directory)
    json_path=joinpath(directory,"social_vocabulary_training_results.json")
    open(json_path,"w") do io;JSON3.pretty(io,result);end
    report_path=joinpath(directory,"social_vocabulary_training_results.md")
    open(report_path,"w") do io
        println(io,"# 拠点名・取引語彙の5日局所研修\n")
        println(io,"独立教官1体＋学習者A/B/C。通常LWの5日生活試験ではなく、教示日程の局所試験。API不使用。\n")
        println(io,"| 日 | 教示発言 | 各学習者の保持語数 |\n| --- | --- | --- |")
        for row in full.daily
            println(io,"| ",row.day," | ",row.frames," | ",join([string(length(row.words[actor])) for actor in full.learners]," / ")," |")
        end
        println(io,"\n3日版は10発言、5日版は28発言。追加教材と復習があるため、日数だけの学習効果比較ではない。\n")
        println(io,"| 意味 | A | B | C |\n| --- | --- | --- | --- |")
        for concept in sort!(collect(keys(learned[first(full.learners)])))
            println(io,"| ",concept," | ",join([learned[actor][concept] for actor in full.learners]," | ")," |")
        end
        println(io,"\n## 覚えた語を使った現物取引\n")
        println(io,"同じ研修後状態のコピーで各条件8 seed。食料・味の経験・接触機会・提示品目は局所設定。語を知ることは受諾を強制しない。\n")
        for scenario in ("reciprocal","unfavorable","unavailable")
            println(io,"- ",scenario,": ",join([status*"="*string(amount) for (status,amount) in sort!(collect(summary[scenario]);by=first)],", "))
        end
        println(io,"\n食品の種類別総量・非負・所有権変化は全ケースで検査。商品と数量は公開提示済みという仮設定で、自由文の文法解析ではない。\n")
        println(io,"相互交換条件seed1の発話列：\n")
        example=first(probes)
        for row in example["utterances"]
            println(io,"- ",row["speaker"]," → ",row["listener"],"：",row["text"],"（相手の解釈：",row["interpreted_concept"],"）")
        end
        println(io,"\n結果：",example["status"],"。受諾候補確率：",round(example["probabilities"]["accept"];digits=4),"。\n")
        println(io,"計測はコンパイル込み：教示比較 ",round(course_seconds;digits=3),"秒、取引24ケース ",round(probe_seconds;digits=3),"秒。生活処理の性能値としては扱わない。\n")
        println(io,"[入力・解釈・勾配・所有変化のJSON](social_vocabulary_training_results.json)")
    end
    println("Report: ",report_path)
    println(JSON3.write(summary))
    result
end

if abspath(PROGRAM_FILE)==(@__FILE__)
    social_training_report(isempty(ARGS) ? (@__DIR__) : only(ARGS))
end
