# Local replay of naming, not a simulation replay. Frozen checkpoint unchanged.
# julia --project=. symbol_diary_naming_checkpoint.jl RUN OUTPUT
using JSON3, Serialization, SHA
length(ARGS)==2 || error("expected RUN OUTPUT")
diary_run=abspath(ARGS[1]);diary_output=abspath(ARGS[2])
include(joinpath(diary_run,"source/integrations/lightweight_julia/native.jl"))
const LW=@__MODULE__
include(joinpath(@__DIR__,"symbol_diary.jl"))
diary_path=joinpath(diary_run,"checkpoints/day-010.jls")
diary_checkpoint=deserialize(diary_path)
@assert diary_checkpoint.format=="lw-daily-v1"
@assert diary_checkpoint.julia==string(VERSION)
@assert diary_checkpoint.code==checkpoint_code_hash()
diary_state=diary_checkpoint.state[:incidental_items]["npc_a"]
diary_memory=diary_state["symbol_mb_language"]["memory"]
diary_general=diary_checkpoint.state[:general]["npc_a"]
diary_day_us=Int(JSON3.read(read(joinpath(diary_run,"input.json"),String)).clock.day_us)
diary_bytes(value)=begin
    buffer=IOBuffer();serialize(buffer,value);take!(buffer)
end
diary_general_before=diary_bytes(diary_general)
diary_refs=String[];diary_sources=Any[]
for action in ("walk","rest")
    matches=filter(record->record["actor"]=="npc_a" && record["action"]==action &&
        9diary_day_us<record["executed_us"]<=10diary_day_us,diary_general["history"])
    isempty(matches) && error("missing actual remembered $action experience")
    record=last(matches)
    # 暫定固定: choose the last remembered walk/rest for this local probe and
    # bind that EXISTING episode payload. This is not a learned generic verb,
    # inferred cause, new world observation, or normal daily selection rule.
    ref=configured_symbol_mb_bind!(diary_state,"episode","diary-local:"*record["id"],record)
    push!(diary_refs,ref)
    push!(diary_sources,(ref=ref,source=record["id"],us=record["executed_us"],
        action_for_observer=action,outcome_for_observer=record["outcome"]))
end
diary_experiences=[(owner="npc_a",source=row.source,us=row.us,refs=[row.ref]) for row in diary_sources]
diary_targets_before=diary_bytes(diary_memory["targets"])
diary_existing_loops=Dict(word=>diary_bytes(node["loop"]) for (word,node) in diary_memory["words"])
diary_pending_before=diary_bytes((diary_memory["pending"],diary_memory["completed"],diary_memory["observations"]))
diary_before=SymbolDiary.diary_readout(diary_state,diary_experiences;start_us=9diary_day_us,end_us=10diary_day_us)
@assert isempty(diary_before.text)
diary_named=SymbolDiary.diary_compose!(diary_state,diary_experiences;start_us=9diary_day_us,end_us=10diary_day_us,name_missing=true)
@assert length(diary_named.created_names)==2
@assert diary_bytes(diary_memory["targets"])==diary_targets_before
@assert diary_bytes(diary_general)==diary_general_before
@assert diary_bytes((diary_memory["pending"],diary_memory["completed"],diary_memory["observations"]))==diary_pending_before
@assert all(diary_bytes(diary_memory["words"][word]["loop"])==bytes for (word,bytes) in diary_existing_loops)
diary_named_state=diary_bytes(diary_state)
diary_reused=SymbolDiary.diary_compose!(diary_state,diary_experiences;start_us=9diary_day_us,end_us=10diary_day_us,name_missing=true)
@assert diary_reused.text==diary_named.text && isempty(diary_reused.created_names)
@assert diary_bytes(diary_state)==diary_named_state
diary_evidence=(run=basename(diary_run),day=10,actor="npc_a",checkpoint_sha256=bytes2hex(sha256(read(diary_path))),
    scope="two retained actual episodes; local fixed selection/binding; no simulation steps",sources=diary_sources,
    target_payloads_unchanged=true,existing_symbol_loops_unchanged=true,general_history_unchanged=true,
    pending_completed_observations_unchanged=true,reuse_state_unchanged=true,
    before=diary_before,first_naming=diary_named,reuse=diary_reused)
mkpath(diary_output)
write(joinpath(diary_output,"actual-episode-naming.json"),JSON3.write(diary_evidence))
open(joinpath(diary_output,"actual-episode-naming.md"),"w") do io
    println(io,"# 本人の実経験への暫定命名：Aの10日目\n")
    println(io,"保存された最後の歩行・休息経験を局所条件として選んだ。一般的な『歩く』『休む』という動詞を獲得した検査ではない。\n")
    println(io,"命名前の本文は空欄。命名後：\n\n```text\n",diary_named.text,"\n```\n")
    println(io,"再読み出し：\n\n```text\n",diary_reused.text,"\n```\n")
    for (row,entry) in zip(diary_sources,diary_named.entries)
        println(io,"- `",entry.text,"`：本人に残る `",row.action_for_observer,"` の一経験。暫定名。出典 `",row.source,"`。")
    end
    println(io,"\n出来事の内容・既存の評価や試行は不変。命名時だけ語の初期関係と命名乱数が変化し、再読み出しでは本人状態も不変。元チェックポイントへの書込みなし。")
end
println("actual episode names: ",replace(diary_named.text,'\n'=>" / "),"; target and experience unchanged; reuse unchanged")
