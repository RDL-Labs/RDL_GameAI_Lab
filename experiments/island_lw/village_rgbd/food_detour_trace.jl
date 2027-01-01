# Only the temporary LW source loaded by this diagnostic receives these hooks.
const WATCHED=ARGS[4]
const DECISIONS=Dict{Int,Dict{String,Any}}()
row_at(sec)=get!(()->Dict{String,Any}("sec"=>sec),DECISIONS,sec)

function install_far_decision_audit!(swap)
    guarded(expr)="if a==Main.WATCHED\n$expr\nend\n"
    anchor="returning=observing ? false : configured_returning!(purposes[a],phase,w.inventory[a],at_home,now)"
    swap(anchor,anchor*"\n"*guarded("Main.row_at(sec)[\"return_hint\"]=returning"))
    anchor="candidates=search_candidates(moves[a],target,s)"
    swap(anchor,anchor*"\n"*guarded("Main.capture_generation!(sec,candidates,s,family,target)"))
    anchor="food_targets=acquisition_commit!(mb_maps[a],food_preview,loops[a][\"food\"],now)"
    swap(anchor,guarded("Main.capture_ballot!(sec,food_preview.ballot)")*anchor)
    anchor="plan=choose_method!(s,candidates,source;observe_distribution=route_review)"
    swap(anchor,guarded("route_review=Main.distribution_audit(sec,route_review)")*anchor*"\n"*
        guarded("Main.row_at(sec)[\"chosen\"]=get(plan,\"method\",nothing)"))
    anchor="            plans[a]=plan"
    swap(anchor,guarded("Main.capture_final!(sec,plan,loops[a],returning,capacity_mode,mb_maps[a],moves[a],at_home,phase,w.inventory[a])")*anchor)
end

include("acorn_rho.jl")

function capture_ballot!(sec,ballot)
    ballot===nothing && return
    row_at(sec)["ballot"]=[(;method=c["method"],priority=c["priority"],probability=p)
        for (c,p) in zip(ballot.rows,ballot.probabilities)]
end

function capture_generation!(sec,candidates,loop,family,target)
    row=row_at(sec)
    row["family"]=family
    row["has_target"]=target!==nothing
    row["initial"]=[(;method=c["method"],priority=get(c,"priority",nothing)) for c in candidates]
    if !isempty(loop.events)
        e=last(loop.events)
        row["last_result"]=(;e.method,e.H_before,e.H_after,e.goal_H_before,e.goal_H_after,e.goal_H_increment,e.failed)
    end
end

# Use the actual selection callback. Do not sample again or advance the actor's RNG.
function distribution_audit(sec,original)
    function observe(loop,options,probabilities)
        original===nothing || original(loop,options,probabilities)
        row_at(sec)["options"]=map(eachindex(options)) do i
            c=options[i]
            parts=LW.method_score_parts(loop,c)
            method=c["method"]
            node=loop.methods[method]
            (;method,action=c["action"],priority=c["priority"],node_H=node.H,
                forecast_H=get(c,"forecast_H",nothing),node.threshold,parts.learned,parts.penalty,
                prior=get(c,"observation_log_prior",0.),parts.score,
                probability=probabilities===nothing ? nothing : probabilities[i],
                gain=get(c,"grove_gain",0.),direction=get(c,"direction",nothing),
                frontier=scalars(get(c,"mb_search_resistance",nothing)),
                outlook=scalars(get(c,"mb_return_outlook",nothing)))
        end
    end
end

# Snapshot scalars before execution. Avoid references to mutable memories across ticks.
function scalars(d)
    d isa AbstractDict || return nothing
    Dict{String,Any}(string(k)=>v for (k,v) in d if v isa AbstractString || (v isa Real && isfinite(v)))
end
sub(d,k)=d isa AbstractDict ? get(d,k,nothing) : nothing

function capture_final!(sec,plan,loops,returning,capacity,memory,move,at_home,phase,load)
    row=row_at(sec)
    row["food_H"]=loops["food"].H
    row["home_H"]=loops["home"].H
    row["returning"]=returning
    row["at_home"]=at_home
    row["phase"]=phase
    row["inventory"]=load
    row["capacity"]=capacity
    row["visible"]=scalars.(move["visible"])
    row["coverage"]=get(move,"food_coverage",nothing)
    row["search"]=scalars(sub(memory,"food_search_resistance"))
    row["final"]=scalars(plan)
    walk=ACORN_EYES[WATCHED]["walk"]
    walk===nothing || (row["tree"]=(;priority=walk["priority"],angle=grove_angle(walk["stem"].point)))
    parent=sub(memory,"parent_mb")
    for family in ("food","home")
        row[family*"_parent"]=scalars(sub(sub(parent,"active"),family))
    end
    daily=sub(memory,"daily_plan")
    row["daily"]=scalars(sub(daily,"active"))
    row["execution"]=scalars(sub(sub(daily,"active"),"execution"))
    decisions=sub(daily,"decisions")
    if decisions!==nothing && !isempty(decisions)
        row["review"]=scalars(last(decisions))
        row["estimate"]=scalars(sub(last(decisions),"estimate"))
    end
    acq=sub(memory,"acquisition")
    row["choice"]=scalars(sub(acq,"choice"))
    row["technique"]=scalars(sub(sub(acq,"methods"),"explore"))
    row["attempt"]=scalars(sub(acq,"active"))
end

function save_audit(out,label)
    rows=[DECISIONS[k] for k in sort!(collect(keys(DECISIONS)))]
    write(joinpath(out,label*"-trace.json"),JSON3.write(rows))
    empty!(DECISIONS)
end

@assert ARGS[3]=="--food-detour" && WATCHED in LW.IDS
compare_nuts(ARGS[1],ARGS[2];food_detour=true,audit=(resident=WATCHED,save=save_audit))
