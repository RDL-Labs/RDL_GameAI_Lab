# 暫定固定。局所のexplicit setup、またはscene.symbol_requested_meetingで有効化、既定OFF。
# 聞いた語と後続の指示対象だけを本人のMBで比較する。別名・価格拒否・無観測を
# 意味の失敗にしない。質問/保留/教官要請という役割と初期見込み・費用は暫定値。
# 将来は通常の交流目的、共同注意、本人の経験による見込みへ置換する。
# 記録は全証拠を保存するため未圧縮。通常接続はsymbol_requested_runtime.jlへ隔離。
const SYMBOL_REPAIR_LOCAL_RULES=(unknown_need=1.,
    peer_expected=.55,teacher_expected=.85,peer_cost=.08,teacher_cost=.15)
configured_symbol_repair_field(value,key,default=nothing)=
    configured_symbol_agreement_field(value,key,default)

function configured_symbol_repair_setup!(state,enabled=false;seed=1)
    enabled isa Bool || error("symbol repair flag must be Bool")
    if !enabled
        haskey(state,"symbol_repair") && (state["symbol_repair"]["enabled"]=false)
        return nothing
    end
    configured_symbol_mb_enabled(state) || error("symbol repair requires owner MB")
    repair=get!(() -> D("enabled"=>true,"utterances"=>D(),"issues"=>D(),"choices"=>D(),
        "requests"=>D(),"loop"=>BasicLoop(state["actor"]*":symbol-repair";
            probabilistic=true,seed),"records"=>Any[]),state,"symbol_repair")
    repair["enabled"]=true
    nothing
end
configured_symbol_repair_enabled(state)=configured_symbol_mb_enabled(state) &&
    get(get(state,"symbol_repair",D()),"enabled",false)
configured_symbol_repair_issue_id(peer,word)=repr((String(peer),String(word)))

function configured_symbol_repair_issue!(state,event,reason,need,now)
    repair=state["symbol_repair"];issue_id=configured_symbol_repair_issue_id(event.speaker,event.text)
    issue=get!(() -> D("id"=>issue_id,"peer"=>event.speaker,"word"=>event.text,
        "reason"=>reason,"need"=>0.,"status"=>"open","sources"=>String[]),repair["issues"],issue_id)
    # Outstanding communicative need, not another semantic H accumulator.
    issue["need"]=max(issue["need"],Float64(need));issue["reason"]=reason
    issue["status"]="open";push!(issue["sources"],event.id)
    push!(repair["records"],D("event"=>reason,"source"=>event.id,"issue_id"=>issue_id,"us"=>Int(now)))
    issue
end

function configured_symbol_repair_listen!(state,event;heard=true,
        now=configured_symbol_repair_field(event,"us"),context=Dict())
    configured_symbol_repair_enabled(state) && heard===true || return nothing
    field(key)=configured_symbol_repair_field(event,key)
    all(key->field(key) isa AbstractString && !isempty(field(key)),("id","speaker","text")) ||
        error("invalid symbol repair utterance")
    field("us") isa Integer && !(field("us") isa Bool) && field("us")==now && now>=0 ||
        error("invalid symbol repair time")
    symbol_expression_valid(field("text")) || return nothing
    public_event=(id=String(field("id")),speaker=String(field("speaker")),text=String(field("text")),us=Int(now))
    repair=state["symbol_repair"];memory=state["symbol_mb_language"]["memory"]
    local_context=symbol_activations(memory,context)
    previous=get(repair["utterances"],public_event.id,nothing)
    if previous!==nothing
        previous["event"]==public_event && previous["context"]==local_context || error("conflicting repair utterance")
        return previous["decision"]
    end
    memory["pending"]===nothing || return nothing
    source="symbol-repair:"*public_event.id
    decision=symbol_begin!(memory,public_event.text,source;context=local_context)
    repair["utterances"][public_event.id]=D("event"=>public_event,"context"=>local_context,
        "decision"=>decision,"source"=>source,"closed"=>false,"comparison"=>nothing)
    decision===nothing && configured_symbol_repair_issue!(state,public_event,"unknown_word",
        SYMBOL_REPAIR_LOCAL_RULES.unknown_need,now)
    decision
end

function configured_symbol_repair_compare!(state,event_id,own_activations;now,comparable=true)
    configured_symbol_repair_enabled(state) || return nothing
    repair=state["symbol_repair"];memory=state["symbol_mb_language"]["memory"]
    utterance=repair["utterances"][String(event_id)];event=utterance["event"]
    now isa Integer && !(now isa Bool) && now>=event.us || error("invalid repair comparison time")
    comparable isa Bool || error("invalid repair comparison scope")
    observed=comparable && own_activations!==nothing ? symbol_activations(memory,own_activations) : nothing
    evidence=(observed=observed,comparable=comparable,us=Int(now))
    if utterance["closed"]
        utterance["comparison"]==evidence || error("conflicting repair comparison")
        return get(repair["issues"],configured_symbol_repair_issue_id(event.speaker,event.text),nothing)
    end
    decision=utterance["decision"]
    has_evidence=observed!==nothing && !isempty(observed)
    if decision===nothing
        has_evidence && symbol_observe_expression_context!(memory,:repair_observation,event.id,event.text,observed)
    else
        symbol_feedback!(memory,utterance["source"],observed)
        if has_evidence
            result=get(observed,decision.ref,0.)/max(1.,sum(values(observed)))
            residual=max(0.,decision.expected-result)
            if residual>0
                configured_symbol_repair_issue!(state,event,"reference_mismatch",residual,now)
            elseif length(observed)==1 && result==1.
                issue=get(repair["issues"],configured_symbol_repair_issue_id(event.speaker,event.text),nothing)
                if issue!==nothing
                    issue["status"]="resolved";issue["need"]=0.
                    push!(repair["records"],D("event"=>"reference_confirmed","source"=>event.id,"us"=>Int(now)))
                end
            end
        end
    end
    utterance["closed"]=true;utterance["comparison"]=evidence
    get(repair["issues"],configured_symbol_repair_issue_id(event.speaker,event.text),nothing)
end

function configured_symbol_repair_candidates(state,issue_id;teacher_available=true,peer_available=true)
    configured_symbol_repair_enabled(state) || return Any[]
    teacher_available isa Bool && peer_available isa Bool || error("invalid repair availability")
    issue=state["symbol_repair"]["issues"][String(issue_id)]
    issue["status"]=="open" && issue["need"]>0 || return Any[]
    rules=SYMBOL_REPAIR_LOCAL_RULES
    rows=Any[D("method"=>"hold","question"=>"meaning_resolved","priority"=>0.,"expected"=>0.)]
    peer_available && push!(rows,D("method"=>"confirm_peer","question"=>"meaning_resolved",
        "priority"=>issue["need"]*rules.peer_expected-rules.peer_cost,"expected"=>rules.peer_expected))
    teacher_available && push!(rows,D("method"=>"request_teacher","question"=>"meaning_resolved",
        "priority"=>issue["need"]*rules.teacher_expected-rules.teacher_cost,"expected"=>rules.teacher_expected))
    rows
end

function configured_symbol_repair_choose!(state,issue_id,source;teacher_available=true,peer_available=true)
    configured_symbol_repair_enabled(state) || return nothing
    repair=state["symbol_repair"];source=String(source);issue=repair["issues"][String(issue_id)]
    isempty(source) && error("repair choice source required")
    previous=get(repair["choices"],source,nothing)
    if previous!==nothing
        previous["plan"]["issue_id"]==issue_id || error("conflicting repair choice")
        return deepcopy(previous["plan"])
    end
    repair["loop"].trial===nothing || return nothing
    # A fresh arbitrary source is not new evidence: do not redraw until the
    # issue or actually observed availability changes.
    signature=(issue_id=String(issue_id),sources=Tuple(issue["sources"]),need=issue["need"],
        teacher_available=teacher_available,peer_available=peer_available)
    any(row->row["signature"]==signature,values(repair["choices"])) && return nothing
    candidates=configured_symbol_repair_candidates(state,issue_id;teacher_available,peer_available)
    selected=choose_method!(repair["loop"],candidates,source)
    selected===nothing && return nothing
    plan=D("id"=>source,"actor"=>state["actor"],"method"=>selected["method"],
        "issue_id"=>String(issue_id),"word"=>issue["word"],"expected"=>selected["expected"],
        "status"=>"selected")
    repair["choices"][source]=D("plan"=>deepcopy(plan),"signature"=>signature,
        "candidates"=>deepcopy(candidates),"finished"=>false,"outcome"=>nothing)
    push!(repair["records"],D("event"=>"choice","source"=>source,"method"=>plan["method"]))
    plan
end

function configured_symbol_repair_request!(state,plan,teacher;now,receipt)
    configured_symbol_repair_enabled(state) || return nothing
    repair=state["symbol_repair"];source=get(plan,"id",nothing)
    choice=get(repair["choices"],source,nothing)
    choice!==nothing && choice["plan"]==plan || return nothing
    plan["method"]=="request_teacher" || return nothing
    field(key,default=nothing)=configured_symbol_repair_field(receipt,key,default)
    teacher isa AbstractString && !isempty(teacher) && teacher!=state["actor"] || return nothing
    now isa Integer && !(now isa Bool) && now>=0 || return nothing
    field("id")==source && field("actor")==state["actor"] && field("text")==plan["word"] &&
        field("us")==now && field("status")=="performed" && field("gesture")=="request_meeting" &&
        field("display") isa AbstractString && !isempty(field("display")) || return nothing
    issue=repair["issues"][plan["issue_id"]]
    request=D("id"=>source,"speaker"=>state["actor"],"addressee"=>String(teacher),"word"=>plan["word"],
        "reason"=>issue["reason"],"display"=>String(field("display")),"us"=>Int(now),
        "gesture"=>"request_meeting","status"=>"performed")
    previous=get(repair["requests"],source,nothing)
    if previous!==nothing
        previous==request || error("conflicting repair request")
        return deepcopy(previous)
    end
    choice["finished"] && return nothing
    issue["status"]=="open" || return nothing
    repair["requests"][source]=deepcopy(request);issue["status"]="requested"
    push!(repair["records"],D("event"=>"requested","source"=>source,"us"=>Int(now)))
    request
end

# The caller supplies only an actual outcome of this repair attempt, not a trade
# acceptance bit. Meeting completion has its stricter owner-heard boundary below.
function configured_symbol_repair_finish!(state,source;observed=nothing)
    configured_symbol_repair_enabled(state) || return false
    observed===nothing || (observed isa Real && !(observed isa Bool) && isfinite(observed) && 0<=observed<=1) ||
        error("invalid repair outcome")
    repair=state["symbol_repair"];choice=repair["choices"][String(source)]
    if choice["finished"]
        choice["outcome"]==observed || error("conflicting repair result")
        return false
    end
    resolve_method!(repair["loop"],String(source),nothing,nothing;creditable=false,goal_H_increment=0.,
        method_forecast=observed===nothing ? nothing : (choice["plan"]["expected"],Float64(observed)))
    choice["finished"]=true;choice["outcome"]=observed
    issue=repair["issues"][choice["plan"]["issue_id"]]
    issue["status"]=="requested" && (issue["status"]="open")
    true
end

function configured_symbol_repair_meeting_result!(state,request_id,announcement;now)
    configured_symbol_repair_enabled(state) || return false
    repair=state["symbol_repair"];request=get(repair["requests"],String(request_id),nothing)
    request===nothing && return false
    field(key)=configured_symbol_repair_field(announcement,key)
    field("request_id")==request_id && field("speaker")==request["addressee"] &&
        field("display")==request["display"] && field("us")==now || return false
    group=configured_symbol_agreement_group(state,field("group"))
    group===nothing && return false
    # Only an announcement actually accepted by this owner's hearing/confirmation
    # adapter may settle the repair. Teacher all-confirmed alone is insufficient.
    haskey(group["announcements"],field("id")) || return false
    own=group["announcements"][field("id")]
    own.proposal_id==field("proposal") && own.word==field("word") && own.display==field("display") || return false
    configured_symbol_agreement_word(state,own.ref;group=field("group"))==own.word || return false
    choice=repair["choices"][String(request_id)]
    choice["finished"] && return false
    configured_symbol_repair_finish!(state,request_id;observed=1.)
    issue=repair["issues"][choice["plan"]["issue_id"]]
    issue["status"]="resolved";issue["need"]=0.
    true
end
