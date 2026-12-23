# Matched local decisions and, separately, an unconstrained day from the
# preceding evening. Inputs from life_food_sighting_capture.jl are trusted.
const isolate_d=length(ARGS)==4 && ARGS[4]=="--d-only"
length(ARGS) in (1,3) || isolate_d || error("life_food_sighting_d9.jl CAPTURES [INPUT_JSON NEW_OUTPUT [--d-only]]")
const captures=abspath(ARGS[1])
const comparisons=Any[]
const encounters=Any[]
function candidate_row(record)
    rows=map(record["candidates"],record["probabilities"]) do r,p
        (;method=r["method"],ref=r["ref"],evidence=get(r,"evidence",get(r,"source","visible_or_explore")),
          seconds=r["seconds"],probability=p,availability=get(r,"food_availability",nothing))
    end
    (;sec=mod(record["us"]÷1_000_000,17280),reason=record["review_reason"],selected=record["choice"],rows)
end
function audit_acquisition(map,visible,now)
    state=map["acquisition"]
    if !isempty(state["records"]) && last(state["records"])["us"]==now
        push!(comparisons,candidate_row(last(state["records"])))
    end
    for v in visible
        v["appearance"]=="ridged_shell" || continue
        push!(encounters,(;sec=mod(now÷1_000_000,17280),ref=v["ref"],distance=v["distance"],
            selected=state["choice"]["method"]))
    end
end
function isolate_sightings(root)
    # Diagnostic control in the disposable copy only. No forced choices or
    # observations. A/B/C keep the old source flags without spatial recall.
    file=joinpath(root,"src/lw/decision/acquisition.jl")
    code=read(file,String)
    anchor="now!==nothing && food_sighting_observe!(map,visible,now)"
    @assert length(findall(anchor,code))==1
    write(file,replace(code,anchor=>"map[\"actor\"]==\"npc_d\" && "*anchor))
end
if length(ARGS)>=3
    include("life_probe_copy.jl")
    load_life_probe(("camp_view=configured_camp_landmark ? configured_camp_landmark_view(" =>
        """if a=="npc_d" && acquisition_enabled && !fishing_lesson_active
            Main.audit_acquisition(mb_maps[a],moves[a]["visible"],now)
        end""",);before_load=isolate_d ? "Main.isolate_sightings(trial_root)\n" : "")
end
include("life_continue.jl")

function compare_decisions()
    @assert isfile(joinpath(captures,"completed.json"))
    sample(sec)=deserialize(joinpath(captures,"d-$sec.jls"))
    decide(x)=LW.acquisition_targets!(x.map,x.visible,x.loop,x.now;x.kwargs...)
    sightings=Dict{Int,Any}()
    # Keep the real trajectory and all choices until 7388 fixed. Only the
    # four frames in which the shell was used as a cue are transferred.
    for sec in (6825,7018,7064,7195)
        x=sample(sec)
        state=x.map["acquisition"]
        state["sightings"]=sightings
        shell_refs=[v["ref"] for v in x.visible if v["appearance"]=="ridged_shell"]
        println(sec," shells=",shell_refs," visible=",getindex.(x.visible,"ref"),
            " before=",state["choice"]["method"]," scene=",x.map["current"]!==nothing)
        @assert !isempty(shell_refs)
        @assert state["active"]["id"]==163
        prior=deepcopy(state["active"])
        result=decide(x)
        @assert state["active"]==prior && state["choice"]["method"]=="pickup:474"
        @assert all(v->v["ref"]==474,result)
        @assert all(k->haskey(sightings,k) && sightings[k]["observed_us"]==x.now,shell_refs)
    end
    println("Remembered ",sort!(collect(keys(sightings))))
    before=sample(7388);after=sample(7388)
    @assert LW.food_sightings(before.map)===nothing
    @assert isempty(before.visible)
    after.map["acquisition"]["sightings"]=sightings
    for (ref,row) in sightings
        offset=LW.food_sighting_offset(LW.food_sighting_grid(after.map),row)
        println("ref=",ref," estimated offset=",offset," distance=",hypot(offset.right,offset.forward))
    end
    for x in (before,after)
        result=decide(x)
        @assert all(v->v in x.visible,result)
        record=last(x.map["acquisition"]["records"])
        @assert record["us"]==x.now
        push!(comparisons,candidate_row(record))
        println(JSON3.write(last(comparisons)))
    end
    @assert rand(before.loop.rng)==rand(after.loop.rng)
    record=last(after.map["acquisition"]["records"])
    for r in record["candidates"]
        println(r["method"]," gradient=",r["gradient"]," sugar=",get(r,"sugar_forecast",nothing),
            " priority=",r["priority"]," score=",LW.method_score_parts(after.loop,r).score)
    end
    # Diagnostic only. Keep the same site evidence and H, but price the
    # sighting with the old search time instead of the measured travel band.
    rows=deepcopy(record["candidates"])
    search=only(filter(r->r["technique"]=="explore",rows))
    shell=only(filter(r->get(r,"evidence",nothing)=="sighting",rows))
    equal=LW.acquisition_value(after.map,"pickup",shell["ref"],search["seconds"],shell["uncertainty"],record["anxiety"])
    shell["priority"]+=equal.score-shell["gradient"].score+
        get(shell["sugar_forecast"],"penalty",0.)-get(search["sugar_forecast"],"penalty",0.)
    println("Same time budget (diagnostic only): ",LW.relational_candidate_distribution(after.loop,rows,record["relation_keys"]))
    original=sample(7516).map["acquisition"]["records"]
    println("Original comparisons ",[(mod(r["us"]÷1_000_000,17280),r["choice"]) for r in original
        if 6494<=mod(r["us"]÷1_000_000,17280)<=7388])
    old=only(filter(r->r["us"]==before.now,original))
    @assert candidate_row(old)==first(comparisons)
    @assert length(last(comparisons).rows)>length(first(comparisons).rows)
    for ref in keys(sightings)
        any(v->v["ref"]==ref,after.visible) && continue
        row=only(filter(r->r.ref==ref,last(comparisons).rows))
        @assert row.evidence=="sighting" && row.probability>0
        @assert !haskey(after.map["acquisition"]["sites"],"pickup:$ref")
    end
    @assert before.map["chunks"]==after.map["chunks"]
    println("PASS: original review, next RNG draw, retained trial, deduplicated sightings and no pickup credit")
end

if length(ARGS)==1
    compare_decisions()
else
    println("Sighting memory for ",isolate_d ? "D only (local control)" : "all four actors")
    continue_life(joinpath(captures,"joined-442.jls"),ARGS[2],ARGS[3],1)
    life_write(joinpath(ARGS[3],"d9.json"),(;isolate_d,comparisons,encounters))
end
