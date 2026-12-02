# 暫定固定: optional English-style coined spellings, selected by
# symbol_word_profile="english" (default "hiragana"). Each syllable samples an
# onset, one written vowel, and a coda from these author-defined inventories.
# This is not full English phonotactics or a guarantee of actual English
# pronunciation: silent letters, stress, vowel quality and spelling changes are
# not modeled. No English dictionary, translation or preassigned meaning is
# supplied. Existing naming records retain the exact generated String.
# Only the caller's own active-word collision predicate is consulted; no world
# target, other owner's vocabulary or shared meaning table is available here.
# Future replacement: heard forms teach phonotactics and length preferences,
# independently of the existing owner-local learning of word/meaning relations.

# Units are model syllables, not Japanese moras. The provisional 1..4 range is
# sampled uniformly once per naming call. All syllables contain exactly one
# a/e/i/o/u, so ambiguous consonant boundaries never change the syllable count.
# Collision retries share SYMBOL_WORD_FORM_RULES.collision_attempts (16).
const SYMBOL_WORD_ENGLISH_FORM_RULES=(min_syllables=1,max_syllables=4)
const SYMBOL_WORD_ENGLISH_ONSETS=(
    "","b","d","f","g","h","j","k","l","m","n","p","r","s","t","v","w","y","z",
    "br","ch","dr","fl","fr","gl","gr","pl","pr","sh","st","th","tr")
const SYMBOL_WORD_ENGLISH_NUCLEI=("a","e","i","o","u")
const SYMBOL_WORD_ENGLISH_CODAS=(
    "","b","d","f","g","k","l","m","n","p","r","s","t","v","z","ch","ng","sh","th")
# Parser bound follows the inventory rather than imposing another length rule.
const SYMBOL_WORD_ENGLISH_MAX_SYLLABLE_BYTES=
    maximum(ncodeunits,SYMBOL_WORD_ENGLISH_ONSETS)+
    maximum(ncodeunits,SYMBOL_WORD_ENGLISH_NUCLEI)+
    maximum(ncodeunits,SYMBOL_WORD_ENGLISH_CODAS)

function configured_symbol_english_valid_syllable(symbol_syllable::AbstractString)::Bool
    isascii(symbol_syllable) || return false
    symbol_nucleus_position=findfirst(symbol_char->symbol_char in ('a','e','i','o','u'),symbol_syllable)
    symbol_nucleus_position===nothing && return false
    symbol_syllable[1:symbol_nucleus_position-1] in SYMBOL_WORD_ENGLISH_ONSETS &&
        symbol_syllable[symbol_nucleus_position+1:end] in SYMBOL_WORD_ENGLISH_CODAS
end

"""Return a canonical model-syllable parse, or `nothing` for an invalid form.

The input must be lowercase ASCII and is never trimmed or normalized. Parsing
is bounded by the inventory's maximum spelling length and four syllables, using
suffix dynamic programming rather than a greedy split. Ambiguous consonant
boundaries prefer the longest leading syllable whose suffix also parses, then
apply the same rule to the suffix. Each nucleus is one written vowel, so every
successful segmentation has the same syllable count. This count describes the
configured spelling model, not a linguistic analysis of arbitrary English.
"""
function configured_symbol_english_syllables(word)::Union{Nothing,Vector{String}}
    word isa AbstractString || return nothing
    symbol_word_bytes=ncodeunits(word)
    1<=symbol_word_bytes<=SYMBOL_WORD_ENGLISH_FORM_RULES.max_syllables*
        SYMBOL_WORD_ENGLISH_MAX_SYLLABLE_BYTES || return nothing
    isascii(word) && all(symbol_char->'a'<=symbol_char<='z',word) || return nothing
    symbol_word=String(word)
    symbol_suffixes=fill!(Vector{Union{Nothing,Vector{String}}}(undef,symbol_word_bytes+1),nothing)
    symbol_suffixes[end]=String[]
    for symbol_start in symbol_word_bytes:-1:1
        symbol_available_bytes=min(SYMBOL_WORD_ENGLISH_MAX_SYLLABLE_BYTES,symbol_word_bytes-symbol_start+1)
        for symbol_syllable_bytes in symbol_available_bytes:-1:1
            symbol_next=symbol_start+symbol_syllable_bytes
            symbol_suffix=symbol_suffixes[symbol_next]
            symbol_suffix===nothing && continue
            length(symbol_suffix)<SYMBOL_WORD_ENGLISH_FORM_RULES.max_syllables || continue
            symbol_syllable=symbol_word[symbol_start:symbol_next-1]
            configured_symbol_english_valid_syllable(symbol_syllable) || continue
            symbol_suffixes[symbol_start]=[symbol_syllable;symbol_suffix]
            break
        end
    end
    symbol_syllables=symbol_suffixes[1]
    symbol_syllables===nothing && return nothing
    length(symbol_syllables)>=SYMBOL_WORD_ENGLISH_FORM_RULES.min_syllables || return nothing
    symbol_syllables
end

function configured_symbol_english_syllable_count(word)::Union{Nothing,Int}
    symbol_syllables=configured_symbol_english_syllables(word)
    symbol_syllables===nothing ? nothing : length(symbol_syllables)
end

configured_symbol_english_valid_word(word)=configured_symbol_english_syllables(word)!==nothing

# Only the small onset/nucleus/coda inventories are sampled. Complete words are
# never enumerated, and no malformed-form rejection loop consumes extra RNG.
function configured_symbol_english_word_candidate(rng,symbol_syllable_length)::String
    symbol_syllables=String[]
    for symbol_position in 1:symbol_syllable_length
        push!(symbol_syllables,string(rand(rng,SYMBOL_WORD_ENGLISH_ONSETS),
            rand(rng,SYMBOL_WORD_ENGLISH_NUCLEI),rand(rng,SYMBOL_WORD_ENGLISH_CODAS)))
    end
    join(symbol_syllables)
end

function configured_symbol_new_english_word(rng,unavailable_predicate)::String
    symbol_syllable_length=rand(rng,SYMBOL_WORD_ENGLISH_FORM_RULES.min_syllables:
        SYMBOL_WORD_ENGLISH_FORM_RULES.max_syllables)
    symbol_candidate=""
    for symbol_attempt in 1:SYMBOL_WORD_FORM_RULES.collision_attempts
        symbol_candidate=configured_symbol_english_word_candidate(rng,symbol_syllable_length)
        unavailable_predicate(symbol_candidate) || return symbol_candidate
    end
    symbol_candidate
end
