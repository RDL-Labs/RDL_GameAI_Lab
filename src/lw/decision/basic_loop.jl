# GameAI-local reusable selection loop. Candidate generation/evaluation are adapters.
using Random
include("../parameters.jl")
include("forecast_difference.jl")
include("../../common/relational_selection.jl")
goal_result_H(H,success;increment=1.)=success ? 0. : min(32.,H+increment)
mutable struct MethodNode
    H::Float64
    threshold::Float64
    last_selected::Int
    reward::Float64
    failure_count::Int
    failure_H_total::Float64
end
MethodNode(H,threshold,last_selected)=MethodNode(H,threshold,last_selected,0.,0,0)
mutable struct BasicLoop
    goal::String
    parent::Union{Nothing,String}
    H::Float64
    threshold::Float64
    methods::Dict{String,MethodNode}
    sequence::Int
    trial::Any
    receipt::Any
    events::Vector{Any}
    probabilistic::Bool
    rng::Xoshiro
    seed::UInt64
    last_method::Union{Nothing,String}
    credit_path::Vector{String}
    h_mode::Symbol # Evidence-update compatibility only; selection always uses own-H penalties.
    forecast_balances::Dict{Union{Nothing,String},Any}
end
BasicLoop(goal;parent=nothing,threshold=2,probabilistic=false,seed=0,h_mode=:forecast_difference)=begin
    check(threshold>0 && parent!=goal,"loop_identity")
    check(h_mode in (:forecast_difference,:legacy),"loop_h_mode")
    # Stable actor/purpose stream; never Julia's process-randomized hash.
    stream=UInt64(seed)
    for b in codeunits(goal);stream=(stream ⊻ UInt64(b))*UInt64(0x100000001b3);end
    BasicLoop(goal,parent,0,threshold,Dict{String,MethodNode}(),0,nothing,nothing,Any[],probabilistic,Xoshiro(stream),stream,nothing,String[],h_mode,Dict{Union{Nothing,String},Any}())
end

# Read-only comparison for diagnostics and composing fields; no snapshot needed.
"Finite parent-H admission before expensive fields; never invents feasible methods."
function parent_candidates(s::BasicLoop,candidates)
    s.probabilistic && return candidates # all feasible alternatives retain probability
    # Saturated parent H must still expose every method even with a high threshold.
    level=s.H>=32 ? 2 : min(2,fld(s.H,s.threshold))
    limit=level==0 ? 2 : level==1 ? 4 : length(candidates)
    length(candidates)<=limit && return candidates
    uses=Dict{String,Int}()
    for event in s.events # already bounded to 32 accepted results
        uses[event.method]=get(uses,event.method,0)+1
    end
    # Familiar methods first, then current proposal priority and deterministic ID.
    key(c)=(-get(uses,c["method"],0),-c["priority"],c["method"])
    admitted=Any[]
    for c in candidates
        push!(admitted,c)
        sort!(admitted;by=key)
        length(admitted)>limit && pop!(admitted)
    end
    admitted
end

function ranked_method_choice(s::BasicLoop,candidates)
    isempty(candidates) && return nothing
    key(c)=begin
        n=get(s.methods,c["method"],nothing)
        last=n===nothing ? 0 : n.last_selected
        (-method_score_parts(s,c).score,Float64(last),c["method"])
    end
    selected=first(candidates);best=key(selected)
    for c in Iterators.drop(candidates,1)
        k=key(c)
        if isless(k,best);selected=c;best=k;end
    end
    selected
end

"Historical diagnostic only; cumulative failure is not a second selection penalty."
failure_repulsion(n::MethodNode)=log1p(n.failure_H_total)
function method_score_parts(s::BasicLoop,c)
    n=get(s.methods,c["method"]) do
        MethodNode(0,s.threshold,0)
    end
    learned=log1p(n.reward)
    # One unresolved difference belongs to this candidate. Legacy callers keep
    # their evidence updates, never parent-H flattening or a second failure sum.
    penalty=get(c,"forecast_H",n.H)/n.threshold
    # The frontier may already have priced the same unsuccessful observation
    # in priority. Charge only the additional difference for this cue.
    if penalty>0 && haskey(c,"cue_kind") && haskey(c,"mb_search_resistance") && s.h_mode==:forecast_difference
        penalty=max(0.,penalty-c["mb_search_resistance"]["penalty"])
    end
    repulsion=0.;temperature=1. # Stable diagnostic schema, not adjustable controls.
    score=c["priority"]+learned-penalty+get(c,"observation_log_prior",0.)
    (;learned,repulsion,penalty,temperature,score)
end
function method_distribution(s::BasicLoop,candidates)
    isempty(candidates) && return Float64[]
    length(candidates)==1 && return [1.]
    # Selection and diagnostic traces share exactly the same score components.
    scores=map(c->method_score_parts(s,c).score,candidates)
    relational_score_distribution(scores)
end
function method_choice(s::BasicLoop,candidates)
    isempty(candidates) && return nothing
    s.probabilistic ? candidates[argmax(method_distribution(s,candidates))] : ranked_method_choice(s,candidates)
end

include("reconsider_choice.jl")

"同じ関係の列挙数で重みを増やさず、最強の見込みをまとまりの代表にする。"
function relational_candidate_distribution(s::BasicLoop,candidates,relation_keys)
    length(candidates)==length(relation_keys) || error("candidate relation binding")
    probabilities=method_distribution(s,candidates)
    isempty(probabilities) && return probabilities
    totals=Dict{eltype(relation_keys),Float64}()
    peaks=Dict{eltype(relation_keys),Float64}()
    for (key,p) in zip(relation_keys,probabilities)
        totals[key]=get(totals,key,0.)+p
        peaks[key]=max(get(peaks,key,0.),p)
    end
    # 元の分布の共通正規化係数は最後に消える。乱数消費・候補順は変えない。
    adjusted=[p*peaks[key]/totals[key] for (key,p) in zip(relation_keys,probabilities)]
    adjusted./sum(adjusted)
end

function choose_method!(s::BasicLoop,candidates,source;reconsider=nothing,observe_distribution=nothing)
    check(s.trial===nothing,"loop_active_trial")
    if isempty(candidates)
        observe_distribution===nothing || observe_distribution(s,candidates,Float64[])
        return nothing # Unknown/blocked is not made feasible here.
    end
    names=[c["method"] for c in candidates]
    check(length(names)==length(unique(names)),"loop_duplicate_candidate")
    check(all(isfinite(c["priority"]) for c in candidates),"loop_score")
    check(all(isfinite(get(c,"observation_log_prior",0.)) for c in candidates),"loop_observation_score")
    check(all(c->!haskey(c,"decision_H") || (c["decision_H"] isa Real && isfinite(c["decision_H"]) && c["decision_H"]>=0),candidates),"loop_decision_H")
    check(all(c->!haskey(c,"forecast_H") || (c["forecast_H"] isa Real && !(c["forecast_H"] isa Bool) && isfinite(c["forecast_H"]) && c["forecast_H"]>=0),candidates),"loop_forecast_H")
    for name in names
        get!(s.methods,name) do
            MethodNode(0,s.threshold,0)
        end
    end
    probabilities=s.probabilistic ? method_distribution(s,candidates) : nothing
    # Read-only diagnostics on this exact list, before any draw or reconsideration.
    observe_distribution===nothing || observe_distribution(s,candidates,probabilities)
    selected=if probabilities===nothing
        method_choice(s,candidates)
    else
        u=rand(s.rng);index=length(candidates);cumulative=0.
        for i in eachindex(candidates)
            cumulative+=probabilities[i]
            if u<cumulative;index=i;break;end
        end
        candidates[index]
    end
    tentative_method=selected["method"]
    tentative_index=probabilities===nothing ? nothing : findfirst(c->c===selected,candidates)
    reconsidered=false
    if reconsider!==nothing
        # Observe/refine AFTER the one tentative choice, BEFORE registering any
        # trial. The callback must treat the candidate list as read-only and must
        # not resolve the tentative action as if it were executed. A callback may
        # use reconsider_method_choice! for one extra draw when scores change.
        # Freeze identity bindings before it runs; revised metadata is allowed.
        bindings=Dict(c["method"]=>c["question"] for c in candidates)
        tentative_snapshot=deepcopy(selected)
        revised=reconsider(deepcopy(selected),candidates)
        check(revised isa AbstractDict && haskey(revised,"method") && haskey(revised,"question"),"loop_reconsider_candidate")
        check(haskey(bindings,revised["method"]) && bindings[revised["method"]]==revised["question"],"loop_reconsider_binding")
        check(haskey(revised,"priority") && isfinite(revised["priority"]),"loop_reconsider_score")
        check(isfinite(get(revised,"observation_log_prior",0.)),"loop_reconsider_observation_score")
        check(!haskey(revised,"decision_H") || (revised["decision_H"] isa Real && isfinite(revised["decision_H"]) && revised["decision_H"]>=0),"loop_reconsider_decision_H")
        check(!haskey(revised,"forecast_H") || (revised["forecast_H"] isa Real && !(revised["forecast_H"] isa Bool) && isfinite(revised["forecast_H"]) && revised["forecast_H"]>=0),"loop_reconsider_forecast_H")
        reconsidered=!isequal(revised,tentative_snapshot)
        selected=revised
    end
    s.sequence+=1;s.methods[selected["method"]].last_selected=s.sequence
    s.trial=(source=source,method=selected["method"],question=selected["question"])
    out=copy(selected);out["selection_mode"]=s.probabilistic ? "probabilistic_H" : "weighted"
    if probabilities!==nothing
        out["selection_probability"]=reconsidered ? nothing : probabilities[tentative_index]
        out["candidate_count"]=length(candidates)
        out["failure_repulsion"]=method_score_parts(s,selected).repulsion
    end
    if reconsider!==nothing
        out["tentative_method"]=tentative_method
        out["tentative_selection_probability"]=probabilities===nothing ? nothing : probabilities[tentative_index]
        if reconsidered
            out["selection_mode"]="reconsidered"
            out["selection_probability"]=nothing # No inferred final conditional distribution.
        end
    end
    s.last_method=selected["method"];out
end

function resolve_method!(s::BasicLoop,source,method_value,goal_value;accepted=true,creditable=method_value===true,goal_H_increment=1,completion_reward=nothing,method_forecast=nothing,goal_forecast=nothing,goal_release=nothing)
    check(accepted,"loop_unaccepted_result")
    check(all(v===nothing || v isa Bool for v in (method_value,goal_value)),"loop_evidence")
    check(goal_H_increment isa Real && !(goal_H_increment isa Bool) && isfinite(goal_H_increment) && goal_H_increment>=0,"loop_goal_increment")
    check(completion_reward===nothing || (goal_value===true && completion_reward isa Real && !(completion_reward isa Bool) && isfinite(completion_reward) && completion_reward>=0),"loop_completion_reward")
    check(all(f->f===nothing || (f isa Tuple && length(f)==2 && all(x->x===nothing || (x isa Real && !(x isa Bool) && isfinite(x)),f)),(method_forecast,goal_forecast)),"loop_forecast_evidence")
    check(goal_release===nothing || (goal_value===true && goal_release isa Real && !(goal_release isa Bool) && isfinite(goal_release) && goal_release>=0),"loop_release_evidence")
    evidence=(source=source,method_value=method_value,goal_value=goal_value,creditable=creditable,goal_H_increment=goal_H_increment,completion_reward=completion_reward,method_forecast=method_forecast,goal_forecast=goal_forecast,goal_release=goal_release)
    if s.receipt!==nothing && s.receipt.source==source
        check(s.receipt==evidence,"loop_result_conflict");return false
    end
    check(s.trial!==nothing && s.trial.source==source,"loop_result_binding")
    n=s.methods[s.trial.method];before=n.H;parent_before=s.H
    if s.h_mode==:legacy
        method_value!==nothing && (n.H=method_value ? 0 : min(32,n.H+1))
        goal_value!==nothing && (s.H=goal_result_H(s.H,goal_value;increment=goal_H_increment))
    else
        # Boolean success/failure is not a forecast. Unmigrated callers leave H
        # unchanged rather than inventing a one-unit expectation or erasing H.
        method_forecast!==nothing && loop_forecast_difference!(s,s.trial.method,method_forecast...)
        goal_forecast!==nothing && loop_forecast_difference!(s,nothing,goal_forecast...)
    end
    # Keep distinct executed methods, not repetition counts. Credit is delayed
    # until this parent purpose is actually resolved, never for movement alone.
    if creditable || goal_value===true
        filter!(m->m!=s.trial.method,s.credit_path)
        push!(s.credit_path,s.trial.method)
        length(s.credit_path)>32 && popfirst!(s.credit_path)
    end
    released=s.h_mode==:forecast_difference && goal_release!==nothing ? loop_release_H!(s,nothing,goal_release) : 0.
    reward=s.h_mode==:forecast_difference ? (goal_value===true && completion_reward!==nothing ? Float64(completion_reward) : goal_release===nothing ? 0. : forecast_success_reward(1.,released)) :
        goal_value===true ? Float64(completion_reward===nothing ? max(0,parent_before-s.H) : completion_reward) : 0.
    credit=Dict{String,Float64}()
    failed=s.h_mode==:forecast_difference ? n.H>before : goal_value===false && method_value===false && goal_H_increment>0
    failure_H=s.h_mode==:forecast_difference ? max(0.,n.H-before) : parent_before
    if failed
        # Retain failure evidence separately; successful experience is not erased.
        n.failure_count+=1;n.failure_H_total+=failure_H
        filter!(m->m!=s.trial.method,s.credit_path)
    end
    if goal_value===true
        eligible=filter(m->haskey(s.methods,m),s.credit_path)
        if reward>0 && !isempty(eligible)
            for m in eligible
                credit[m]=reward/length(eligible)
                s.methods[m].reward+=credit[m]
            end
        end
        empty!(s.credit_path)
    end
    method_released=max(0.,before-n.H)
    # Successful steps update prediction residuals, not desirability. Credit is
    # delayed until the owning purpose completes with a measured cost advantage.
    method_reward=0.
    s.h_mode==:forecast_difference && goal_release!==nothing && forecast_reward_record!(s.forecast_balances[nothing],released,reward)
    push!(s.events,(source=source,method=s.trial.method,question=s.trial.question,
        E=method_value===nothing ? nothing : Int(!method_value),H_before=before,H_after=n.H,
        goal_E=goal_value===nothing ? nothing : Int(!goal_value),goal_H_before=parent_before,goal_H_after=s.H,goal_H_increment=s.h_mode==:forecast_difference ? max(0.,s.H-parent_before) : goal_H_increment,
        reward=reward,credit=credit,failed=failed,failure_H=failed ? failure_H : nothing,
        method_forecast=method_forecast,goal_forecast=goal_forecast,H_released=released,method_H_released=method_released,method_reward=method_reward))
    length(s.events)>32 && popfirst!(s.events)
    s.receipt=evidence;s.trial=nothing;true
end
loop_snapshot(s::BasicLoop)=D("goal"=>s.goal,"parent"=>s.parent,"H"=>s.H,"threshold"=>s.threshold,
    "h_mode"=>String(s.h_mode),"forecast_balances"=>D((k===nothing ? "parent" : "method:"*k)=>deepcopy(v) for (k,v) in s.forecast_balances),
    "probabilistic"=>s.probabilistic,"selection_seed"=>s.seed,"last_method"=>s.last_method,
    "credit_path"=>copy(s.credit_path),
    "sequence"=>s.sequence,"methods"=>D(k=>D("H"=>v.H,"threshold"=>v.threshold,"last_selected"=>v.last_selected,"reward"=>v.reward,
        "failure_count"=>v.failure_count,"failure_H_total"=>v.failure_H_total,"failure_repulsion"=>0.) for (k,v) in s.methods),
    "events"=>copy(s.events))

function search_candidates(move,target,loop)
    candidates=Any[D("method"=>"survey","action"=>"scan","priority"=>SEARCH_ACTION_BASE.scan,"question"=>"target_observed")]
    # Parent unresolved pressure expands current feasible alternatives; no action quota.
    if loop.probabilistic || target!==nothing || loop.H>=loop.threshold
        for row in move["energy"]["rows"]
            row["cost"]===nothing && continue
            index=parse(Int,row["ref"]);angle=deg2rad(Float64(ANGLES[index+1]))
            alignment=target===nothing ? 0. : cos(atan(target["right"],target["forward"])-angle)
            push!(candidates,D("method"=>"step_$(ANGLES[index+1])","action"=>"walk","direction"=>index,
                "priority"=>target===nothing ? SEARCH_ACTION_BASE.walk : 3.0 + alignment,
                "question"=>target===nothing ? "target_observed" : "target_nearer"))
        end
    end
    candidates
end

# Shared by the integrated observation-to-loop handoff and its regression checks.
function forecast_method_evidence(increment,goal,same_phase,value)
    within_estimate=increment!==nothing && iszero(increment) && !goal
    within_estimate ? nothing : (same_phase || value===true ? value : nothing)
end
