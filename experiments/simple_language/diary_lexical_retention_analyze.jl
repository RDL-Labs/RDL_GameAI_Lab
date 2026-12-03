# Observer-only analysis of saved normal-LW diary/lexical snapshots.
# No simulation include, API request, naming, or change to a saved owner memory.
module DiaryLexicalRetentionAnalysis
using JSON3

function lexical_memory(day, actor)
    get(get(get(get(day["incidental_items"][actor], "alphabet_language", Dict()),
        "symbol_mb", Dict()), "memory", Dict()), "words", nothing) === nothing &&
        error("daily owner lexical snapshot missing: $actor")
    day["incidental_items"][actor]["alphabet_language"]["symbol_mb"]["memory"]
end

function lexical_link(memory, word, ref)
    node = get(memory["words"], word, nothing)
    node === nothing ? nothing : get(node["links"], ref, nothing)
end

function link_state(memory, word, ref)
    link = lexical_link(memory, word, ref)
    link === nothing && return Dict("present"=>false, "active"=>false,
        "support"=>nothing, "used_since_sleep"=>false)
    Dict("present"=>true,
        "active"=>get(link,"active",true) && link["support"]>0,
        "support"=>link["support"], "used_since_sleep"=>get(link,"used_since_sleep",false))
end

function sleep_reviews(memory)
    forgetting = get(memory,"forgetting",nothing)
    forgetting === nothing ? 0 : Int(forgetting["reviews"])
end

function selected_expressions(diary)
    selections = Dict{Tuple{String,String},Any}()
    for entry in diary["entries"], annotation in entry["annotations"]
        expression = String(annotation["expression"])
        meaning_ref = String(get(annotation,"meaning_ref",annotation["ref"]))
        components = sort!(unique([(String(term["word"]),String(term["ref"]))
            for term in annotation["terms"]]))
        isempty(components) && error("written expression lacks captured component references")
        key = (expression,meaning_ref)
        haskey(selections,key) && selections[key] != components &&
            error("same expression/meaning has differing captured components")
        selections[key] = components
    end
    selections
end

function longest_streak(days)
    isempty(days) && return 0
    longest = 1; current = 1
    for index in 2:length(days)
        current = days[index] == days[index-1]+1 ? current+1 : 1
        longest = max(longest,current)
    end
    longest
end

function analyze_document(result; run="", output=nothing)
    daily = result["daily"]
    isempty(daily) && error("no completed days")
    actors = sort!(String.(collect(keys(daily[1]["symbol_diary"]))))
    report = Dict{String,Any}("run"=>run,"days"=>length(daily),"actors"=>Dict(),
        "scope"=>"Original diary annotations and daily owner lexical snapshots; no revised text inferred as actual use.",
        "limitations"=>[
            "Day-end snapshots include intervening speech, perception, meetings and new writing; they are not exact immediately-after-sleep measurements.",
            "A positive next-review check means the recorded word/ref remained active at the first later day-end with a higher completed sleep-review count.",
            "Never written does not mean never spoken/heard; daily bounded receipts cannot prove absence of all other uses.",
            "The last written day, or an owner without later completed sleep, is pending rather than a successful future-sleep check.",
            "Keeping a word/ref active does not prove that a composed phrase was later chosen or that its meaning is objectively correct."])
    for actor in actors
        memories = [lexical_memory(day,actor) for day in daily]
        reviews = sleep_reviews.(memories)
        written_days = Dict{Tuple{String,String},Vector{Int}}()
        compound_days = Dict{Tuple{String,String},Set{Int}}()
        expression_days = Dict{Tuple{String,String},Vector{Int}}()
        day_rows = Any[]; followups = Any[]
        marked_checks = 0; marked_failures = 0
        for day_number in eachindex(daily)
            diary = daily[day_number]["symbol_diary"][actor]
            selections = selected_expressions(diary)
            selected_links = Set{Tuple{String,String}}()
            for ((expression,meaning_ref), components) in selections
                push!(get!(() -> Int[],expression_days,(expression,meaning_ref)),day_number)
                for component in components
                    push!(selected_links,component)
                    if length(split(expression))>1
                        push!(get!(() -> Set{Int}(),compound_days,component),day_number)
                    end
                end
            end
            next_review = findfirst(index -> reviews[index]>reviews[day_number],
                (day_number+1):length(daily))
            next_review_day = next_review === nothing ? nothing : day_number+next_review
            use_applied = get(diary,"vocabulary_use_applied",nothing)
            for (word,ref) in sort!(collect(selected_links))
                push!(get!(() -> Int[],written_days,(word,ref)),day_number)
                initial = link_state(memories[day_number],word,ref)
                if use_applied === true
                    marked_checks += 1
                    initial["active"] && initial["used_since_sleep"] || (marked_failures += 1)
                end
                following = next_review_day === nothing ? nothing : link_state(memories[next_review_day],word,ref)
                push!(followups,Dict("write_day"=>day_number,"word"=>word,"ref"=>ref,
                    "vocabulary_use_applied"=>use_applied,"written_state"=>initial,
                    "sleep_reviews_at_write"=>reviews[day_number],"next_review_day"=>next_review_day,
                    "sleep_reviews_at_followup"=>next_review_day===nothing ? nothing : reviews[next_review_day],
                    "followup_state"=>following,
                    "support_decreased"=>following===nothing || following["support"]===nothing || initial["support"]===nothing ?
                        nothing : following["support"]<initial["support"]))
            end
            active_links = sum(count(link -> get(link,"active",true) && link["support"]>0,
                values(node["links"])) for node in values(memories[day_number]["words"]);init=0)
            push!(day_rows,Dict("day"=>day_number,"sleep_reviews"=>reviews[day_number],
                "vocabulary_use_applied"=>use_applied,"written_links"=>length(selected_links),
                "expressions"=>length(selections),"compound_expressions"=>count(key->length(split(key[1]))>1,keys(selections)),
                "active_links"=>active_links,"status"=>get(diary,"status","written")))
        end
        link_rows = Any[]
        for ((word,ref), days) in sort!(collect(written_days);by=first)
            history = [merge(Dict("day"=>index,"sleep_reviews"=>reviews[index],
                "written"=>index in days),link_state(memories[index],word,ref)) for index in eachindex(daily)]
            push!(link_rows,Dict("word"=>word,"ref"=>ref,"written_days"=>days,
                "compound_written_days"=>sort!(collect(get(compound_days,(word,ref),Set{Int}()))),
                "longest_daily_writing_streak"=>longest_streak(days),"final"=>history[end],"history"=>history))
        end
        never_written = Any[]
        # This group starts from day 1, rather than treating late-created words as
        # if they had the same number of opportunities to decay.
        for (word,node) in memories[1]["words"], (ref,link) in node["links"]
            key = (String(word),String(ref))
            haskey(written_days,key) && continue
            initial = link_state(memories[1],key...)
            initial["active"] || continue
            push!(never_written,Dict("word"=>word,"ref"=>ref,"initial"=>initial,
                "final"=>link_state(memories[end],key...)))
        end
        checked = filter(row->row["followup_state"]!==nothing,followups)
        report["actors"][actor] = Dict("daily"=>day_rows,"links"=>link_rows,
            "expressions"=>[Dict("expression"=>key[1],"meaning_ref"=>key[2],"written_days"=>days)
                for (key,days) in sort!(collect(expression_days);by=first)],
            "next_sleep_followups"=>followups,"initial_links_never_written"=>never_written,
            "summary"=>Dict("unique_written_links"=>length(link_rows),
                "unique_written_expressions"=>length(expression_days),
                "unique_compound_expressions"=>count(key->length(split(key[1]))>1,keys(expression_days)),
                "days_with_recorded_writing"=>count(row->row["vocabulary_use_applied"]===true,day_rows),
                "days_without_writing_field"=>count(row->row["vocabulary_use_applied"]===nothing,day_rows),
                "write_mark_checks"=>marked_checks,"write_mark_failures"=>marked_failures,
                "next_sleep_checks"=>length(checked),
                "next_sleep_active"=>count(row->row["followup_state"]["active"],checked),
                "next_sleep_inactive"=>count(row->!row["followup_state"]["active"],checked),
                "next_sleep_support_decreased"=>count(row->row["support_decreased"]===true,checked),
                "pending_next_sleep"=>length(followups)-length(checked),
                "written_links_active_final"=>count(row->row["final"]["active"],link_rows),
                "initial_never_written_links"=>length(never_written),
                "initial_never_written_inactive_final"=>count(row->!row["final"]["active"],never_written)))
    end
    if output !== nothing
        mkpath(output)
        write(joinpath(output,"lexical_retention.json"),JSON3.write(report))
        open(joinpath(output,"lexical_retention.md"),"w") do io
            println(io,"# 日記の語と構成語の保持\n\n",length(daily),"日。原文注記の word/ref を追跡し、改訂表示は執筆として数えない。\n")
            println(io,"|個体|書いた関係|複合表現|使用印確認/不一致|次の睡眠後 確認/有効/無効|睡眠待ち|最終有効|初日から未執筆/最終無効|\n|---|---:|---:|---:|---:|---:|---:|---:|")
            for actor in actors
                summary = report["actors"][actor]["summary"]
                println(io,"|",actor,"|",summary["unique_written_links"],"|",summary["unique_compound_expressions"],"|",
                    summary["write_mark_checks"]," / ",summary["write_mark_failures"],"|",
                    summary["next_sleep_checks"]," / ",summary["next_sleep_active"]," / ",summary["next_sleep_inactive"],"|",
                    summary["pending_next_sleep"],"|",summary["written_links_active_final"],"|",
                    summary["initial_never_written_links"]," / ",summary["initial_never_written_inactive_final"],"|")
            end
            println(io,"\n次の睡眠後は、睡眠整理回数が増えた最初の日末で確認する。睡眠直後の値ではなく、途中の発話・聴取・会議学習を含む。最終日に書いた語など、後続睡眠がないものは未確認。未執筆の語も他の場面で使われ得る。\n")
            for actor in actors
                println(io,"## ",actor,"：繰り返し使った構成語\n")
                candidates = filter(row->!isempty(row["compound_written_days"]),report["actors"][actor]["links"])
                sort!(candidates;by=row->(-length(row["compound_written_days"]),row["word"],row["ref"]))
                for row in Iterators.take(candidates,12)
                    println(io,"- `",row["word"],"`：構成語として",length(row["compound_written_days"]),"日、執筆最長連続",row["longest_daily_writing_streak"],
                        "日。最終有効=",row["final"]["active"],"、support=",row["final"]["support"],"。`",row["ref"],"`")
                end
                isempty(candidates) && println(io,"構成語の実使用なし。")
                println(io)
            end
        end
    end
    report
end

function analyze_run(run; output=joinpath(run,"analysis"))
    result_path = joinpath(run,"run/result.json")
    isfile(result_path) || error("final result missing; wait for completion or supply an already saved daily document")
    result = JSON3.read(read(result_path,String))
    analyze_document(result;run=abspath(run),output)
end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (1,2) || error("usage: diary_lexical_retention_analyze.jl RUN [OUTPUT_DIR]")
    report = DiaryLexicalRetentionAnalysis.analyze_run(ARGS[1];output=length(ARGS)==2 ? ARGS[2] : joinpath(ARGS[1],"analysis"))
    println(DiaryLexicalRetentionAnalysis.JSON3.write(Dict("days"=>report["days"],"actors"=>Dict(actor=>row["summary"] for (actor,row) in report["actors"]))))
end
