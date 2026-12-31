# Explicit opt-in. No GPU discovery or OpenCL load for the original run.jl.
const ACORN_DAY="--acorn-day" in ARGS
include("run.jl")
include("gpu.jl")
ACORN_DAY && include("acorn_day.jl")
function gpu_main(args)
    full_day=length(args)==4 && args[4] in ("--day","--acorn-day")
    gpu_only=full_day || (length(args)==4 && args[4]=="--only")
    length(args)==3 || gpu_only || error("Expected input.json, village directory, fresh output directory [--only|--day|--acorn-day]")
    seconds=full_day ? Int(JSON3.read(read(args[1])).clock.day_us)÷1_000_000 : 600
    # Warm up from the same input, then start the full day with fresh actors.
    compare_eyes(args[1:3]...;seconds,warm=full_day ? 600 : gpu_only ? 0 : 24,repeat=gpu_only ? 1 : 2,
        gpu_factory=VillageGPU.Renderer,gpu_only)
end

if abspath(PROGRAM_FILE)==@__FILE__
    gpu_main(ARGS)
end
