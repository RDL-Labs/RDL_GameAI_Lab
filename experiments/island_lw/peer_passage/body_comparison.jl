# Replay both approaches from the same pre-contact decision, then start
# from the doors with body repulsion throughout. Only the observer sees positions.
include("gradient_compare.jl")
include("gradient_probe.jl")
const prediction_only=configured_peer_gradient(BODY_ACTION,HUMAN_COLLISION_RADIUS;
    enabled=true,body_obstacle=false)
const switch_at=Ref(0)

# Frozen eligibility for the earlier walk-only control (2efd77ad).
function ordinary_walk_intent(plan)
    plan["action"]=="walk" && !get(plan,"safety",false) || return nothing
    any(k->haskey(plan,k),("learning_target","camp_trade_target","house_target","social_peer")) &&
        return nothing
    movement_intent(plan,gradient_rules)
end
load_body_comparison()=load_outing_probe(;steering="""
    Main.gradient_walk!(a,sec,plan,yaw[a],get(social_views,a,nothing),
        get(ground_receipts,a,nothing),ground_models[a]["structures"];
        motion=Main.ordinary_walk_intent(plan),
        rules=sec+1<Main.switch_at[] ? Main.prediction_only : Main.gradient_rules)
    """)

function compare_contact(source)
    @assert bytes2hex(open(sha256,source))==gradient_reference.source_sha
    base=JSON3.read(read(source))
    seed=20261010
    hit=104 # first contact in the recorded B/D encounter
    b,d=2,4
    seconds=gradient_reference.seconds
    println((;seed,seconds,hit,prediction_only,gradient_rules))
    flush(stdout)
    reference=nothing
    results=NamedTuple[]
    for start in (seconds+1,hit,1)
        switch_at[]=start
        reset_gradient!()
        state=outing[]=outing_state(seed,false)
        trial=village_trial(base,"four_houses","doors",seed,seconds)
        if reference===nothing
            reference=trial
        elseif start==hit
            @assert trial[1:hit-1]==reference[1:hit-1]
            @assert trial[hit].positions==reference[hit].positions && trial[hit].sight==reference[hit].sight
        end
        positions=[f.positions for f in trial]
        push!(positions,[last(state.people[a].path)[2:3] for a in LW.IDS])
        metrics=encounter_metrics(positions,LW.IDS,gradient_rules.diameter)
        if start>seconds
            @assert only(metrics.episodes).start==hit && only(metrics.episodes).stop==170
        end
        relative(t)=positions[t][d].-positions[t][b]
        delta=filter(s->s.a==LW.IDS[b] && s.t==hit,peer_steps)
        arrivals=[(;actor=a,trips=state.people[a].trips) for a in (LW.IDS[b],LW.IDS[d])]
        row=(;start,initial_distance=hypot(relative(hit)...),
            closest=passage_gap(relative(hit),relative(hit+1)),at_end=hypot(relative(hit+1)...),
            step=isempty(delta) ? nothing : only(delta),arrivals,metrics...)
        println(row)
        flush(stdout)
        push!(results,row)
    end
    mkpath(gradient_dir)
    write(joinpath(gradient_dir,"body_contact.json"),
        JSON3.write((;seed,seconds,hit,diameter=gradient_rules.diameter,results))*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    load_body_comparison()
    compare_contact(ARGS[1])
end
