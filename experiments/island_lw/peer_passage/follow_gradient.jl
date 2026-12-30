# Follow only unfinished gradient trips. The extra seconds are never included
# in the paired contact counts. Compare the replayed prefix before interpreting it.
include("gradient_compare.jl")
include("gradient_probe.jl")
load_gradient_probe()

function follow_gradient(source;horizon=1800)
    report=JSON3.read(read(joinpath(gradient_dir,"gradient.json")))
    @assert bytes2hex(open(sha256,source))==report.source_sha
    base=JSON3.read(read(source))
    home=Tuple(gradient_reference.home)
    results=NamedTuple[]
    println("Unfinished gradient trips only | original settings | replay ",report.seconds,
        " s then extend through ",horizon," s | measurements only")
    for run in report.runs
        run.mode=="gradient" || continue
        open=[p for p in run.people if !isempty(p.trips) && last(p.trips).arrival===nothing]
        isempty(open) && continue
        reset_gradient!()
        outing[]=outing_state(run.seed,false)
        first_frames=village_trial(base,"four_houses","doors",run.seed,report.seconds)
        @assert JSON3.read(JSON3.write([person_row(outing[].people[a],home) for a in LW.IDS]))==run.people
        reset_gradient!()
        outing[]=outing_state(run.seed,false)
        trial=village_trial(base,"four_houses","doors",run.seed,horizon)
        @assert trial[1:report.seconds]==first_frames
        for p in open
            a=p.actor
            i=findfirst(==(a),LW.IDS)
            person=outing[].people[a]
            trip=person.trips[length(p.trips)]
            @assert trip.depart==last(p.trips).depart
            stop=something(trip.arrival,horizon)
            distance(t)=distance_between(trial[t+1].positions[i],home)
            outside=argmax(distance,trip.depart:report.seconds)
            near=filter(t->distance(t)<=gradient_reference.clearing,outside:report.seconds)
            steps=[s for s in peer_steps if s.a==a && outside<s.t<=stop && (s.turn!=0 || s.pace!=1)]
            row=(;run.seed,actor=a,trip,horizon,matched=report.seconds,
                farthest=outside,back_in_village=isempty(near) ? nothing : first(near),
                min_before_cutoff=minimum(distance,outside:report.seconds),at_cutoff=distance(report.seconds),
                deposits=filter(d->d.t<=stop+1,person.deposits),steered=length(steps),
                after_cutoff=count(s->s.t>report.seconds,steps))
            println(row)
            push!(results,row)
        end
    end
    write(joinpath(gradient_dir,"gradient_follow.json"),JSON3.write(results)*"\n")
end

if abspath(PROGRAM_FILE)==@__FILE__
    follow_gradient(ARGS[1])
end
