using JSON3, SHA
const ROOT=@__DIR__
loadjson(p)=JSON3.read(read(p,String),Dict{String,Any})
evidence=loadjson(joinpath(ROOT,"day5-evidence.json"));focus=loadjson(joinpath(ROOT,"day5-focus.json"))
pick(d,ks)=Dict(k=>get(d,k,nothing) for k in ks)
function positions(row,day_seconds,start_us)
    samples=Any[Dict("us"=>start_us,"position"=>row["position_before"],"source"=>"day_start")]
    for field in ("home_events","camp_events"),event in row[field]
        push!(samples,Dict("us"=>event["us"],"position"=>event["position"],"source"=>field*":"*event["kind"]))
    end
    push!(samples,Dict("us"=>start_us+round(Int,day_seconds*1e6),"position"=>row["position_after"],"source"=>"day_end"))
    sort!(samples;by=s->s["us"])
    dedup=Any[]
    for s in samples
        if isempty(dedup) || (s["us"],s["position"])!=(dedup[end]["us"],dedup[end]["position"])
            push!(dedup,s)
        end
    end
    distance=sum(hypot((dedup[i]["position"].-dedup[i-1]["position"])...) for i in 2:length(dedup))
    Dict("sample_count"=>length(dedup),"sample_chord_distance_lower_bound"=>distance,
        "x_range"=>extrema(s["position"][1] for s in dedup),"z_range"=>extrema(s["position"][2] for s in dedup),
        "max_observed_camp_distance"=>maximum(hypot(s["position"][1],s["position"][2]-6.) for s in dedup),
        "full_path_distance"=>nothing,"note"=>"Only start/end and threshold crossing positions; chord sum is a lower bound, not actual total path length")
end
runs=Dict{String,Any}()
for (label,run) in evidence
    actor_rows=Dict{String,Any}()
    for(actor,row) in run["actors"]
        focused=focus[label]["actors"][actor]
        isempty(focused["counter_mismatches"]) || error("action intervals fail count check: $label/$actor")
        parents=get(run["classroom"],"learning_parents",Dict())
        records=filter(r->get(get(r,"details",Dict()),"key",nothing)=="initial-learning:5",get(get(parents,actor,Dict()),"records",Any[]))
        actor_rows[actor]=merge(pick(row,("counts_delta","house_delta","home_day","night","sleep_cycle","position_before","position_after","personal_stock_before","personal_stock_after","windows")),
            Dict("event_intervals_match_all_action_count_deltas"=>true,
                "move_purpose_seconds"=>focused["move_purpose_seconds"],
                "move_method_family_seconds"=>focused["move_method_family_seconds"],
                "rest_method_seconds"=>focused["rest_method_seconds"],
                "position_evidence"=>positions(row,run["day_seconds"],run["start_us"]),
                "body_before"=>pick(row["body_before"],("sugar","fat","amino","tissue","body_demand","activity_capacity","alive")),
                "body_after"=>pick(row["body_after"],("sugar","fat","amino","tissue","body_demand","activity_capacity","alive")),
                "parent_day5_records"=>records,"milestones"=>focused["milestones"]))
    end
    runs[label]=Dict("run"=>run["run"],"day"=>run["day"],"start_us"=>run["start_us"],
        "result_sha256"=>bytes2hex(sha256(read(joinpath(run["run"],"run/result.json")))) ,
        "performance"=>run["performance"],"actors"=>actor_rows)
end
deltas=Dict(a=>Dict(k=>get(runs["current"]["actors"][a]["counts_delta"],k,0)-get(runs["baseline"]["actors"][a]["counts_delta"],k,0)
    for k in ("walk","scan","rest","pickup","fish")) for a in keys(runs["current"]["actors"]))
report=Dict("runs"=>runs,"action_deltas_current_minus_baseline"=>deltas,
    "findings"=>[
        "Current C contributes +4462 walk and +1503 scan ticks; total four-actor changes are +4423 walk/+1699 scan.",
        "C's classroom parent closes at local second120. Its food-purpose walk/scan totals6046seconds; no food pickup, no fish and no unloading on day5.",
        "C consumes its one stored food at second121, fire-rests124..250, then explores until return movement6364..6378. Eight incidental item pickups do not count as food.",
        "C's central home-service rest6378..14400 is interrupted only by brief social/rest changes. Quiet-night14400..17280 remains normal cognition, with no sleep gate.",
        "C has 5760 night normal-cognition ticks and recorded night movement distance0; baseline C sleeps5685ticks.",
        "Sleep here distinguishes the external cognition gate from memory consolidation: C's internal sleep cycle completes at second14400 after2880rest seconds despite zero gated-sleep ticks.",
        "Static path: house-plan demand cutoff0.35 can block own-house travel; current C day-end demand0.420805 exceeds it. At-home empty returning fallback is home_service/rest, and sleep gating requires own house. Exact blockers at return time remain unobserved.",
        "Current C begins with personal stock1 versus baseline8, so its trajectory already differs before day5. These independent histories do not isolate direct classroom CPU cost."],
    "limitations"=>[
        "No replay, no code or saved-state changes. Source inspection confirms possible control flow, not unrecorded transient predicates.",
        "Saved change-event intervals were validated against every actor/action daily count delta. They describe simulated activity duration, not CPU attribution.",
        "No continuous daytime position trace; crossing positions demonstrate real movement but cannot establish path length, collision rate, or exact stationary-walk count.",
        "Daily state and bounded histories do not reconstruct all candidate weights, inventory observations, or the exact reason every food candidate was skipped.",
        "Wall time is one independent run per version with changed behavior; not an isolated performance regression benchmark."])
write(joinpath(ROOT,"day5-summary.json"),JSON3.write(report))
println(JSON3.write(Dict("deltas"=>deltas,"position_evidence"=>Dict(l=>runs[l]["actors"]["npc_c"]["position_evidence"] for l in keys(runs)),
    "output"=>joinpath(ROOT,"day5-summary.json"))))
