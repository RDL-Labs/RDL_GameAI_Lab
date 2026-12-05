# Same authored world/course as the completed vocabulary-retention experiment.
# This freezes a fresh run; it never rewrites a previous experiment or starts it.
using JSON3, Dates
include("diary_lw_run.jl")

function negotiation_language_prepare(base,output)
    base=abspath(base);output=abspath(output)
    isfile(joinpath(base,"completed.json")) || error("completed reference run required")
    diary_run_prepare(joinpath(base,"input.json"),output,30;
        teacher_api=true,combinations=true,minutes=true)
    negotiation_language_preflight(base,output)
end

function negotiation_language_preflight(base,output)
    base=abspath(base);output=abspath(output)
    isfile(joinpath(output,"started.json")) && error("run has already started")
    conditions=diary_run_validate_freeze(output)
    input=diary_run_read(joinpath(output,"input.json"))
    input==diary_run_read(joinpath(base,"input.json")) || error("comparison input changed")
    old_hashes=diary_run_read(joinpath(base,"source_sha256.json"))
    new_hashes=diary_run_read(joinpath(output,"source_sha256.json"))
    native_keys=sort!([key for key in union(keys(old_hashes),keys(new_hashes)) if startswith(key,"source/")])
    changed_sources=[key for key in native_keys if get(old_hashes,key,nothing)!=get(new_hashes,key,nothing)]
    include(joinpath(output,"source/src/lw/LW.jl"))
    frozen_lw=Base.invokelatest(getglobal,@__MODULE__,:LW)
    frozen_ids=Base.invokelatest(getglobal,frozen_lw,:IDS)
    @assert collect(frozen_ids)==["npc_a","npc_b","npc_c","npc_d"]
    @assert Base.invokelatest(getglobal,frozen_lw,:SYMBOL_FORGETTING_RULES)==(retention=.95,minimum_support=.1)
    @assert isdefined(frozen_lw,:configured_negotiation_execute!)
    @assert input["config"]["days"]==30
    @assert input["clock"]["day_us"]==Base.invokelatest(Base.invokelatest(getglobal,frozen_lw,:native_clock)).day_us
    @assert input["scene"]["social_vocabulary_training"]===true
    @assert input["scene"]["social_vocabulary_training_days"]==5
    @assert input["scene"]["camp_future_products"]===true
    for key in ("social_vocabulary_training","social_vocabulary_training_days","social_vocabulary_camp_name","camp_future_products")
        conditions["fixed_settings"][key]=input["scene"][key]
    end
    conditions["input_semantically_identical_to_reference"]=true
    conditions["native_changed_files"]=changed_sources
    conditions["fresh_initial_state"]=true
    conditions["lexical_retention"]=Dict("current"=>.95,"minimum_support"=>.1)
    conditions["scope"]="Fresh 30-day four-human LW, same input and seed as the completed slow-forgetting run; learned exchange/accept/decline/wait connected to normal negotiations and future products. Existing teacher API meetings retained. No API-controlled actor."
    conditions["training_rule"]="Configured five-day observed teacher course; no guaranteed acquisition or automatic word reinjection."
    conditions["negotiation_rule"]="Configured selected-action-to-concept bridge; owner known words and listener own interpretation; unknown/unheard is not refusal; waiting speech does not renew forecast or H."
    conditions["analysis_targets"]=["normal negotiation speech and hearing by concept, separate from teaching/diary",
        "owner concept/ref availability at days 5/10/20/30; never learned versus forgotten",
        "bounded-record completeness against cumulative counters",
        "trade proposals/acceptance/refusal/settlement/wait and language failures",
        "body/activity/daily runtime and comparison to prior run"]
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    diary_run_validate_freeze(output)
    preflight=(passed=true,checked_utc=string(Dates.now(Dates.UTC)),source_head=conditions["source_head"],
        requested_days=30,training_days=5,actors=collect(frozen_ids),fresh_initial_state=true,
        input_semantically_identical_to_reference=true,changed_native_sources=changed_sources,
        retention=.95,minimum_support=.1,reference_run=base,
        frozen_source_verified=true,normal_day_us=input["clock"]["day_us"])
    write(joinpath(output,"preflight.json"),JSON3.write(preflight))
    cp(@__FILE__,joinpath(output,"prepare_and_preflight.jl"))
    println(JSON3.write(preflight))
end

if abspath(PROGRAM_FILE)==@__FILE__
    if length(ARGS)==3 && ARGS[1]=="--check-prepared"
        negotiation_language_preflight(ARGS[2],ARGS[3])
    else
        length(ARGS)==2 || error("usage: negotiation_language_30d_prepare.jl [--check-prepared] COMPLETED_REFERENCE OUTPUT")
        negotiation_language_prepare(ARGS...)
    end
end
