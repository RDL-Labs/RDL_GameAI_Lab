# Retention-only counterfactual on copied owner memories. This never advances
# the world, synthesizes observations, reruns a conversation or predicts trades.
# Native checkpoints own Main types; load the native definitions in that same
# namespace. Iterate the checkpoint roster, never the default three-actor IDS.
using JSON3, Serialization, SHA, Dates
isdefined(@__MODULE__,:symbol_sleep_forget!) ||
    include(joinpath(@__DIR__,"../../integrations/lightweight_julia/native.jl"))

const RETENTION_COMPARISON_RATES=(.8,.9,.95)
const RETENTION_COMPARISON_CONCEPTS=Tuple(term.concept for term in SOCIAL_VOCABULARY_TRAINING_TERMS)
retention_comparison_bytes(value)=begin io=IOBuffer();serialize(io,value);take!(io) end
retention_comparison_hash(value)=bytes2hex(sha256(retention_comparison_bytes(value)))
retention_comparison_memory(state)=state["symbol_mb_language"]["memory"]

# Match the normal sleep adapter's OFF gate and agreement retirement after the
# parameterized core review. Skip only the adapter's unrelated diagnostic log.
function retention_comparison_review!(state,day,now;retention,enabled=true)
    enabled && state!==nothing && configured_symbol_mb_enabled(state) || return nothing
    review=symbol_sleep_forget!(retention_comparison_memory(state),day;retention)
    closed=review.applied ? configured_symbol_agreement_forget!(state,review.forgotten;now) : 0
    merge(review,(agreements_closed=closed,))
end

function retention_comparison_protected(memory)
    (targets=retention_comparison_hash(memory["targets"]),
        rng=retention_comparison_hash(memory["rng"]),
        loops=Dict(word=>retention_comparison_hash(node["loop"]) for (word,node) in memory["words"]),
        phrases=retention_comparison_hash(get(memory,"phrase_nodes",D())),
        compositions=retention_comparison_hash(get(memory,"compositions",D())),
        pending=retention_comparison_hash(memory["pending"]),
        completed=retention_comparison_hash(memory["completed"]))
end

function retention_comparison_snapshot(state,day)
    memory=retention_comparison_memory(state);concepts=D()
    for concept in RETENTION_COMPARISON_CONCEPTS
        ref=configured_social_training_ref(state,concept)
        expression=ref===nothing ? nothing : configured_symbol_mb_known_expression(state,ref)
        relations=Any[]
        if ref!==nothing
            for word in sort!(collect(keys(memory["words"])))
                link=get(memory["words"][word]["links"],ref,nothing)
                link===nothing && continue
                push!(relations,(word=word,support=link["support"],active=symbol_link_active(link),
                    used_since_sleep=get(link,"used_since_sleep",false)))
            end
        end
        concepts[concept]=D("ref"=>ref,"known"=>expression!==nothing,"expression"=>expression,
            "relations"=>relations)
    end
    D("day"=>day,"known_count"=>count(row->row["known"],values(concepts)),
        "concept_count"=>length(RETENTION_COMPARISON_CONCEPTS),"concepts"=>concepts)
end

function retention_comparison_owner(original;retention,start_day=5,reviews=25,use_every=0,day_us=17_280_000_000)
    reviews>=0 && use_every>=0 || error("invalid review/use count")
    before=retention_comparison_hash(original)
    state=deepcopy(original);memory=retention_comparison_memory(state)
    protected=retention_comparison_protected(memory)
    rows=Any[retention_comparison_snapshot(state,start_day)]
    initial_forgetting=deepcopy(get(memory,"forgetting",nothing))
    applied_reviews=0;marks=Any[];first_inactive_relations=Any[]
    first_unknown=D(concept=>nothing for concept in RETENTION_COMPARISON_CONCEPTS)
    initial_known=D(concept=>rows[1]["concepts"][concept]["known"] for concept in RETENTION_COMPARISON_CONCEPTS)
    for index in 1:reviews
        day=start_day+index
        # Separate authored use scenario, not replay of this run's real behavior.
        # It can mark an existing live expression only; inactive names stay lost.
        if use_every>0 && index%use_every==0
            for concept in ("request","offer")
                ref=configured_social_training_ref(state,concept)
                expression=ref===nothing ? nothing : configured_symbol_mb_known_expression(state,ref)
                marked=expression!==nothing && symbol_mark_used!(memory,expression,ref;
                    source="retention-fixture:$(state["actor"]):$day:$concept",role="spoken",now=day*day_us)
                push!(marks,(day=day,concept=concept,expression=expression,marked=marked))
            end
        end
        review=retention_comparison_review!(state,day,day*day_us;retention)
        review===nothing && error("comparison requires an enabled owner lexical memory")
        applied_reviews+=review.applied
        for relation in review.forgotten
            concept=findfirst(name->configured_social_training_ref(state,name)==relation.ref,RETENTION_COMPARISON_CONCEPTS)
            concept===nothing || push!(first_inactive_relations,(day=day,
                concept=RETENTION_COMPARISON_CONCEPTS[concept],word=relation.word,ref=relation.ref))
        end
        row=retention_comparison_snapshot(state,day)
        row["review"]=(applied=review.applied,decayed=review.decayed,retained=review.retained,
            pending=review.pending,forgotten_count=length(review.forgotten),
            agreements_closed=review.agreements_closed)
        push!(rows,row)
        for concept in RETENTION_COMPARISON_CONCEPTS
            initial_known[concept] && !row["concepts"][concept]["known"] && first_unknown[concept]===nothing &&
                (first_unknown[concept]=day)
        end
    end
    invariants=(original_unchanged=retention_comparison_hash(original)==before,
        protected_unchanged=retention_comparison_protected(memory)==protected)
    invariants.original_unchanged && invariants.protected_unchanged || error("retention changed protected state")
    (owner=String(state["actor"]),retention=retention,use_every=use_every,
        start_day=start_day,reviews=reviews,applied_reviews=applied_reviews,
        initial_forgetting=initial_forgetting,initial_known=initial_known,
        first_unknown_day=first_unknown,first_inactive_relations=first_inactive_relations,
        use_marks=marks,daily=rows,invariants=invariants)
end

function symbol_retention_comparison(checkpoint_path,output;reviews=25)
    ispath(output) && error("fresh output directory required")
    checkpoint_path=abspath(checkpoint_path);output=abspath(output)
    checkpoint_sha=bytes2hex(sha256(read(checkpoint_path)))
    input_path=joinpath(dirname(dirname(checkpoint_path)),"input.json")
    input_spec=JSON3.read(read(input_path,String),D)
    day_us=Int(input_spec["clock"]["day_us"])
    checkpoint=deserialize(checkpoint_path)
    owners=checkpoint.state[:incidental_items]
    actors=sort!(String.(collect(keys(owners))))
    cases=Any[]
    for use_every in (0,5),retention in RETENTION_COMPARISON_RATES,actor in actors
        push!(cases,retention_comparison_owner(owners[actor];retention,
            start_day=checkpoint.day,reviews,use_every,day_us))
    end
    bytes2hex(sha256(read(checkpoint_path)))==checkpoint_sha || error("source checkpoint changed")
    report=(generated_utc=string(Dates.now(Dates.UTC)),julia=string(VERSION),
        source_checkpoint=checkpoint_path,source_sha256=checkpoint_sha,
        source_day=checkpoint.day,source_input=input_path,day_us=day_us,
        actors=actors,normal_roster_used=false,
        current_default=SYMBOL_FORGETTING_RULES,
        scope="Copied owner lexical memories; $reviews completed sleep reviews; no world, perception, new learning or conversational resimulation.",
        agreements="Retired owner name agreements are synchronized after every applied core review, as in the normal sleep adapter.",
        initial_flags="Existing used_since_sleep and pending interpretations are preserved from the checkpoint.",
        use_fixture="Separate scenario: every fifth review, mark already-known request/offer expressions as spoken; no inactive relation is revived.",
        minimum_support=SYMBOL_FORGETTING_RULES.minimum_support,cases=cases)
    mkpath(output)
    open(joinpath(output,"comparison.json"),"w") do io;JSON3.pretty(io,report);end
    summaries=Any[]
    for use_every in (0,5),retention in RETENTION_COMPARISON_RATES
        matching=filter(row->row.use_every==use_every && row.retention==retention,cases)
        push!(summaries,(use_every=use_every,retention=retention,
            initially_known=sum(first(row.daily)["known_count"] for row in matching),
            finally_known=sum(last(row.daily)["known_count"] for row in matching),
            agreements_closed=sum(sum(day["review"].agreements_closed for day in row.daily[2:end];init=0) for row in matching),
            owners=[(owner=row.owner,initial=first(row.daily)["known_count"],
                final=last(row.daily)["known_count"],first_unknown_day=row.first_unknown_day) for row in matching]))
    end
    summary=(generated_utc=report.generated_utc,julia=report.julia,
        source_checkpoint=checkpoint_path,source_sha256=checkpoint_sha,
        source_day=checkpoint.day,source_input=input_path,day_us=day_us,
        actors=actors,reviews=reviews,current_default=SYMBOL_FORGETTING_RULES,
        scope=report.scope,initial_flags=report.initial_flags,agreements=report.agreements,
        use_fixture=report.use_fixture,results=summaries,
        invariants=(source_checkpoint_unchanged=true,
            copied_owners_original_unchanged=all(row.invariants.original_unchanged for row in cases),
            targets_loops_H_predictions_RNG_pending_completed_unchanged=all(row.invariants.protected_unchanged for row in cases),
            all_requested_reviews_applied=all(row.applied_reviews==reviews for row in cases)))
    open(joinpath(output,"summary.json"),"w") do io;JSON3.pretty(io,summary);end
    open(joinpath(output,"comparison.md"),"w") do io
        println(io,"# 語彙の保持率：保存状態からの局所比較\n")
        println(io,"",checkpoint.day,"日末の本人記憶のコピーへ、",reviews,"回の睡眠整理だけを適用。通常生活や会話の再シミュレーションではありません。新しい観測・学習はなし。保存時の使用印と未解決解釈は維持しています。語との関係が失効した合意も、通常処理と同じく同期して閉じています。\n")
        println(io,"無使用と、5回ごとに既知のrequest/offerのみ使用印を付ける仮設定を分けています。\n")
        println(io,"| 使用条件 | 保持率 | 個体 | 初期既知 / 7 | 25回後 / 7 | 初めて表現を失った日（概念） |")
        println(io,"| --- | ---: | --- | ---: | ---: | --- |")
        for row in cases
            losses=join(["$concept:$(row.first_unknown_day[concept])" for concept in RETENTION_COMPARISON_CONCEPTS
                if row.first_unknown_day[concept]!==nothing],", ")
            println(io,"| ",row.use_every==0 ? "新しい使用なし" : "5回ごとrequest/offer使用印",
                " | ",row.retention," | ",row.owner," | ",first(row.daily)["known_count"]," | ",
                last(row.daily)["known_count"]," | ",isempty(losses) ? "なし" : losses," |")
        end
        println(io,"\n不活性化した個別の語/ref、各日の支持、実施review数と使用印はcomparison.jsonに保存。targets、各語/複合語のHと予測履歴、RNG、pending/completedは不変を確認。元保存ファイルも変更していません。")
    end
    println(JSON3.write((output=output,actors=actors,cases=length(cases),
        summary=[(owner=row.owner,retention=row.retention,use_every=row.use_every,
            initial=first(row.daily)["known_count"],final=last(row.daily)["known_count"],
            first_unknown_day=row.first_unknown_day) for row in cases])))
    report
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("CHECKPOINT NEW_OUTPUT_DIRECTORY")
    symbol_retention_comparison(ARGS[1],ARGS[2])
end
