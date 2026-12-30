# Audit the first tick of each remaining contact, including the walkers
# whose social sight or walking correction was inactive at that instant.
include("body_comparison.jl")

function contact_start(trial,positions,event)
    t=event.start
    frame=trial[t]
    i=findfirst(==(event.a),LW.IDS)
    j=findfirst(==(event.b),LW.IDS)
    sight=frame.sight[findfirst(==((i,j)),pairs4)]
    function side(index,bit)
        actor=LW.IDS[index]
        steps=filter(s->s.a==actor && s.t==t,peer_steps)
        (;actor,action=frame.actions[index],active=frame.active[index],seen=(sight & bit)!=0,
          moved=positions[t][index]!=positions[t+1][index],
          turn=isempty(steps) ? nothing : only(steps).turn,
          pace=isempty(steps) ? nothing : only(steps).pace)
    end
    (;event.start,event.stop,event.closest,first=side(i,1),second=side(j,2))
end

function follow_body(source;horizon=1800,label="body")
    report=JSON3.read(read(joinpath(gradient_dir,"$label.json")))
    @assert bytes2hex(open(sha256,source))==report.source_sha
    @assert JSON3.read(JSON3.write(gradient_rules))==report.settings
    base=JSON3.read(read(source))
    results=NamedTuple[]
    println("Body repulsion, replay contact starts, extend unfinished outings only")
    flush(stdout)
    switch_at[]=1
    for run in report.runs
        seed=run.seed
        recorded=JSON3.read(read(joinpath(gradient_dir,"$label-outing-$seed.json")))
        duration=run.trips==run.returns ? report.seconds : horizon
        reset_gradient!()
        state=outing[]=outing_state(seed,false)
        trial=village_trial(base,"four_houses","doors",seed,duration)
        positions=[f.positions for f in trial[1:report.seconds]]
        push!(positions,duration>report.seconds ? trial[report.seconds+1].positions :
            [last(state.people[a].path)[2:3] for a in LW.IDS])
        metrics=encounter_metrics(positions,LW.IDS,gradient_rules.diameter)
        @assert JSON3.read(JSON3.write(metrics.episodes))==recorded.episodes
        prefix=filter(s->s.t<=report.seconds,peer_steps)
        rows=JSON3.read(read(joinpath(gradient_dir,"$label-$seed.json")))
        @assert length(prefix)==length(rows) && all(all(s[k]==r[k] for k in keys(s))
            for (s,r) in zip(prefix,rows))
        contacts=[contact_start(trial,positions,e) for e in metrics.episodes]
        follow=NamedTuple[]
        for p in recorded.people
            isempty(p.trips) && continue
            prior=last(p.trips)
            prior.arrival===nothing || continue
            trip=state.people[p.actor].trips[length(p.trips)]
            @assert trip.depart==prior.depart
            push!(follow,(;p.actor,trip...))
        end
        row=(;seed,duration,contacts,follow)
        println(row)
        flush(stdout)
        push!(results,row)
    end
    write(joinpath(gradient_dir,"$(label)_follow.json"),JSON3.write(results)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    load_body_comparison()
    follow_body(ARGS[1])
end
