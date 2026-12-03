# Owner-vocabulary diary. diary_readout is read-only;
# diary_compose! optionally names already remembered, otherwise unnamed MBs.
# Diary order and group-name preference are observer readout conventions, not
# an autonomous writing action, reward, rehearsal, or new learned grammar.
module SymbolDiary
# Native saved runs define the owner API under Main; library fixtures use LW.
const LW = parentmodule(@__MODULE__)

"Resolve an owner's declared category bridge through agreement or opt-in composition."
function diary_meaning_ref(state, ref, group="home")
    group == "home" && isdefined(LW, :configured_symbol_diary_topic_ref) || return String(ref)
    resolved = LW.configured_symbol_diary_topic_ref(state, ref)
    resolved isa AbstractString || error("diary topic reference must be a string")
    memory = state["symbol_mb_language"]["memory"]
    haskey(memory["targets"], ref) && haskey(memory["targets"], resolved) || return String(ref)
    String(resolved)
end

"Owner-local, still-live agreement; never infer knowledge from a teacher roster."
function diary_agreement(state, ref, group)
    ref = diary_meaning_ref(state, ref, group)
    agreement_group = String(group)
    word = LW.configured_symbol_agreement_word(state, ref; group=agreement_group)
    if word === nothing && group == "home"
        word = LW.configured_symbol_requested_runtime_word(state, ref; group)
        if word !== nothing
            agreement_group = state["symbol_requested_runtime"]["groups"][ref]
        end
    end
    word === nothing && return nothing
    relation = LW.configured_symbol_agreement_group(state, agreement_group)["relations"][ref]
    (word=String(word), context=String(group), agreement_group=agreement_group,
        proposal_id=relation["proposal_id"], announcement=relation["announcement"],
        confirmed_us=relation["confirmed_us"],
        historical_confirmed_by=copy(relation["confirmed_by"]))
end

"Read an existing name. Unlike symbol_name!, never invent or strengthen a word."
function diary_known_expression(state, ref; group="home", ancestors=Set{String}())
    memory = state["symbol_mb_language"]["memory"]
    haskey(memory["targets"], ref) && !(ref in ancestors) || return nothing
    ref = diary_meaning_ref(state, ref, group)
    ref in ancestors && return nothing
    agreement = diary_agreement(state, ref, group)
    agreement !== nothing && return agreement.word
    candidates = NamedTuple[]
    for word in sort!(collect(keys(memory["words"])))
        LW.symbol_valid_word(word) || continue
        for row in LW.symbol_distribution(memory, word)
            row.ref == ref && push!(candidates, (word=word, score=row.score))
        end
    end
    if !isempty(candidates)
        sort!(candidates; by=row -> (-row.score, row.word))
        return String(first(candidates).word)
    end
    composition = get(get(memory, "compositions", LW.D()), ref, nothing)
    composition === nothing && return nothing
    terms = String[]
    for component in composition["components"]
        term = diary_known_expression(state, component; group,
            ancestors=union(ancestors, Set([String(ref)])))
        term === nothing && return nothing # no partly fabricated expression
        push!(terms, term)
    end
    expression = join(terms, " ")
    LW.symbol_expression_valid(expression) && LW.symbol_expression_live(memory, expression, ref) ? expression : nothing
end

# No persistent origin field exists on old links. A missing bounded-history
# self_named receipt is NOT evidence that the owner did not coin the word.
function diary_origin(state, word, ref)
    channel = state["symbol_mb_language"]
    origins = get(get(channel, "diary_naming", LW.D()), "origins", nothing)
    origins !== nothing && haskey(origins, (String(word), String(ref))) && return "self_named"
    for initial_source in ("starter_vocabulary", "diary_combinations"),
            record in get(get(channel, initial_source, LW.D()), "records", Any[])
        record["word"] == word && record["ref"] == ref && return "configured_initial_knowledge"
    end
    for record in channel["memory"]["records"]
        get(record, "event", nothing) == "self_named" &&
            get(record, "word", nothing) == word && get(record, "ref", nothing) == ref && return "self_named"
    end
    "origin_not_retained"
end

function diary_name_note(state, expression, ref, group)
    memory = state["symbol_mb_language"]["memory"]
    meaning_ref = diary_meaning_ref(state, ref, group)
    agreement = diary_agreement(state, ref, group)
    scope = agreement !== nothing && agreement.word == expression ? "camp_shared" : "owner_local_unagreed"
    uses = LW.symbol_expression_uses(memory, expression, meaning_ref)
    terms = map(uses) do use
        origin = diary_origin(state, use.word, use.ref)
        term_agreement = diary_agreement(state, use.ref, group)
        shared = term_agreement !== nothing && term_agreement.word == use.word
        (word=use.word, ref=use.ref, origin=origin,
            scope=shared ? "camp_shared" : origin == "self_named" ? "personal_provisional" : "owner_local_unagreed",
            # These are this owner's possible meanings, not a world truth table.
            possible_meanings=[(ref=row.ref, probability=row.probability, H=row.H)
                for row in LW.symbol_distribution(memory, use.word)],
            agreement=shared ? term_agreement : nothing)
    end
    if scope != "camp_shared" && length(terms) == 1 && terms[1].scope == "personal_provisional"
        scope = "personal_provisional"
    end
    note = (expression=expression, ref=String(ref), scope=scope, terms=terms,
        agreement=scope == "camp_shared" ? agreement : nothing)
    meaning_ref == ref && return note
    note = merge(note, (meaning_ref=meaning_ref,))
    category_projection = get(get(get(state["symbol_mb_language"], "diary_combinations", LW.D()),
        "projections", LW.D()), meaning_ref, nothing)
    category_projection === nothing ? note :
        merge(note, (meaning_origin=String(category_projection["origin"]),))
end

"""
Read an end-of-day owner's symbol state and explicitly owner-bound experience refs.
Each experience has owner/source/us/refs; the caller must supply remembered
experiences, not omniscient result events. The body contains known words and
whitespace only. Sources, omissions and meanings are observer annotations.
No grammar, new naming, MB updates, RNG draws, or name-use receipts are added.
"""
function diary_readout(state, experiences; start_us, end_us, group="home", end_inclusive=false)
    0 <= start_us < end_us || error("invalid diary interval")
    end_inclusive isa Bool || error("end_inclusive must be Bool")
    LW.configured_symbol_mb_enabled(state) || error("diary requires owner symbol MB")
    memory = state["symbol_mb_language"]["memory"]
    owner = String(state["actor"])
    memory["owner"] == owner || error("diary memory owner mismatch")
    entries = Any[]
    for experience in sort!(collect(experiences); by=entry -> entry.us)
        experience.owner == owner || error("diary experience belongs to another owner")
        !isempty(experience.source) || error("diary experience source required")
        (start_us <= experience.us && (end_inclusive ? experience.us <= end_us : experience.us < end_us)) || continue
        expressions = String[]; notes = Any[]; unexpressed = Any[]
        for ref in experience.refs
            expression = diary_known_expression(state, ref; group)
            if expression === nothing
                push!(unexpressed, (ref=String(ref), reason=haskey(memory["targets"], ref) ?
                    "no_active_known_expression" : "not_in_owner_symbol_memory"))
            else
                push!(expressions, expression)
                push!(notes, diary_name_note(state, expression, ref, group))
            end
        end
        push!(entries, (text=join(expressions, " "), source=String(experience.source),
            us=experience.us, annotations=notes, unexpressed=unexpressed))
    end
    text = join([entry.text for entry in entries if !isempty(entry.text)], "\n")
    vocabulary = sort!([String(word) for (word, node) in memory["words"] if
        LW.symbol_valid_word(word) && any(haskey(memory["targets"], ref) && LW.symbol_link_active(link)
            for (ref, link) in node["links"])])
    all(word -> word in vocabulary, split(text)) || error("diary leaked unknown vocabulary")
    (owner=owner, start_us=start_us, end_us=end_us, text=text, entries=entries,
        available_vocabulary=vocabulary,
        readout_rule="owner-known-symbol-fragments-v1", learning_applied=false)
end

include("../configured_paths/symbol_diary_naming_local.jl")

"""Local opt-in naming, followed by known-vocabulary readout.

`name_missing=false` leaves the state untouched. Enabling it adds provisional
word relations for recalled owner MBs only; no world/target/experience learning.
"""
function diary_compose!(state, experiences; start_us, end_us, group="home", name_missing=false, end_inclusive=false)
    name_missing isa Bool || error("name_missing must be Bool")
    # Validate every owner's input before the first write. Reading first also
    # identifies which in-window memories are not yet expressible.
    diary_experiences = collect(experiences)
    initial_diary = diary_readout(state, diary_experiences; start_us, end_us, group, end_inclusive)
    created_names = name_missing ? configured_diary_name_missing!(state, initial_diary; group) : Any[]
    diary = isempty(created_names) ? initial_diary : diary_readout(state, diary_experiences; start_us, end_us, group, end_inclusive)
    merge(diary, (naming_enabled=name_missing, naming_applied=!isempty(created_names),
        created_names=created_names, learning_applied=!isempty(created_names),
        experience_learning_applied=false,
        readout_rule=name_missing ? "owner-known-and-provisional-symbol-fragments-v1" : diary.readout_rule))
end
end
