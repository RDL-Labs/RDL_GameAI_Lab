# Re-evaluate the same straight-motion observations; proposals never modify
# the next frame. Neither the renderer nor the 4096-draw audit is timed.
include("continuity.jl")

function return_frames(file)
    samples=JSON3.read(read(file,String))
    map(samples) do frame
        @assert frame.scene.trial=="return" && frame.scene.actor=="B"
        @assert frame.width==128 && frame.height==64
        pixels=NTuple{5,Float64}[Tuple(p) for p in frame.pixels]
        (;sec=Int(frame.scene.sec),front=Float64(frame.front),reach=Float64(frame.reach),
          radius=Float64(frame.radius),pixels)
    end
end

# Separate draw windows so an earlier, skipped decision cannot shift later
# choices. No physical outcome, memory consolidation or credit in this replay.
function return_decision(frame,rules,mode,calls,trace)
    (;front,reach,sec,radius)=frame
    goal=TEST.goal
    policy=configured_passage_replay(mode,front,reach,rules.walk)
    policy===:observe && return :observe
    policy===:continue && return :walk
    at_us=sec*1_000_000
    if front>goal
        # Only the unobstructed path is available. Charge it once, no draw.
        calls.estimates+=1
        direct=route_estimate("walk",[(0.,0.),(0.,goal)],goal,goal,1.,0.,1.,0.;at_us)
        isfinite(direct.score) || error("invalid straight estimate")
        return :walk
    end
    obstacle=inspect_passage(frame,goal,calls)
    # The observer may be too close or too far for a complete comparison.
    # Never treat a missing forecast as proof that the path is safe.
    obstacle===nothing && return policy===:forecast ? :walk : :observe
    transition=(key,points)->passage_transition(rules,rules.walk,key,points)
    estimates=passage_estimates(obstacle,radius;goal,transition,at_us)
    calls.estimates+=length(estimates)
    policy===:forecast && return :walk
    calls.comparisons+=1
    loop=BasicLoop("walk_segment";probabilistic=true,seed=TEST.seed+sec)
    (;candidates,probs)=passage_choices(loop,estimates)
    picked=choose_method!(loop,candidates,at_us)
    resolve_method!(loop,at_us,nothing,nothing;creditable=false)
    if trace!==nothing
        push!(trace,(;sec,probs,chosen=picked["method"],draws=loop.sequence,
                     height=obstacle.height,depth=obstacle.depth))
    end
    Symbol(picked["method"])
end

function return_pass!(actions,frames,rules,mode,trace=nothing)
    calls=PassageCalls()
    for i in eachindex(actions,frames)
        actions[i]=return_decision(frames[i],rules,mode,calls,trace)
    end
    calls
end

function record_pass(frames,rules,mode)
    actions=Vector{Symbol}(undef,length(frames))
    trace=NamedTuple[]
    calls=return_pass!(actions,frames,rules,mode,trace)
    counts=Dict(key=>count(==(key),actions) for key in (:walk,:step,:jump,:climb,:left,:right,:observe))
    (;mode,actions,counts,calls,trace)
end
