using JSON3, SHA, Dates
const output = @__DIR__
const read_json = path -> JSON3.read(read(path,String),Dict{String,Any})
const conditions = read_json(joinpath(output,"conditions.json"))
const input = read_json(joinpath(output,"input.json"))
const original = read_json(joinpath(output,"original_input.json"))
@assert input == original
@assert conditions["source_head"] == "7db858d9b0a6205af098bf8b03deec8b2310e251"
@assert conditions["requested_days"] == 30
@assert conditions["actors"] == ["npc_a","npc_b","npc_c","npc_d"]
for (file,expected) in read_json(joinpath(output,"source_sha256.json"))
    @assert bytes2hex(sha256(read(joinpath(output,file)))) == expected
end
@assert occursin("SymbolDiary.diary_write!",read(joinpath(output,"source/src/lw/configured_paths/symbol_diary_runtime.jl"),String))
@assert occursin("role=\"written\"",read(joinpath(output,"source/src/lw/learning/symbol_diary.jl"),String))
conditions["diary_rule"] = "temporary configured daily owner writing; actual selected word/MB and compound component links count as written use for next sleep; no extra outcome, H, reward, numerical support or duplicate replay"
conditions["retention_audit"] = "daily original annotations/terms and owner memory link snapshots; observe next actual sleep review, distinguish no sleep, active/forgotten and other learning; final day has no subsequent sleep observation"
conditions["input_semantically_identical_to_reference"] = true
write(joinpath(output,"conditions.json"),JSON3.write(conditions))
write(joinpath(output,"preflight.json"),JSON3.write((passed=true,checked_utc=string(now(UTC)),
    identical_input=true,frozen_source_verified=true,written_use_connected=true,
    source_files=length(read_json(joinpath(output,"source_sha256.json"))))))
println(read(joinpath(output,"preflight.json"),String))
