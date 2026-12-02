# 暫定固定: local setup or scene.symbol_requested_meeting runtime, default OFF.
# A performed, heard and seen request starts one meeting about an actually
# pointed display. The teacher/participant roles, joint attention, first teaching
# presentation and later point-back phases are provisional configured scaffolding.
# There is no daily timer, fixed food/category, fixed IDS membership or normal-LW
# hook in this protocol core (see symbol_requested_runtime.jl). Callers supply real sensor/execution receipts and the opportunity times
# (integer simulation microseconds); this adapter never manufactures those facts.
# Future replacement: learned teaching/participation goals and ordinary attention.
# Meaning/aliases/H remain in each owner's existing symbol MB. Group-word priority
# is only the existing, explicitly requested name_agreement context, not a support
# boost or H reset. Minimal records and receipt dedup live in the owner state and
# survive Serialization; no peer state/private ref enters a public meeting/event.
const SYMBOL_REQUESTED_MEETING_RULES=(records=SYMBOL_NAME_AGREEMENT_RULES.records,)

configured_symbol_requested_meeting_field(receipt,key,default=nothing)=
    configured_symbol_agreement_field(receipt,key,default)

function configured_symbol_requested_meeting_setup!(state,enabled=false)
    enabled isa Bool || error("requested symbol meeting flag must be Bool")
    if !enabled
        haskey(state,"symbol_requested_meeting") && (state["symbol_requested_meeting"]["enabled"]=false)
        return nothing
    end
    configured_symbol_mb_enabled(state) || error("requested meeting requires owner symbol MB")
    owner=get!(() -> D("enabled"=>true,"active"=>nothing,"requests"=>D(),
        "participations"=>D(),"records"=>Any[]),state,"symbol_requested_meeting")
    owner["enabled"]=true
    nothing
end

configured_symbol_requested_meeting_enabled(state)=configured_symbol_mb_enabled(state) &&
    get(get(state,"symbol_requested_meeting",D()),"enabled",false)

function configured_symbol_requested_meeting_record!(state,event,now;kwargs...)
    records=state["symbol_requested_meeting"]["records"]
    push!(records,D("event"=>String(event),"us"=>Int(now),(string(k)=>v for (k,v) in kwargs)...))
    length(records)>SYMBOL_REQUESTED_MEETING_RULES.records && popfirst!(records)
    nothing
end

configured_symbol_requested_meeting_string(value)=value isa AbstractString && !isempty(value)
configured_symbol_requested_meeting_time(value)=value isa Integer && !(value isa Bool) && value>=0

# Public request whitelist. display is a physical pointing handle, never a
# semantic/category identifier; reason reports the requester's public question.
function configured_symbol_requested_meeting_request(request)
    request isa Union{AbstractDict,NamedTuple} || return nothing
    fields=("id","speaker","addressee","word","reason","us","gesture","status","display")
    Set(string.(collect(keys(request))))==Set(fields) || return nothing
    public_request=D(key=>configured_symbol_requested_meeting_field(request,key) for key in fields)
    all(configured_symbol_requested_meeting_string(public_request[key]) for key in
        ("id","speaker","addressee","word","reason","display")) || return nothing
    symbol_expression_valid(public_request["word"]) || return nothing
    public_request["reason"] in ("unknown_word","reference_mismatch") || return nothing
    configured_symbol_requested_meeting_time(public_request["us"]) || return nothing
    public_request["gesture"]=="request_meeting" && public_request["status"]=="performed" || return nothing
    public_request
end

# The observation must be produced by the caller's sensor boundary. Explicitly
# bind actor, text and gesture as well as source/time: a public packet's claimed
# display alone is never evidence that this observer saw that display.
function configured_symbol_requested_meeting_observed(observation;observer,source,actor,text,gesture,
        now,display=nothing,visual=true)
    configured_symbol_requested_meeting_time(now) || return nothing
    field(key,default=nothing)=configured_symbol_requested_meeting_field(observation,key,default)
    field("observer")==observer && field("source")==source && field("actor")==actor &&
        field("us")==now && field("heard",false)===true && field("text")==text || return nothing
    gesture===nothing || field("gesture")==gesture || return nothing
    display===nothing || field("display")==display || return nothing
    if visual
        field("visible",false)===true && configured_symbol_requested_meeting_string(field("display")) &&
            configured_symbol_requested_meeting_string(field("appearance")) || return nothing
    end
    (observer=String(observer),source=String(source),actor=String(actor),text=String(text),
        gesture=field("gesture"),us=Int(now),heard=true,visible=field("visible",false),
        display=field("display"),appearance=visual ? String(field("appearance")) : nothing)
end

# The immutable identity is stored separately in the owner's local controller.
# Public snapshots carry no object ref, appearance memory or learner dictionary.
function configured_symbol_requested_meeting_identity(meeting)
    (request_id=meeting["request_id"],requester=meeting["requester"],teacher=meeting["teacher"],
        group=meeting["group"],proposal=meeting["proposal"],word=meeting["word"],
        display=meeting["display"],members=Tuple(meeting["members"]),opened_us=meeting["opened_us"])
end

function configured_symbol_requested_meeting_open!(teacher_state,request,observation;members,now)
    configured_symbol_requested_meeting_enabled(teacher_state) || return nothing
    public_request=configured_symbol_requested_meeting_request(request)
    public_request===nothing && return nothing
    teacher=teacher_state["actor"]
    public_request["addressee"]==teacher && public_request["us"]==now || return nothing
    member_ids=String.(collect(members))
    !isempty(member_ids) && all(member->!isempty(member),member_ids) && length(unique(member_ids))==length(member_ids) ||
        error("invalid requested meeting members")
    public_request["speaker"] in member_ids || return nothing
    observed=configured_symbol_requested_meeting_observed(observation;observer=teacher,
        source=public_request["id"],actor=public_request["speaker"],text=public_request["word"],
        gesture="request_meeting",display=public_request["display"],now)
    observed===nothing && return nothing
    owner=teacher_state["symbol_requested_meeting"]
    previous=get(owner["requests"],public_request["id"],nothing)
    if previous!==nothing
        previous["request"]==public_request && previous["observation"]==observed &&
            Set(previous["meeting"]["members"])==Set(member_ids) || error("conflicting requested meeting receipt")
        return previous["meeting"]
    end
    active=owner["active"]
    if active!==nothing
        active_meeting=owner["requests"][active]["meeting"]
        active_meeting["status"]=="complete" && now>=active_meeting["updated_us"] || return nothing
        owner["active"]=nothing
    end
    memory=teacher_state["symbol_mb_language"]["memory"]
    memory["pending"]===nothing || return nothing
    teacher_ref,payload=configured_symbol_mb_object!(teacher_state,observed.appearance)
    payload["samples"]+=1;payload["last_us"]=Int(now)
    # Name only this teacher's observed target. The requester's word is a public
    # question; it is not imported as a correct label or looked up in peer MBs.
    word=symbol_name!(memory,teacher_ref)
    group="requested-name:"*bytes2hex(sha256(repr((String(teacher),public_request["id"]))))
    meeting=D("request_id"=>public_request["id"],"requester"=>public_request["speaker"],
        "teacher"=>teacher,"group"=>group,"proposal"=>group*":proposal","word"=>word,
        "display"=>observed.display,"members"=>copy(member_ids),"confirmations"=>D(),
        "status"=>"present","opened_us"=>Int(now),"updated_us"=>Int(now),"announcement"=>nothing)
    owner["requests"][public_request["id"]]=D("request"=>public_request,"observation"=>observed,
        "identity"=>configured_symbol_requested_meeting_identity(meeting),"meeting"=>meeting,
        "appearance"=>observed.appearance,"reply_receipts"=>D())
    owner["active"]=public_request["id"]
    configured_symbol_requested_meeting_record!(teacher_state,"opened",now;
        request_id=meeting["request_id"],proposal=meeting["proposal"],display=meeting["display"],word)
    meeting
end

# Public presentation envelope only. The caller must actually present/speak and
# obtain a receiver sensor receipt before present! can consume it. A fresh time
# identifies a new presentation, not permission to retry one observation's RNG.
function configured_symbol_requested_meeting_presentation(meeting;now)
    configured_symbol_requested_meeting_time(now) && now>=meeting["opened_us"] || return nothing
    meeting["status"]=="present" || return nothing
    D("id"=>meeting["proposal"]*":presentation:$now","speaker"=>meeting["teacher"],
        "word"=>meeting["word"],"display"=>meeting["display"],"request_id"=>meeting["request_id"],
        "group"=>meeting["group"],"proposal"=>meeting["proposal"],"us"=>Int(now),"gesture"=>"show")
end

function configured_symbol_requested_meeting_present!(participant_state,meeting,observation;now)
    configured_symbol_requested_meeting_enabled(participant_state) || return nothing
    actor=participant_state["actor"];actor in meeting["members"] || return nothing
    event=configured_symbol_requested_meeting_presentation(meeting;now)
    event===nothing && return nothing
    observed=configured_symbol_requested_meeting_observed(observation;observer=actor,source=event["id"],
        actor=meeting["teacher"],text=meeting["word"],gesture="show",display=meeting["display"],now)
    observed===nothing && return nothing
    owner=participant_state["symbol_requested_meeting"]
    participation=get(owner["participations"],meeting["proposal"],nothing)
    if participation!==nothing
        participation["identity"]==configured_symbol_requested_meeting_identity(meeting) || error("conflicting requested proposal")
        previous=get(participation["presentations"],event["id"],nothing)
        if previous!==nothing
            previous.observation==observed || error("conflicting requested presentation")
            return deepcopy(previous.plan)
        end
        participation["confirmed"]===nothing || return nothing
        now>participation["last_us"] || return nothing
    end
    memory=participant_state["symbol_mb_language"]["memory"]
    memory["pending"]===nothing || return nothing
    if participation===nothing
        configured_symbol_agreement_setup!(participant_state,true;group=meeting["group"],members=meeting["members"])
        participation=D("identity"=>configured_symbol_requested_meeting_identity(meeting),
            "presentations"=>D(),"plans"=>D(),"performed"=>D(),"announcements"=>D(),
            "confirmed"=>nothing,"completed_proposal"=>nothing,"last_us"=>Int(now))
        owner["participations"][meeting["proposal"]]=participation
    end
    agreement_group=configured_symbol_agreement_group(participant_state,meeting["group"])
    agreement_group===nothing && return nothing
    meeting["proposal"] in agreement_group["closed_proposals"] && return nothing
    own_ref,payload=configured_symbol_mb_object!(participant_state,observed.appearance)
    payload["samples"]+=1;payload["last_us"]=Int(now)
    meaning_source="requested-meaning:"*event["id"]*":"*actor
    decision=nothing
    if isempty(participation["presentations"])
        # First co-observation teaches the proposal. It cannot confirm itself.
        symbol_observe_expression!(memory,meaning_source,meeting["word"],Dict(own_ref=>1.))
    else
        # Freeze the prediction before the fresh comparable presentation updates
        # it. One draw per event; a mistaken draw remains a question this round.
        decision=symbol_begin!(memory,meeting["word"],meaning_source)
        decision===nothing ? symbol_observe_expression!(memory,meaning_source,meeting["word"],Dict(own_ref=>1.)) :
            symbol_feedback!(memory,meaning_source,Dict(own_ref=>1.))
    end
    point=decision!==nothing && decision.ref==own_ref
    plan=D("id"=>event["id"]*":reply:"*actor,"actor"=>actor,"text"=>meeting["word"],
        "gesture"=>point ? "point" : "question","display"=>meeting["display"],"us"=>Int(now),
        "status"=>"planned","request_id"=>meeting["request_id"],"group"=>meeting["group"],
        "proposal"=>meeting["proposal"])
    participation["presentations"][event["id"]]=(observation=observed,plan=deepcopy(plan))
    participation["plans"][plan["id"]]=(plan=deepcopy(plan),decision=decision)
    participation["last_us"]=Int(now)
    configured_symbol_requested_meeting_record!(participant_state,point ? "point_planned" : "question_planned",now;
        proposal=meeting["proposal"],source=event["id"],word=meeting["word"])
    plan
end

# Only the physical executor can produce receipt.status == performed. A proposed
# point returned by present! is not an agreement. The completed feedback checked
# by name_agreement is owned by this participant and predates this actual reply.
function configured_symbol_requested_meeting_perform!(participant_state,meeting,plan,receipt;now)
    configured_symbol_requested_meeting_enabled(participant_state) || return nothing
    configured_symbol_requested_meeting_time(now) || return nothing
    participation=get(participant_state["symbol_requested_meeting"]["participations"],meeting["proposal"],nothing)
    participation===nothing && return nothing
    participation["identity"]==configured_symbol_requested_meeting_identity(meeting) || return nothing
    plan_id=configured_symbol_requested_meeting_field(plan,"id")
    stored=get(participation["plans"],plan_id,nothing);stored===nothing && return nothing
    stored.plan==plan || return nothing
    field(key,default=nothing)=configured_symbol_requested_meeting_field(receipt,key,default)
    field("status")=="performed" && field("us")==now && now>=stored.plan["us"] || return nothing
    all(field(key)==stored.plan[key] for key in ("id","actor","text","gesture","display")) || return nothing
    public_reply=merge(deepcopy(stored.plan),D("us"=>Int(now),"status"=>"performed"))
    previous=get(participation["performed"],plan_id,nothing)
    if previous!==nothing
        previous==public_reply || error("conflicting requested point execution")
        return deepcopy(previous)
    end
    meeting["status"]=="present" || return nothing
    now>=participation["last_us"] || return nothing
    if public_reply["gesture"]=="point"
        # Several fresh presentations may have prepared points before any was
        # executed. Keep the first performed confirmation ID stable: the teacher
        # independently retains that public reply ID for the final announcement.
        participation["confirmed"]===nothing || return nothing
        decision=stored.decision
        decision!==nothing || return nothing
        configured_symbol_agreement_confirm!(participant_state,meeting["group"],meeting["proposal"],decision;
            now,receipt=public_reply) || return nothing
        symbol_mark_used!(participant_state["symbol_mb_language"]["memory"],decision.word,decision.ref;
            source=public_reply["id"],role="spoken",now)
        participation["confirmed"]=public_reply["id"]
    end
    participation["performed"][plan_id]=deepcopy(public_reply)
    participation["last_us"]=Int(now)
    configured_symbol_requested_meeting_record!(participant_state,"reply_performed",now;
        proposal=meeting["proposal"],source=public_reply["id"],gesture=public_reply["gesture"])
    public_reply
end

# A teacher only receives a public reply and ITS OWN sensor receipt. In particular
# neither a peer MB nor the peer's local confirmation table is an argument here.
function configured_symbol_requested_meeting_reply!(teacher_state,meeting,reply,observation;now)
    configured_symbol_requested_meeting_enabled(teacher_state) || return false
    controller=get(teacher_state["symbol_requested_meeting"]["requests"],meeting["request_id"],nothing)
    controller===nothing && return false
    controller["identity"]==configured_symbol_requested_meeting_identity(meeting) || return false
    teacher_state["actor"]==meeting["teacher"] || return false
    field(key,default=nothing)=configured_symbol_requested_meeting_field(reply,key,default)
    field("status")=="performed" && field("gesture")=="point" && field("us")==now || return false
    field("actor") in meeting["members"] && configured_symbol_requested_meeting_string(field("id")) || return false
    all(field(key)==meeting[key] for key in ("request_id","group","proposal","display")) || return false
    field("text")==meeting["word"] || return false
    observed=configured_symbol_requested_meeting_observed(observation;observer=teacher_state["actor"],
        source=field("id"),actor=field("actor"),text=meeting["word"],gesture="point",display=meeting["display"],now)
    observed!==nothing && observed.appearance==controller["appearance"] || return false
    public_receipt=(id=String(field("id")),actor=String(field("actor")),text=String(field("text")),
        display=String(field("display")),us=Int(now),observation=observed)
    previous=get(controller["reply_receipts"],public_receipt.id,nothing)
    if previous!==nothing
        previous==public_receipt || error("conflicting requested public reply")
        return false
    end
    authoritative=controller["meeting"]
    authoritative["status"]=="present" && now>=authoritative["updated_us"] || return false
    haskey(authoritative["confirmations"],public_receipt.actor) && return false
    public_receipt.id in values(authoritative["confirmations"]) && return false
    controller["reply_receipts"][public_receipt.id]=public_receipt
    authoritative["confirmations"][public_receipt.actor]=public_receipt.id
    authoritative["updated_us"]=Int(now)
    if all(member->haskey(authoritative["confirmations"],member),authoritative["members"])
        authoritative["status"]="ready"
    end
    if meeting!==authoritative
        empty!(meeting);merge!(meeting,deepcopy(authoritative))
    end
    configured_symbol_requested_meeting_record!(teacher_state,"public_reply_confirmed",now;
        proposal=meeting["proposal"],actor=public_receipt.actor,source=public_receipt.id)
    true
end

# Calling this is the explicit configured announcement opportunity. Completion
# here means the teacher has announced after every public point-back; it does NOT
# assert that everyone heard or privately adopted it. Each owner must call hear!.
# The returned event is stable on replay, and complete meetings never auto-reopen.
# Resolve the authoritative teacher record even when the caller passes a detached
# public snapshot after saving/restoring or receiving a copied meeting packet.
function configured_symbol_requested_meeting_announce(teacher_state,meeting;now)
    configured_symbol_requested_meeting_enabled(teacher_state) || return nothing
    controller=get(teacher_state["symbol_requested_meeting"]["requests"],meeting["request_id"],nothing)
    controller===nothing && return nothing
    controller["identity"]==configured_symbol_requested_meeting_identity(meeting) || return nothing
    teacher_state["actor"]==meeting["teacher"] || return nothing
    authoritative=controller["meeting"]
    previous=authoritative["announcement"]
    if previous!==nothing
        if meeting!==authoritative
            empty!(meeting);merge!(meeting,deepcopy(authoritative))
        end
        return deepcopy(previous)
    end
    configured_symbol_requested_meeting_time(now) && now>=authoritative["updated_us"] || return nothing
    authoritative["status"]=="ready" || return nothing
    confirmations=authoritative["confirmations"]
    Set(keys(confirmations))==Set(authoritative["members"]) &&
        length(unique(collect(values(confirmations))))==length(confirmations) || return nothing
    announcement=D("id"=>authoritative["proposal"]*":announcement","speaker"=>authoritative["teacher"],
        "word"=>authoritative["word"],"display"=>authoritative["display"],"request_id"=>authoritative["request_id"],
        "group"=>authoritative["group"],"proposal"=>authoritative["proposal"],"members"=>copy(authoritative["members"]),
        "confirmation_ids"=>copy(confirmations),"us"=>Int(now),"status"=>"performed","gesture"=>"announce")
    authoritative["announcement"]=deepcopy(announcement)
    authoritative["status"]="complete";authoritative["updated_us"]=Int(now)
    if meeting!==authoritative
        empty!(meeting);merge!(meeting,deepcopy(authoritative))
    end
    configured_symbol_requested_meeting_record!(teacher_state,"announced",now;
        request_id=authoritative["request_id"],proposal=authoritative["proposal"],source=announcement["id"])
    announcement
end

function configured_symbol_requested_meeting_hear!(participant_state,announcement,observation;now)
    configured_symbol_requested_meeting_enabled(participant_state) || return false
    field(key,default=nothing)=configured_symbol_requested_meeting_field(announcement,key,default)
    field("us")==now && field("status")=="performed" && field("gesture")=="announce" || return false
    participation=get(participant_state["symbol_requested_meeting"]["participations"],field("proposal"),nothing)
    participation===nothing && return false
    identity=participation["identity"]
    all(field(key)==getproperty(identity,Symbol(key)) for key in ("request_id","group","proposal","word","display")) || return false
    field("speaker")==identity.teacher && Tuple(field("members",()))==identity.members || return false
    field("id")==identity.proposal*":announcement" || return false
    actor=participant_state["actor"]
    observed=configured_symbol_requested_meeting_observed(observation;observer=actor,source=field("id"),
        actor=identity.teacher,text=identity.word,gesture="announce",display=identity.display,now,visual=false)
    observed===nothing && return false
    confirmations=field("confirmation_ids")
    confirmations isa AbstractDict || return false
    own_id=get(confirmations,actor,nothing)
    own_id!==nothing && own_id==participation["confirmed"] || return false
    public_announcement=(id=String(field("id")),us=Int(now),confirmations=copy(confirmations),observation=observed)
    previous=get(participation["announcements"],field("id"),nothing)
    if previous!==nothing
        previous==public_announcement || error("conflicting requested announcement")
        return false
    end
    now>=participation["last_us"] || return false
    accepted=configured_symbol_agreement_announce!(participant_state,identity.group,identity.proposal,identity.word,confirmations;
        source=field("id"),now,receipt=(id=field("id"),observer=actor,display=identity.display,heard=true,us=Int(now)))
    accepted || return false
    participation["announcements"][field("id")]=public_announcement
    participation["completed_proposal"]=identity.proposal
    participation["last_us"]=Int(now)
    group=configured_symbol_agreement_group(participant_state,identity.group)
    own_ref=group["confirmations"][own_id].ref
    symbol_mark_used!(participant_state["symbol_mb_language"]["memory"],identity.word,own_ref;
        source=field("id"),role="heard",now)
    configured_symbol_requested_meeting_record!(participant_state,"agreement_heard",now;
        request_id=identity.request_id,proposal=identity.proposal,source=field("id"))
    true
end
