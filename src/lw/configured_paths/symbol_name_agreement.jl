# 暫定固定: scene.symbol_consensus_meeting（既定OFF）の教官主導の合意手順でだけ有効化する。
# 公開の全員確認を実際に聞き、自分も対象を指し返していた本人のMBに、
# 「この集団ではこの語を使う」という文脈関係を残す。意味そのものの正解、
# 他者のprivate ref、他者の辞書は受け取らない。通常発語の文脈優先は設定経路で
# 明示的に行い、巨大な支持量・報酬・Hの書換えで合意を捏造しない。
# 将来は相手/集団の想起と共同注意からこの文脈を選び、矛盾時の再交渉へ置換する。
const SYMBOL_NAME_AGREEMENT_RULES=(records=SYMBOL_MB_LANGUAGE_RULES.records,)

function configured_symbol_agreement_setup!(state,enabled;group="home",members=IDS,
        allow_member_join=false,now=nothing)
    enabled isa Bool || error("symbol agreement flag must be Bool")
    allow_member_join isa Bool || error("symbol agreement member join flag must be Bool")
    if !configured_symbol_mb_enabled(state)
        enabled && error("symbol agreement requires owner MB language")
        return nothing
    end
    channel=state["symbol_mb_language"]
    if !enabled
        haskey(channel,"name_agreements") && (channel["name_agreements"]["enabled"]=false)
        return nothing
    end
    group_id=String(group);isempty(group_id) && error("symbol agreement group must be nonempty")
    member_ids=String.(collect(members))
    isempty(member_ids) && error("symbol agreement group must have members")
    all(member->!isempty(member),member_ids) && length(unique(member_ids))==length(member_ids) || error("invalid symbol agreement members")
    state["actor"] in member_ids || error("symbol agreement owner is not a group member")
    agreement_state=get!(() -> D("enabled"=>true,"groups"=>D(),"records"=>Any[]),channel,"name_agreements")
    if haskey(agreement_state["groups"],group_id)
        agreement_group=agreement_state["groups"][group_id]
        previous_members=agreement_group["members"]
        if Set(previous_members)!=Set(member_ids)
            allow_member_join || error("symbol agreement group membership changed")
            issubset(Set(previous_members),Set(member_ids)) || error("symbol agreement only supports member additions")
            now isa Integer && !(now isa Bool) && now>=0 || error("symbol agreement member join requires time")
            # 暫定固定: 教官会議の公開名簿を追加加入時だけ更新する。
            # allow_member_join=false が既定。古い確認/合意を新しい名簿で
            # 再利用せず、旧提案は閉じる。過去のconfirmed_by・関係・語彙・Hは
            # 保持し、加入者へ知識や同意を与えない。将来は観測した加入表明へ置換。
            previous_proposals=sort!(String.(collect(keys(agreement_group["proposals"]))))
            union!(agreement_group["closed_proposals"],previous_proposals)
            agreement_group["members"]=copy(member_ids)
            configured_symbol_agreement_record!(state,"members_joined",now;group=group_id,
                previous_members=copy(previous_members),members=copy(member_ids),
                added_members=[member for member in member_ids if !(member in previous_members)],
                closed_previous_proposals=previous_proposals)
        end
    else
        agreement_state["groups"][group_id]=D("members"=>copy(member_ids),"confirmations"=>D(),"proposals"=>D(),
            "announcements"=>D(),"relations"=>D(),"closed_proposals"=>Set{String}())
    end
    agreement_state["enabled"]=true
    nothing
end

function configured_symbol_agreement_group(state,group)
    configured_symbol_mb_enabled(state) || return nothing
    agreement_state=get(state["symbol_mb_language"],"name_agreements",nothing)
    agreement_state!==nothing && agreement_state["enabled"] || return nothing
    get(agreement_state["groups"],String(group),nothing)
end

configured_symbol_agreement_field(receipt,key,default=nothing)=receipt isa NamedTuple ?
    get(receipt,Symbol(key),default) : receipt isa AbstractDict ? get(receipt,String(key),default) : default

function configured_symbol_agreement_record!(state,event,now;kwargs...)
    records=state["symbol_mb_language"]["name_agreements"]["records"]
    push!(records,D("event"=>String(event),"us"=>Int(now),(string(k)=>v for (k,v) in kwargs)...))
    length(records)>SYMBOL_NAME_AGREEMENT_RULES.records && popfirst!(records)
    nothing
end

function configured_symbol_agreement_live_link(state,word,ref)
    memory=state["symbol_mb_language"]["memory"]
    symbol_expression_live(memory,word,ref)
end

# Sleep can retire a word relation while retaining its evidence and target MB.
# Close every proposal tied to that owner-local relation, including a point-back
# confirmation whose group announcement has not yet arrived. Otherwise relearning
# the same letter would silently reactivate an old agreement or allow a delayed
# announcement to adopt it. Disabled agreement contexts must also be invalidated
# so that toggling the protocol back on cannot resurrect their stale proposals.
# Returns the number of newly closed proposal IDs; repeated retirement is inert.
function configured_symbol_agreement_forget!(state,forgotten;now)
    channel=get(state,"symbol_mb_language",nothing)
    channel===nothing && return 0
    agreement_state=get(channel,"name_agreements",nothing)
    agreement_state===nothing && return 0
    forgotten_pairs=Set{Tuple{String,String}}()
    for entry in forgotten
        word=configured_symbol_agreement_field(entry,"word")
        ref=configured_symbol_agreement_field(entry,"ref")
        symbol_valid_word(word) && ref isa AbstractString && haskey(channel["memory"]["targets"],ref) ||
            error("symbol forgotten relation must belong to owner memory")
        push!(forgotten_pairs,(String(word),String(ref)))
    end
    isempty(forgotten_pairs) && return 0
    # Composite agreements depend on their constituent names. Retire a now
    # uninterpretable phrase too, so later relearning cannot revive old consent.
    forgotten_pair(pair)=pair in forgotten_pairs ||
        (!symbol_valid_word(pair[1]) && !configured_symbol_agreement_live_link(state,pair[1],pair[2]))
    closed_count=0
    for group_id in sort!(collect(keys(agreement_state["groups"])))
        agreement_group=agreement_state["groups"][group_id]
        affected=Dict{String,Tuple{String,String}}()
        for (proposal_id,proposal) in agreement_group["proposals"]
            pair=(proposal.word,proposal.ref)
            forgotten_pair(pair) && (affected[proposal_id]=pair)
        end
        # Keep confirmation evidence intact; include it independently of the
        # proposal table so an unfinished confirmation is never overlooked.
        for confirmation in values(agreement_group["confirmations"])
            pair=(confirmation.word,confirmation.ref)
            forgotten_pair(pair) && (affected[confirmation.proposal_id]=pair)
        end
        for (ref,relation) in agreement_group["relations"]
            pair=(relation["word"],ref)
            forgotten_pair(pair) || continue
            affected[relation["proposal_id"]]=pair
            if relation["status"]=="agreed"
                relation["status"]="forgotten";relation["last_us"]=Int(now)
                relation["reason"]="unused_word_link"
                relation["closed_source"]="symbol-sleep:$now"
            end
        end
        for proposal_id in sort!(collect(keys(affected)))
            proposal_id in agreement_group["closed_proposals"] && continue
            push!(agreement_group["closed_proposals"],proposal_id)
            closed_count+=1
            word,ref=affected[proposal_id]
            configured_symbol_agreement_record!(state,"forgotten",now;group=group_id,
                proposal_id,word,ref,source="symbol-sleep:$now",reason="unused_word_link")
        end
    end
    closed_count
end

# The caller supplies a receipt only after the owner's point+spoken reply was
# actually executed. A private interpretation alone is not an agreement.
# The teacher separately observes that public gesture; this function does not
# inspect the teacher's target, private vocabulary or acceptance verdict.
function configured_symbol_agreement_confirm!(state,group,proposal_id,decision;now,receipt=nothing)
    agreement_group=configured_symbol_agreement_group(state,group)
    agreement_group===nothing && return false
    decision===nothing && return false
    proposal=String(proposal_id);isempty(proposal) && error("symbol agreement proposal must be nonempty")
    proposal in agreement_group["closed_proposals"] && return false
    receipt===nothing && return false
    configured_symbol_agreement_field(receipt,"actor")==state["actor"] || error("symbol confirmation owner")
    configured_symbol_agreement_field(receipt,"us")==now || error("symbol confirmation time")
    configured_symbol_agreement_field(receipt,"status")=="performed" &&
        configured_symbol_agreement_field(receipt,"gesture")=="point" || return false
    word=configured_symbol_agreement_field(decision,"word")
    ref=configured_symbol_agreement_field(decision,"ref")
    meaning_source=configured_symbol_agreement_field(decision,"source")
    symbol_expression_valid(word) && ref isa AbstractString && meaning_source isa AbstractString || return false
    configured_symbol_agreement_field(receipt,"text")==word || return false
    display=configured_symbol_agreement_field(receipt,"display")
    confirmation_id=configured_symbol_agreement_field(receipt,"id")
    display isa AbstractString && !isempty(display) && confirmation_id isa AbstractString && !isempty(confirmation_id) || return false
    configured_symbol_agreement_live_link(state,word,ref) || return false
    memory=state["symbol_mb_language"]["memory"]
    observed=get(memory["completed"],meaning_source,nothing)
    feedback=get(memory["observations"],(:feedback,String(meaning_source)),nothing)
    # Unknown/no-observation closure, an echoed word or a merely registered MB
    # cannot certify this relation. A completed comparable visual presentation
    # must have supported exactly the owner's returned interpretation.
    observed!==nothing && length(observed)==1 && get(observed,ref,0.)>0 || return false
    feedback!==nothing && feedback.text==word && feedback.active==observed || return false
    proposal_meaning=(word=String(word),ref=String(ref),display=String(display))
    previous_proposal=get(agreement_group["proposals"],proposal,nothing)
    previous_proposal===nothing || previous_proposal==proposal_meaning || error("conflicting symbol agreement proposal")
    confirmation=(proposal_id=proposal,word=String(word),ref=String(ref),display=String(display),
        meaning_source=String(meaning_source),id=String(confirmation_id),us=Int(now))
    previous=get(agreement_group["confirmations"],String(confirmation_id),nothing)
    if previous!==nothing
        previous==confirmation || error("conflicting symbol confirmation receipt")
        return false
    end
    agreement_group["proposals"][proposal]=proposal_meaning
    agreement_group["confirmations"][String(confirmation_id)]=confirmation
    configured_symbol_agreement_record!(state,"self_confirmed",now;group=String(group),
        proposal_id=proposal,word=String(word),ref=String(ref),source=String(confirmation_id))
    true
end

# confirmation_ids contains PUBLIC actor -> reply-event IDs, never target refs.
# The sensor adapter emits the observer receipt only when this announcement was
# actually heard. The owner trusts the public all-confirmed report, but can bind
# it only to its own earlier interpreted-and-pointed relation.
function configured_symbol_agreement_announce!(state,group,proposal_id,word,confirmation_ids;
        source,now,receipt=nothing)
    agreement_group=configured_symbol_agreement_group(state,group)
    agreement_group===nothing && return false
    proposal=String(proposal_id);proposal in agreement_group["closed_proposals"] && return false
    source isa AbstractString && !isempty(source) || error("symbol announcement source must be nonempty")
    symbol_expression_valid(word) || return false
    receipt===nothing && return false
    configured_symbol_agreement_field(receipt,"observer")==state["actor"] || error("symbol announcement owner")
    configured_symbol_agreement_field(receipt,"us")==now || error("symbol announcement time")
    configured_symbol_agreement_field(receipt,"id")==source || error("symbol announcement source")
    configured_symbol_agreement_field(receipt,"heard",false)===true || return false
    confirmation_ids isa AbstractDict || return false
    all(key isa AbstractString && id isa AbstractString && !isempty(id) for (key,id) in confirmation_ids) || return false
    Set(String.(collect(keys(confirmation_ids))))==Set(agreement_group["members"]) || return false
    length(unique(collect(values(confirmation_ids))))==length(confirmation_ids) || return false
    own_id=get(confirmation_ids,state["actor"],nothing)
    own_confirmation=get(agreement_group["confirmations"],own_id,nothing)
    own_confirmation===nothing && return false
    own_confirmation.proposal_id==proposal && own_confirmation.word==word &&
        own_confirmation.display==configured_symbol_agreement_field(receipt,"display") || return false
    configured_symbol_agreement_live_link(state,word,own_confirmation.ref) || return false
    announcement=(proposal_id=proposal,word=String(word),ref=own_confirmation.ref,
        display=own_confirmation.display,confirmations=Dict(String(actor)=>String(id) for (actor,id) in confirmation_ids))
    previous=get(agreement_group["announcements"],String(source),nothing)
    if previous!==nothing
        previous==announcement || error("conflicting symbol announcement")
        return false
    end
    agreement_group["announcements"][String(source)]=announcement
    old_relation=get(agreement_group["relations"],own_confirmation.ref,nothing)
    if old_relation!==nothing && old_relation["status"]=="agreed" &&
            old_relation["proposal_id"]==proposal && old_relation["word"]==word
        return false
    end
    old_relation===nothing || old_relation["proposal_id"]==proposal ||
        push!(agreement_group["closed_proposals"],old_relation["proposal_id"])
    agreement_group["relations"][own_confirmation.ref]=D("word"=>String(word),"status"=>"agreed",
        "proposal_id"=>proposal,"announcement"=>String(source),"confirmed_by"=>copy(agreement_group["members"]),
        "confirmation_ids"=>copy(announcement.confirmations),"confirmed_us"=>Int(now),"last_us"=>Int(now))
    configured_symbol_agreement_record!(state,"group_agreed",now;group=String(group),proposal_id=proposal,
        word=String(word),ref=own_confirmation.ref,source=String(source))
    true
end

function configured_symbol_agreement_word(state,ref;group="home")
    agreement_group=configured_symbol_agreement_group(state,group)
    agreement_group===nothing && return nothing
    relation=get(agreement_group["relations"],ref,nothing)
    relation!==nothing && relation["status"]=="agreed" || return nothing
    configured_symbol_agreement_live_link(state,relation["word"],ref) ? relation["word"] : nothing
end

function configured_symbol_agreement_close!(state,ref,status;group="home",source,now,reason)
    agreement_group=configured_symbol_agreement_group(state,group)
    agreement_group===nothing && return false
    relation=get(agreement_group["relations"],ref,nothing)
    relation===nothing && return false
    relation["status"]==status && return false
    push!(agreement_group["closed_proposals"],relation["proposal_id"])
    relation["status"]=status;relation["last_us"]=Int(now)
    relation["reason"]=String(reason);relation["closed_source"]=String(source)
    configured_symbol_agreement_record!(state,status,now;group=String(group),ref=String(ref),
        word=relation["word"],proposal_id=relation["proposal_id"],source=String(source),reason=String(reason))
    true
end

# Future contradiction/renegotiation adapters can withdraw this context without
# erasing aliases or resetting semantic H. Old repeated announcements cannot
# reactivate a closed proposal; a new proposal and new own confirmation are needed.
configured_symbol_agreement_reopen!(state,ref;kwargs...)=
    configured_symbol_agreement_close!(state,ref,"reopened";kwargs...)
configured_symbol_agreement_withdraw!(state,ref;kwargs...)=
    configured_symbol_agreement_close!(state,ref,"withdrawn";kwargs...)

function configured_symbol_agreement_snapshot(state)
    channel=get(state,"symbol_mb_language",nothing)
    channel===nothing && return nothing
    agreement_state=get(channel,"name_agreements",nothing)
    agreement_state===nothing && return nothing
    D("enabled"=>agreement_state["enabled"],"groups"=>D(group=>D("members"=>copy(record["members"]),
        "relations"=>deepcopy(record["relations"]),"confirmations"=>deepcopy(record["confirmations"]),
        "announcement_count"=>length(record["announcements"]),"closed_proposals"=>sort!(collect(record["closed_proposals"])))
        for (group,record) in agreement_state["groups"]),"records"=>deepcopy(agreement_state["records"]))
end
