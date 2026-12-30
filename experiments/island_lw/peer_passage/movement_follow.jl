# Replay the six outings independently, then switch only at the two
# previously exempt encounters to separate steering from earlier detours.
include("body_follow.jl")
load_gradient_probe(;steering="""
    Main.gradient_walk!(a,sec,plan,yaw[a],get(social_views,a,nothing),
        get(ground_receipts,a,nothing),ground_models[a]["structures"];
        motion=sec+1<Main.switch_at[] ? Main.ordinary_walk_intent(plan) : peer_motion)
    """)

function replay_exempt_contacts(source)
    @assert bytes2hex(open(sha256,source))==gradient_reference.source_sha
    base=JSON3.read(read(source))
    prior=JSON3.read(read(joinpath(@__DIR__,"body_follow.json")))
    gates=JSON3.read(read(joinpath(@__DIR__,"body_gates.json")))
    rows=NamedTuple[]
    for gate in gates
        !gate.eligible && gate.action=="walk" || continue
        seed,hit,actor=gate.seed,gate.t,gate.a
        event=only(e for e in only(r for r in prior if r.seed==seed).contacts if e.start==hit)
        pair=(event.first.actor,event.second.actor)
        @assert actor in pair
        i,j=map(a->findfirst(==(a),LW.IDS),pair)
        control=nothing
        # Keep the original 120 s audit window on both sides.
        seconds=120
        for start in (seconds+1,hit)
            switch_at[]=start
            reset_gradient!()
            state=outing[]=outing_state(seed,false)
            trial=village_trial(base,"four_houses","doors",seed,seconds)
            positions=[f.positions for f in trial]
            push!(positions,[last(state.people[a].path)[2:3] for a in LW.IDS])
            metrics=encounter_metrics(positions,LW.IDS,gradient_rules.diameter)
            steps=filter(s->s.a==actor && s.t==hit,peer_steps)
            if start>seconds
                control=trial
                previous=only(e for e in metrics.episodes if e.start==hit)
                @assert (previous.a,previous.b)==pair && previous.stop==event.stop &&
                    previous.closest==event.closest && isempty(steps)
            else
                @assert trial[1:hit]==control[1:hit] && length(steps)==1
            end
            relative(t)=positions[t][j].-positions[t][i]
            row=(;seed,hit,actor,gate.method,pair,start,
                initial=hypot(relative(hit)...),gap=passage_gap(relative(hit),relative(hit+1)),
                step=isempty(steps) ? nothing : only(steps),metrics...)
            println(row)
            flush(stdout)
            push!(rows,row)
        end
    end
    @assert length(rows)==4
    write(joinpath(gradient_dir,"movement_cases.json"),JSON3.write(rows)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    replay_exempt_contacts(ARGS[1])
    follow_body(ARGS[1];label="movement")
end
