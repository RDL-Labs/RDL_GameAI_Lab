# Explicit opt-in. No GPU discovery or OpenCL load for the original run.jl.
include("run.jl")
include("gpu.jl")
function gpu_main(args)
    gpu_only=length(args)==4 && args[4]=="--only"
    length(args)==3 || gpu_only || error("Expected input.json, village directory, fresh output directory [--only]")
    compare_eyes(args[1:3]...;seconds=600,warm=gpu_only ? 0 : 24,repeat=gpu_only ? 1 : 2,
        gpu_factory=VillageGPU.Renderer,gpu_only)
end

if abspath(PROGRAM_FILE)==@__FILE__
    gpu_main(ARGS)
end
