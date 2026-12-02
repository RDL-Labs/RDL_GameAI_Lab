# Inclusive CPU stack samples. Nested groups overlap and must not be added.
using Profile, Serialization, JSON3
length(ARGS)==1 || error("usage: summarize_symbol_profile.jl PROFILE_OUTPUT")
const symbol_summary_root=abspath(ARGS[1])
const symbol_summary_raw,symbol_summary_lines=deserialize(joinpath(symbol_summary_root,"cpu-profile.jls"))
const symbol_summary_data=Profile.strip_meta(symbol_summary_raw)
const symbol_summary_functions=Dict{String,Int}()
const symbol_summary_groups=Dict{String,Int}()
const symbol_summary_sites=Dict{String,Int}()
const symbol_summary_seen_functions=Set{String}()
const symbol_summary_seen_groups=Set{String}()
const symbol_summary_seen_sites=Set{String}()
symbol_summary_samples=0
for ip in symbol_summary_data
    if ip==0
        global symbol_summary_samples+=1
        for (seen,counter) in ((symbol_summary_seen_functions,symbol_summary_functions),
                (symbol_summary_seen_groups,symbol_summary_groups),(symbol_summary_seen_sites,symbol_summary_sites))
            for label in seen;counter[label]=get(counter,label,0)+1;end
            empty!(seen)
        end
        continue
    end
    for frame in get(symbol_summary_lines,ip,[])
        file=replace(string(frame.file),'\\'=>'/')
        name=string(frame.func)
        # AST timing wrappers can point to the diagnostic runner (or `none`),
        # while their callees retain original paths. Include their known symbol
        # prefixes too; exclude our timer and summarizer helpers explicitly.
        is_symbol_function=occursin(r"(^|#)(configured_symbol_|configured_alphabet_|symbol_)",name) &&
            !occursin("symbol_profile_",name) && !occursin("symbol_summary_",name)
        if occursin("/src/lw/",file) || is_symbol_function
            push!(symbol_summary_seen_functions,name)
            push!(symbol_summary_seen_sites,split(file,"/src/lw/")[end]*":"*string(frame.line)*":"*name)
            if is_symbol_function || occursin(r"/(learning|configured_paths)/(symbol_|alphabet_)",file)
                push!(symbol_summary_seen_groups,"symbol_language_union")
            end
            for (label,names) in (
                ("navigation_observation",("rho_observed_map!","observed_cues","movement_observation","skyline_fan","landmark_fan","light_fan","ground_appearance")),
                ("return_outlook",("mb_return_outlook!","mb_return_estimate","mb_project_return!")),
                ("memory_search",("mb_search","mb_simulate!","mb_correspondences")),
                ("candidate_projection",("mb_chunk_candidates!","mb_exploration_project!","mb_goal_cue_project!")),
                ("daily_plan",("mb_daily_plan",)),
                ("trade_and_aid",("camp_trade","incidental_item","social_aid","aid_deliberation")),
                ("name_generation",("symbol_name!",)),
                ("name_distribution",("symbol_distribution","symbol_expression_distribution")),
                ("food_symbol_sync",("configured_symbol_mb_sync_food!",)),
                ("naming_meeting_prepare",("configured_symbol_requested_runtime_prepare!",)))
                any(part->occursin(part,name),names) && push!(symbol_summary_seen_groups,label)
            end
        end
        occursin("compiler",file) && push!(symbol_summary_seen_groups,"compiler")
        occursin("Serialization",file) && push!(symbol_summary_seen_groups,"serialization")
        occursin("JSON3",file) && push!(symbol_summary_seen_groups,"json3")
    end
end
function symbol_summary_rows(counter)
    [(name=key,samples=value,percent=100value/max(1,symbol_summary_samples))
        for (key,value) in sort!(collect(counter);by=item->(-last(item),first(item)))]
end
symbol_summary_result=(samples=symbol_summary_samples,
    note="Inclusive samples, deduplicated per stack; overlapping groups/functions cannot be added. No call-count or exact-time inference. Compiler work and profiled measurement range must be assessed separately.",
    groups=symbol_summary_rows(symbol_summary_groups),functions=symbol_summary_rows(symbol_summary_functions),
    sites=symbol_summary_rows(symbol_summary_sites))
write(joinpath(symbol_summary_root,"sample-summary.json"),JSON3.write(symbol_summary_result))
println(JSON3.write((samples=symbol_summary_samples,groups=symbol_summary_result.groups,
    top_functions=first(symbol_summary_result.functions,min(25,length(symbol_summary_result.functions))))))
