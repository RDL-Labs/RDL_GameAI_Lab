# 暫定固定: author-defined word-form profiles, not learned phonotactics or
# meaning. Shared by the optional symbol-MB and legacy alphabet adapters; these
# helpers alone do not enable either language path. Existing A-Z memories remain
# readable. New forms default to hiragana; profile="english" selects the
# replaceable English-style form inventory. No target, world state or
# other owner's vocabulary is consulted here: the caller supplies only its own
# active-word collision predicate. Existing naming records retain the result.
# Future replacement: phonotactics and length preferences acquired from heard
# forms, independently of the owner-local learning of word/meaning relations.
using Random

# Units are moras (拗音 is one mora), and complete generated candidate attempts.
# Defaults 1..4 moras and 16 attempts are provisional author choices. A call draws
# length uniformly once, then each eligible next mora uniformly; retries keep
# that length. Exhaustion permits polysemy rather than requiring global names.
const SYMBOL_WORD_FORM_RULES=(min_moras=1,max_moras=4,collision_attempts=16)

"""Validate a form profile and return its exact canonical String name.

Only `"hiragana"` and `"english"` (or their Symbol equivalents) are supported.
No case-folding, trimming or fallback conceals a misspelled configuration.
The profile controls new forms only; existing word keys are never converted.
"""
function configured_symbol_word_profile(profile)::String
    profile isa Union{AbstractString,Symbol} ||
        throw(ArgumentError("symbol_word_profile must be hiragana or english"))
    symbol_profile=String(profile)
    symbol_profile in ("hiragana","english") ||
        throw(ArgumentError("unsupported symbol_word_profile: $(repr(profile)); expected hiragana or english"))
    symbol_profile
end

include("symbol_word_forms_english.jl")

# The first version accepts only these precomposed characters: 44 basic kana
# (without を/ん), 25 voiced/semi-voiced kana, and 33 standard yoon combinations.
# No small-vowel loanword combinations, combining dakuten, ゔ, or long-vowel mark.
# Repeated ordinary moras and repeated vowels are allowed without a special rule.
const SYMBOL_WORD_SINGLE_MORAS=Tuple(string(symbol_kana) for symbol_kana in
    "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわがぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽ")
const SYMBOL_WORD_YOON_BASES=Tuple("きしちにひみりぎじびぴ")
const SYMBOL_WORD_YOON_SMALL=Tuple("ゃゅょ")
const SYMBOL_WORD_YOON_MORAS=Tuple(string(symbol_base,symbol_small)
    for symbol_base in SYMBOL_WORD_YOON_BASES for symbol_small in SYMBOL_WORD_YOON_SMALL)
const SYMBOL_WORD_ORDINARY_MORAS=(SYMBOL_WORD_SINGLE_MORAS...,SYMBOL_WORD_YOON_MORAS...)

# 暫定固定: ん and っ each count as one mora. Neither starts a word, んん is
# excluded, and っ must have an ordinary predecessor and a following unvoiced
# カ/サ/タ/パ-family mora (including きゃ/しゃ/ちゃ/ぴゃ families). Thus っ cannot
# end a word or touch another special mora. These constraints are spelling/form
# choices only; they do not judge any learned meaning or speaker's intention.
const SYMBOL_WORD_SOKUON_FOLLOWING=(
    Tuple(string(symbol_kana) for symbol_kana in "かきくけこさしすせそたちつてとぱぴぷぺぽ")...,
    Tuple(string(symbol_base,symbol_small)
        for symbol_base in "きしちぴ" for symbol_small in SYMBOL_WORD_YOON_SMALL)...)
const SYMBOL_WORD_FINAL_CANDIDATES=(SYMBOL_WORD_ORDINARY_MORAS...,"ん")
const SYMBOL_WORD_INNER_CANDIDATES=(SYMBOL_WORD_FINAL_CANDIDATES...,"っ")

"""Return hiragana moras for a valid configured form, otherwise `nothing`.

Legacy A-Z and English-style forms are accepted by `configured_symbol_valid_word`,
but are not hiragana and have no mora count here. Input is neither trimmed nor
normalized.
"""
function configured_symbol_word_moras(word)::Union{Nothing,Vector{String}}
    word isa AbstractString || return nothing
    isempty(word) && return nothing
    symbol_chars=collect(word)
    symbol_moras=String[]
    symbol_index=1
    while symbol_index<=length(symbol_chars)
        symbol_kana=symbol_chars[symbol_index]
        symbol_mora=string(symbol_kana)
        if symbol_index<length(symbol_chars) && symbol_chars[symbol_index+1] in SYMBOL_WORD_YOON_SMALL
            symbol_kana in SYMBOL_WORD_YOON_BASES || return nothing
            symbol_mora*=string(symbol_chars[symbol_index+1])
            symbol_index+=1
        end
        symbol_mora in SYMBOL_WORD_ORDINARY_MORAS || symbol_mora in ("ん","っ") || return nothing
        push!(symbol_moras,symbol_mora)
        length(symbol_moras)<=SYMBOL_WORD_FORM_RULES.max_moras || return nothing
        symbol_index+=1
    end
    SYMBOL_WORD_FORM_RULES.min_moras<=length(symbol_moras) || return nothing
    for symbol_position in eachindex(symbol_moras)
        symbol_mora=symbol_moras[symbol_position]
        if symbol_mora=="ん"
            symbol_position>1 && symbol_moras[symbol_position-1]!="ん" || return nothing
        elseif symbol_mora=="っ"
            1<symbol_position<length(symbol_moras) || return nothing
            symbol_moras[symbol_position-1] in SYMBOL_WORD_ORDINARY_MORAS || return nothing
            symbol_moras[symbol_position+1] in SYMBOL_WORD_SOKUON_FOLLOWING || return nothing
        end
    end
    symbol_moras
end

function configured_symbol_mora_count(word)::Union{Nothing,Int}
    symbol_moras=configured_symbol_word_moras(word)
    symbol_moras===nothing ? nothing : length(symbol_moras)
end

configured_symbol_legacy_word(word)=
    word isa AbstractString && length(word)==1 && only(word) in 'A':'Z'
configured_symbol_valid_word(word)=
    configured_symbol_legacy_word(word) || configured_symbol_word_moras(word)!==nothing ||
    configured_symbol_english_valid_word(word)

# Only the small fixed mora inventories are sampled, never the set of complete
# words. Selecting a following mora after っ keeps every generated form valid
# without unbounded rejection of malformed strings.
function configured_symbol_word_candidate(rng,symbol_mora_length)::String
    symbol_moras=String[]
    for symbol_position in 1:symbol_mora_length
        symbol_previous=isempty(symbol_moras) ? nothing : symbol_moras[end]
        symbol_candidates=if symbol_previous===nothing || symbol_previous=="ん"
            SYMBOL_WORD_ORDINARY_MORAS
        elseif symbol_previous=="っ"
            SYMBOL_WORD_SOKUON_FOLLOWING
        elseif symbol_position==symbol_mora_length
            SYMBOL_WORD_FINAL_CANDIDATES
        else
            SYMBOL_WORD_INNER_CANDIDATES
        end
        push!(symbol_moras,rand(rng,symbol_candidates))
    end
    join(symbol_moras)
end

"""Coin a profile's form, avoiding caller-local active words for at most 16 attempts.

`unavailable_predicate(word)` is true when the caller already actively uses the
form. After the configured attempt limit the last candidate is returned anyway;
the same form may then acquire another meaning through the existing mechanism.
The default `profile="hiragana"` preserves the original RNG sequence exactly;
`profile="english"` changes only the generation inventory and length unit.
"""
function configured_symbol_new_word(rng,unavailable_predicate;profile="hiragana")::String
    symbol_profile=configured_symbol_word_profile(profile)
    symbol_profile=="english" &&
        return configured_symbol_new_english_word(rng,unavailable_predicate)
    symbol_mora_length=rand(rng,SYMBOL_WORD_FORM_RULES.min_moras:SYMBOL_WORD_FORM_RULES.max_moras)
    symbol_candidate=""
    for symbol_attempt in 1:SYMBOL_WORD_FORM_RULES.collision_attempts
        symbol_candidate=configured_symbol_word_candidate(rng,symbol_mora_length)
        unavailable_predicate(symbol_candidate) || return symbol_candidate
    end
    symbol_candidate
end
