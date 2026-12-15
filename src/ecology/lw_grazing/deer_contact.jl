# Optional mother-young contact calls. Separate from the danger channel.
include("../../perception/sound_level.jl")

# Provisional acoustic resolution: one normalized timbre feature, similarity
# fading to zero at this gap, and eight bearing sectors (no precise position).
const CONTACT=(timbre_span=.2, sectors=8)

struct ContactCalls
    timbre::Vector{Float64}
    familiar::Vector{Union{Nothing,Float64}}
    emitted::Vector{Int}
    matched_at::Vector{Int}
    bearing_cue::Vector{Point}
    rng::Xoshiro
end

# As for visual kin recognition, familiarity is prior knowledge in this trial.
# Only dependent young start with a sample. No lookup of the caller's identity
# by the listener. Toggling the channel never draws from the movement stream.
function enable_contact_calls!(herd,timbres;familiar=true)
    n=length(herd.alive)
    length(timbres)==n && all(v->0<=v<=1,timbres) ||
        throw(ArgumentError("one normalized voice feature per deer"))
    known=Union{Nothing,Float64}[nothing for _ in 1:n]
    if familiar
        for (i,att) in enumerate(herd.attention), trace in att.young
            known[trace.child]=timbres[i]
        end
    end
    herd.calls=ContactCalls(collect(Float64,timbres),known,fill(-CHOICE.interval,n),
        fill(-HERD.memory_seconds,n),fill((0.,0.),n),Xoshiro(rand(copy(herd.rng),UInt64)))
end

# After a normal visual check has had time to work, concern grows, then
# gradually fades with stale evidence. No query of a child's actual state.
function contact_probability(att,tick,previous_call)
    concern=0.
    for trace in att.young
        trace.seen_tick<0 && continue
        overdue=max(0.,(tick-trace.seen_tick)/HERD.memory_seconds-1)
        concern=max(concern,4*overdue/(1+overdue)^2)
    end
    readiness=clamp((tick-previous_call)/CHOICE.interval,0.,1.)
    concern*(1-att.risk)*readiness/CHOICE.interval
end

function emit_contact!(calls,i,att,tick)
    isempty(att.young) && return
    probability=contact_probability(att,tick,calls.emitted[i])
    if probability>0 && rand(calls.rng)<probability
        calls.emitted[i]=tick
    end
end

# Sensory boundary. Return the strongest audible level and a coarse direction
# weighted by received amplitude and familiarity, never a source ID or range.
function listen_contact(familiar,heard_timbre,delta,gap)
    level=received_sound_strength(1.,gap)
    similarity=familiar===nothing ? 0. : max(0.,1-abs(familiar-heard_timbre)/CONTACT.timbre_span)
    strength=similarity*sqrt(level)
    if iszero(strength) || iszero(gap)
        return level,(0.,0.)
    end
    sector=2pi/CONTACT.sectors
    bearing=sector*round(atan(delta[2],delta[1])/sector)
    level,strength.*(cos(bearing),sin(bearing))
end

# A fresh visual identification supersedes a call. The stored bearing fades
# without following the unseen caller, or renewing the last visual contact.
function voice_pull!(calls,i,tick,obs,att)
    if obs.contact!==nothing
        calls.matched_at[i]=-HERD.memory_seconds
        calls.bearing_cue[i]=(0.,0.)
    elseif obs.voice_cue!=(0.,0.)
        calls.matched_at[i]=tick
        calls.bearing_cue[i]=obs.voice_cue
    end
    age=tick-calls.matched_at[i]
    age<HERD.memory_seconds || return nothing
    gain=HERD.mother_weight*(1-att.risk)*(1-age/HERD.memory_seconds)
    gain.*calls.bearing_cue[i]
end
