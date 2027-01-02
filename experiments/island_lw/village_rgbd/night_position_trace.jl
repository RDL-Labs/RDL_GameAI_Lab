# Passive diagnostic of one resident. Run the four residents together so
# another resident's motion and contact receipts remain part of the trial.
const SUBJECT=ARGS[4]
const POSITION_ROWS=Dict{Int,Dict{String,Any}}()
position_row(sec)=get!(Dict{String,Any},POSITION_ROWS,sec)

# Hooks are inserted into the disposable copy only. Retain the actual H
# used for the current decision and the outcome of the PREVIOUS method.
function install_far_decision_audit!(swap)
    anchor="accepted_result && cue_result!==nothing && record_cue_observation!(s,cue_result)"
    swap(anchor,anchor*"\n"*"""
                if a==Main.SUBJECT && accepted_result && t.family=="home"
                    Main.trace_result!(sec,now,s,mb_maps[a],cue_result)
                end""")
    anchor="cue_options=cue_candidates!(cue_states[a],pool,moves[a],cue_H,s.threshold;activation=cue_activation)"
    swap(anchor,anchor*"\n"*"""
                                if a==Main.SUBJECT && family=="home" && cue_activation!==nothing
                                    Main.trace_cues!(sec,s,cue_H,pool,cue_activation)
                                end""")
    anchor="Main.village_frame!(sec,w,plans,social_views)"
    swap(anchor,anchor*"\n        Main.trace_position!(sec,loops[Main.SUBJECT][\"home\"],plans)")
end

include("night_return.jl")

function trace_result!(sec,now,loop,mb_map,cue_result)
    row=position_row(sec)
    row["result"]=last(loop.events)
    row["cue_result"]=cue_result
    records=mb_map["parent_mb"]["records"]
    if !isempty(records) && last(records)["evaluated_us"]==now
        r=last(records)
        row["parent"]=Dict(k=>r[k] for k in ("actions","scenes","delay","stagnation",
            "energy_excess","child_debt","planning_pressure","increment","resolved"))
    end
end

function trace_cues!(sec,loop,H,pool,activation)
    ranks=HOME_OBSERVERS[SUBJECT].view.ranks
    position_row(sec)["recall"]=(;H,width=LW.mb_retrieval_budget(H),
        cues=[(;key=c["key"],rank=get(ranks,c["key"],nothing),
            child_H=haskey(loop.methods,c["key"]) ? loop.methods[c["key"]].H : 0.,
            offered=i in activation.indices,walk=activation.directions[i]!==nothing)
            for (i,c) in enumerate(pool.items)])
end

coords(p)=p===nothing ? nothing : (real(p),imag(p))
trace_fit(f)=f===nothing ? nothing :
    (;origin=coords(f.origin),rotation=coords(f.rotation),f.support,f.pairs)
function trace_position!(sec,loop,plans)
    row=position_row(sec)
    row["sec"]=sec
    row["loop_H"]=loop.H
    row["mode"]=String(loop.h_mode)
    plan=get(plans,SUBJECT,nothing)
    row["method"]=plan===nothing ? nothing : get(plan,"method",nothing)
    haskey(VillageEyes.CURRENT,SUBJECT) || return
    owner=HOME_OBSERVERS[SUBJECT]
    (;anchors,motion)=owner
    picture=owner.view
    sec==0 && (row["anchors"]=[(;p.rgb,point=coords(p.point),p.binding) for p in anchors])
    @assert picture.now==village_sample_us(sec)
    parts=picture.parts
    possible=[(i,j) for i in eachindex(parts) for j in eachindex(anchors) if parts[i].rgb==anchors[j].rgb]
    # Independent match from this picture, even if rejected as too uncertain.
    pose=home_pose(anchors,parts,possible)
    owner.beliefs===nothing || (row["location"]=owner.beliefs.review)
    row["picture"]=(;heading=owner.heading,
        parts=[(;p.rgb,point=coords(p.point),p.bearing) for p in parts],
        estimate=motion["known"] ? (motion["right"],motion["forward"]) : nothing,
        width=motion["uncertainty"],rotation=coords(owner.rotation),picture.audit,
        pose=pose===nothing ? nothing : (;fit=trace_fit(pose.best),pose.width),
        fit=trace_fit(picture.fit))
end

if abspath(PROGRAM_FILE)==@__FILE__
    source,out,mode,actor=ARGS
    @assert actor in LW.IDS && mode in HOME_RECALL_MODES
    compare_night_return(source,out,mode;trace_new=true)
    rows=[POSITION_ROWS[t] for t in 0:(length(NIGHT_LOG)÷length(LW.IDS)-1)]
    write(joinpath(out,"position-trace.json"),JSON3.write((;actor,mode,
        spread=PLACE_OPTICS.spread,rows)))
end
