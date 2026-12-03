# Compatibility entry for local probes and older frozen checkpoints.
# The canonical implementation now lives in the normal LW source tree.
isdefined(LW, :SymbolDiary) || Base.include(LW, joinpath(@__DIR__, "../../src/lw/learning/symbol_diary.jl"))
if !isdefined(@__MODULE__, :SymbolDiary)
    const SymbolDiary = LW.SymbolDiary
end
