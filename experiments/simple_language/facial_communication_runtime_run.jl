# Fresh normal LW, same four-person world and five-day course as the completed
# reference. Opt in only to daily facial communication repair; no API use.
# Frozen source/input and Windows scheduled-task execution follow the existing
# diary harness. The ordinary course and daily life are not fixture shortcuts.
using JSON3, Dates
include(isfile(joinpath(@__DIR__,"teaching_course_runtime_run.jl")) ?
    joinpath(@__DIR__,"teaching_course_runtime_run.jl") : joinpath(@__DIR__,"teaching_runner.jl"))

function facial_runtime_prepare(base,output,days=10)
    base=abspath(base);output=abspath(output)
    teaching_runtime_prepare(base,output,days;
        additional_scene=Dict("facial_communication_repair"=>true))
    input=diary_run_read(joinpath(output,"input.json"))
    original=diary_run_read(joinpath(base,"input.json"))
    expected=deepcopy(original);expected["config"]["days"]=days
    expected["scene"]["facial_communication_repair"]=true
    input==expected || error("facial run must change only days and the facial repair flag")
    conditions=diary_run_read(joinpath(output,"conditions.json"))
    conditions["fixed_settings"]["facial_communication_repair"]=true
    conditions["api_difference"]="Baseline and this run both disable API naming, minutes and composition courses. No API call or credential is used."
    conditions["scope"]="Fresh ABCD normal LW with five-day course; ordinary facial clarification and teaching ON; no carried MB, animals or API. Baseline input differs only by listed days/flag."
    conditions["facial_rule"]="Provisional failure-to-face motor mapping, observable distance/rho/heading geometry, confirmation/hold and teaching/hold remain probabilistic. Temporary paired scan/rest participation only while available; no forced wake, work interruption, word grant or retroactive transaction."
    conditions["analysis_targets"]=["ordinary versus classroom communication failures and questions",
        "face observation, confirmation, teaching and own learning source chain",
        "later own newly emitted learned expression and receiver interpretation, physical transfer separately",
        "daily/body/activity/diary and wall time including checkpoint costs"]
    write(joinpath(output,"conditions.json"),JSON3.write(conditions))
    cp(@__FILE__,joinpath(output,"facial_runner.jl"))
    cp(joinpath(@__DIR__,"facial_communication_analyze.cjs"),joinpath(output,"facial_analyze.cjs"))
    hashes=diary_run_read(joinpath(output,"source_sha256.json"))
    for file in ("facial_runner.jl","facial_analyze.cjs")
        hashes[file]=diary_run_sha(joinpath(output,file))
    end
    write(joinpath(output,"source_sha256.json"),JSON3.write(hashes))
    facial_runtime_preflight(output)
end

function facial_runtime_preflight(output)
    isfile(joinpath(output,"started.json")) && error("facial run already started")
    conditions=diary_run_validate_freeze(output)
    input=diary_run_read(joinpath(output,"input.json"))
    input["scene"]["facial_communication_repair"]===true || error("facial runtime not enabled")
    conditions["teacher_api"]===false || error("unexpected API")
    preflight=diary_run_read(joinpath(output,"preflight.json"))
    preflight["facial_communication_repair"]=true
    preflight["conditions_verified"]=true
    preflight["scene_changes"]=conditions["scene_changes"]
    write(joinpath(output,"preflight.json"),JSON3.write(preflight))
    println(JSON3.write(preflight));flush(stdout)
    preflight
end

function facial_runtime_main(arguments)
    isempty(arguments) && error("usage: --prepare BASE OUTPUT [DAYS] | --run-prepared OUTPUT | --resume OUTPUT CHECKPOINT | --verify OUTPUT")
    mode=popfirst!(arguments)
    if mode=="--prepare"
        length(arguments) in (2,3) || error("prepare needs completed baseline and fresh output")
        facial_runtime_prepare(arguments[1],arguments[2],length(arguments)==3 ? parse(Int,arguments[3]) : 10)
    elseif mode=="--run-prepared"
        length(arguments)==1 || error("run needs output")
        facial_runtime_preflight(only(arguments))
        diary_run_execute(abspath(only(arguments)))
        teaching_runtime_analyze(abspath(only(arguments)))
    elseif mode=="--resume"
        length(arguments)==2 || error("resume needs output and checkpoint")
        diary_run_execute(abspath(arguments[1]);checkpoint=abspath(arguments[2]))
        teaching_runtime_analyze(abspath(arguments[1]))
    elseif mode=="--verify"
        length(arguments)==1 || error("verify needs output")
        diary_run_verify(abspath(only(arguments)))
        teaching_runtime_analyze(abspath(only(arguments)))
    else
        error("unknown facial run mode: $mode")
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    facial_runtime_main(copy(ARGS))
end
