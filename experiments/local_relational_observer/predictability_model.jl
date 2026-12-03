# Compatibility entry point for the existing local experiments. Runtime and
# probes share one implementation; do not maintain a second learning model here.
if !isdefined(@__MODULE__, :PredictabilityProbe)
    include("../../src/lw/learning/predictability_model.jl")
end
