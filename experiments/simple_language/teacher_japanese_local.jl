#=
Replay three saved public teacher packets, not a life simulation or MB restore.
--prepare ORIGINAL_RUN OUTPUT reconstructs explicitly spoken combinations from
old public packets (whose old schema omitted structural expression entries).
--run OUTPUT sends the prepared PUBLIC packets to the API; no actor decisions.
=#
using JSON3, SHA, Dates
module JapaneseTeacherLocal
const D=Dict{String,Any}
include("../../src/lw/configured_paths/symbol_word_forms.jl")
include("../../src/lw/configured_paths/symbol_teacher_api.jl")
end
const JT=JapaneseTeacherLocal
const D=Dict{String,Any}
jt_read(path)=JSON3.read(read(path,String),D)
jt_write(path,value)=write(path,JSON3.write(value))

# This compatibility projection uses only a speaker's published whole phrase
# and the public glossary. It does not infer a recipe from an appearance.
# Actual owner adoption is tested separately against live composition MBs.
function jt_public_combinations!(topics,names,profile)
    for topic in topics
        candidates=Any[]
        for speaker in topic["speakers"],text in speaker["old_words"]
            terms=JT.configured_symbol_teacher_expression_terms(text,profile)
            terms!==nothing && length(terms)>1 || continue
            components=Any[]
            for term in terms
                descriptors=unique([JT.configured_symbol_teacher_canonical(row["descriptor"])
                    for row in names if row["word"]==term])
                length(descriptors)==1 || break
                push!(components,D("word"=>term,"descriptor"=>JSON3.read(only(descriptors),D)))
            end
            length(components)==length(terms) || continue
            push!(candidates,D("word"=>String(text),"components"=>components))
        end
        topic["known_expressions"]=unique(candidates)
    end
    topics
end

function jt_prepare(original,output)
    ispath(output) && error("choose a fresh output directory")
    meetings=jt_read(joinpath(original,"analysis/report.json"))["meetings"]
    mkpath(output);cases=Any[]
    for meeting in meetings
        previous_api=meeting["api"]
        path=joinpath(original,"teacher_api/teacher-api",previous_api["request_hash"],"public-request.json")
        packet=jt_read(path);topics=deepcopy(packet["presentations"])
        jt_public_combinations!(topics,packet["published_names"],packet["word_form_rules"]["profile"])
        prepared=D("day"=>meeting["day"],"presentations"=>topics,"published_names"=>packet["published_names"],
            "profile"=>packet["word_form_rules"]["profile"],"model"=>packet["model"],
            "original_proposals"=>previous_api["proposals"],"original_packet_sha256"=>bytes2hex(sha256(read(path))))
        name="day-$(meeting["day"])-input.json";jt_write(joinpath(output,name),prepared)
        push!(cases,D("day"=>meeting["day"],"input"=>name,"input_sha256"=>bytes2hex(sha256(read(joinpath(output,name)))),
            "topics"=>length(topics),"published_compounds"=>[expression["word"] for topic in topics for expression in topic["known_expressions"]]))
    end
    manifest=D("original_run"=>abspath(original),"cases"=>cases,"version"=>JT.CONFIGURED_SYMBOL_TEACHER_RULES.version,
        "scope"=>"Independent replay of saved public meetings, not sequential fresh life or actor adoption.",
        "fixed_translation"=>"Configured Japanese gloss of public codes; no hidden world or private MB supplied.",
        "legacy_combinations"=>"Only published whole phrases whose individual terms each have an unambiguous public glossary descriptor.")
    jt_write(joinpath(output,"conditions.json"),manifest)
    println(JSON3.write(manifest))
end

function jt_run(output)
    manifest=jt_read(joinpath(output,"conditions.json"))
    manifest["version"]==JT.CONFIGURED_SYMBOL_TEACHER_RULES.version || error("prepared adapter version changed")
    if isempty(get(ENV,"OPENAI_API_KEY",""))
        ENV["OPENAI_API_KEY"]=strip(read(`powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('OPENAI_API_KEY','User')"`,String))
    end
    isempty(get(ENV,"OPENAI_API_KEY","")) && error("teacher credential unavailable")
    rows=Any[];cases=Any[];started=time_ns()
    for case in manifest["cases"]
        input_path=joinpath(output,case["input"])
        bytes2hex(sha256(read(input_path)))==case["input_sha256"] || error("prepared public input changed")
        packet=jt_read(input_path)
        before=time_ns()
        response=JT.configured_symbol_teacher_propose(packet["presentations"],packet["published_names"];
            profile=packet["profile"],model=packet["model"],output_dir=joinpath(output,"day-$(case["day"])") )
        jt_write(joinpath(output,"day-$(case["day"])-result.json"),response)
        push!(cases,D("day"=>case["day"],"result"=>response,"elapsed_seconds"=>(time_ns()-before)/1e9))
        response["status"]=="validated" || error("teacher proposal unavailable; inspect saved diagnostics")
        for proposal in response["proposals"]
            topic=only(filter(t->t["topic_id"]==proposal["topic_id"],packet["presentations"]))
            previous=only(filter(p->p["topic_id"]==proposal["topic_id"],packet["original_proposals"]))
            push!(rows,D("day"=>case["day"],"descriptor"=>topic["descriptor"],
                "explanation"=>JT.configured_symbol_teacher_topic_explanation(topic["descriptor"]),
                "before"=>previous["word"],"after"=>proposal["word"],
                "published_combination"=>any(e->e["word"]==proposal["word"],topic["known_expressions"])))
        end
    end
    usage=D(key=>sum(case["result"]["cache_hit"] ? 0 : case["result"]["usage"][key] for case in cases)
        for key in ("input_tokens","output_tokens","total_tokens"))
    report=D("completed"=>true,"scope"=>manifest["scope"],"version"=>manifest["version"],
        "rows"=>rows,"cases"=>cases,"new_call_usage"=>usage,"seconds"=>(time_ns()-started)/1e9,
        "meaning_adoption_applied"=>false,"completed_utc"=>string(Dates.now(Dates.UTC)))
    jt_write(joinpath(output,"report.json"),report)
    println(JSON3.write(D("rows"=>rows,"usage"=>usage,"seconds"=>report["seconds"])))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 && ARGS[1]=="--prepare" ? jt_prepare(abspath(ARGS[2]),abspath(ARGS[3])) :
    length(ARGS)==2 && ARGS[1]=="--run" ? jt_run(abspath(ARGS[2])) : error("--prepare ORIGINAL_RUN OUTPUT | --run OUTPUT")
end
