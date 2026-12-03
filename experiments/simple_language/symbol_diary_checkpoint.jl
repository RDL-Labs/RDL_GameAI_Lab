# Read-only samples from a completed run. No simulation or LLM/API calls.
# Usage: julia --project=. symbol_diary_checkpoint.jl RUN OUTPUT [1,2,10]
using JSON3, Serialization, SHA
length(ARGS) in (2,3) || error("expected RUN OUTPUT [comma-separated days]")
diary_run = abspath(ARGS[1]); diary_output = abspath(ARGS[2])
diary_days = length(ARGS)==3 ? parse.(Int,split(ARGS[3],',')) : [1,2,10]
include(joinpath(diary_run,"source/integrations/lightweight_julia/native.jl"))
# Native checkpoints serialize their types under Main. Keep that module path
# and give the local adapter the same LW-qualified API as the unit fixtures.
const LW = @__MODULE__
include(joinpath(@__DIR__,"symbol_diary.jl"))
diary_input = JSON3.read(read(joinpath(diary_run,"input.json"),String))
diary_day_us = Int(diary_input.clock.day_us)

function diary_retained_uses(state, start_us, end_us)
    # Owner's bounded memory only. These are recalled language uses, NOT a
    # complete day's actions, intentions or a global communication transcript.
    grouped = Dict{Tuple{Int,String,String},Vector{Any}}()
    for record in state["symbol_mb_language"]["memory"]["records"]
        get(record,"event",nothing) in ("name_used","expression_used") || continue
        get(record,"role",nothing)=="written" && continue # Do not narrate a previous export/writing again.
        us = get(record,"us",nothing)
        us isa Integer && start_us <= us < end_us || continue
        key = (Int(us),String(record["source"]),String(record["role"]))
        push!(get!(() -> Any[],grouped,key),record)
    end
    experiences = NamedTuple[]
    for key in sort!(collect(keys(grouped)))
        records = grouped[key]
        expressions = filter(record->record["event"]=="expression_used",records)
        component_refs = Set(String(component.ref) for record in expressions for component in record["components"])
        refs = String[record["ref"] for record in expressions]
        append!(refs,[record["ref"] for record in records if record["event"]=="name_used" && !(record["ref"] in component_refs)])
        push!(experiences,(owner=String(state["actor"]),source=key[2]*":"*key[3],us=key[1],refs=unique(refs)))
    end
    experiences
end

function diary_retained_tastes(state, map, start_us, end_us)
    map["actor"]==state["actor"] || error("taste memory owner")
    memory=state["symbol_mb_language"]["memory"]
    experiences=NamedTuple[]
    for (source,taste) in get(map,"food_taste_experiences",LW.D())
        us=get(taste,"last_us",nothing)
        us isa Integer && start_us <= us < end_us || continue
        refs=sort!([String(ref) for (ref,payload) in memory["targets"] if
            payload isa AbstractDict && source in get(payload,"taste_sources",String[])])
        # No food-kind catalogue fallback and no retroactive vocabulary sync.
        # Last sample time is known; the average liking is NOT this day's feeling.
        isempty(refs) && push!(refs,"unlinked-own-taste:"*String(source))
        push!(experiences,(owner=String(state["actor"]),source="own-taste:"*String(source),us=Int(us),refs=refs))
    end
    experiences
end

mkpath(diary_output)
diary_rows = Any[]
diary_markdown = IOBuffer()
println(diary_markdown,"# 既知語彙だけの日記：保存された本人の記号使用・味の記憶から\n")
println(diary_markdown,"本文は既知語と空白のみ。時刻・人物ID・意味・共有状態は観察者注記。元の状態を変更せず、新語・追加学習・API呼出しなし。\n")
println(diary_markdown,"これは日末に残る最大128件の記号履歴と品目別の最終実食記憶の抜粋で、一日の全経験ではない。空欄は『何もなかった』という意味ではない。初期語彙の一致だけでは拠点合意と扱わない。実食の平均的な好みを、その日の気持ちとして書かない。\n")
for diary_day in diary_days
    diary_path = joinpath(diary_run,"checkpoints/day-"*lpad(diary_day,3,'0')*".jls")
    checkpoint = deserialize(diary_path)
    checkpoint.format=="lw-daily-v1" || error("checkpoint format")
    checkpoint.julia==string(VERSION) || error("checkpoint Julia version")
    checkpoint.code==checkpoint_code_hash() || error("checkpoint frozen code mismatch")
    diary_checkpoint_sha=bytes2hex(sha256(read(diary_path)))
    for actor in IDS
        state = checkpoint.state[:incidental_items][actor]
        experiences = diary_retained_uses(state,(diary_day-1)*diary_day_us,diary_day*diary_day_us)
        append!(experiences,diary_retained_tastes(state,checkpoint.state[:mb_maps][actor],
            (diary_day-1)*diary_day_us,diary_day*diary_day_us))
        # Serialization is compared within this loaded object, not across
        # independent deserializations whose byte ordering may differ.
        before = IOBuffer(); serialize(before,state); before_bytes=take!(before)
        diary = SymbolDiary.diary_readout(state,experiences;
            start_us=(diary_day-1)*diary_day_us,end_us=diary_day*diary_day_us)
        after = IOBuffer(); serialize(after,state)
        take!(after)==before_bytes || error("diary changed owner state")
        push!(diary_rows,(day=diary_day,checkpoint_sha256=diary_checkpoint_sha,
            retained_symbol_records=length(state["symbol_mb_language"]["memory"]["records"]),
            scope="retained_owner_language_uses_and_latest_tastes_only",diary=diary))
        println(diary_markdown,"## $(diary_day)日目 / $actor\n")
        if isempty(diary.text)
            println(diary_markdown,"本文：空欄。対象の保存記憶から当日分を語彙化できなかった。\n")
        else
            println(diary_markdown,"```text\n",diary.text,"\n```\n")
        end
        noted = Set{Tuple{String,String}}()
        for entry in diary.entries, note in entry.annotations
            key = (note.expression,note.scope);key in noted && continue;push!(noted,key)
            println(diary_markdown,"- `",note.expression,"`：",note.scope,
                "。本人参照 `",note.ref,"`。")
        end
        for entry in diary.entries, omission in entry.unexpressed
            println(diary_markdown,"- 表現なし：`",entry.source,"` / `",omission.reason,"`。")
        end
        println(diary_markdown)
        println("day=",diary_day," actor=",actor," fragments=",length(diary.entries)," words=",length(split(diary.text)))
        flush(stdout)
    end
end
write(joinpath(diary_output,"checkpoint-diaries.json"),JSON3.write((run=diary_run,rows=diary_rows)))
write(joinpath(diary_output,"checkpoint-diaries.md"),String(take!(diary_markdown)))
