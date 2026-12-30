# Offline geometry at the instant recorded by the original pass trial.
# No alternate step is executed by an agent or used as learning evidence.
using Test
include("outing.jl")
const recorded=JSON3.read(read(joinpath(@__DIR__,"outing.json")))
const contacts=JSON3.read(read(get(ARGS,1,joinpath(@__DIR__,"contact_frames.json"))))

function contact_gap(frame;offset=0.,pace=1.)
    a,b=frame.actor,frame.peer
    start=Tuple(b.position).-Tuple(a.position)
    endpoint=if offset==0 && pace==1
        Tuple(a.finish)
    else
        # Compare one displacement only, preserving the observed step length
        # unless explicitly testing a shorter step or waiting.
        s,c=sincosd(offset)
        x,z=Tuple(a.finish).-Tuple(a.position)
        Tuple(a.position).+pace.*(x*c+z*s,z*c-x*s)
    end
    passage_gap(start,Tuple(b.finish).-endpoint)
end

function contact_comparison(e,angle)
    frame(t)=only(h for h in e.history if h.t==t)
    initial=frame(e.t)
    final=frame(e.done)
    a=initial.actor
    x,z=Tuple(a.finish).-Tuple(a.position)
    @test a.pending==e.peer && a.turn==e.turn
    @test isapprox(rem(atand(x,z)-a.intended-e.turn,360,RoundNearest),0.;atol=1e-9)
    @test contact_gap(frame(e.first_contact))<=contacts.diameter
    @test all(t->contact_gap(frame(t))>contacts.diameter,e.t:e.done-1)
    @test contact_gap(final)<=contacts.diameter
    @test final.actor.pending==e.peer
    @test any(p->p.id==e.peer && p.near,final.actor.peers)
    start=distance_between(Tuple(a.position),Tuple(initial.peer.position))
    @test (start<=contacts.diameter)==(e.first_contact<e.t)
    # First tick: opposite of the observed choice. Later tick: try either
    # side of that tick's uncorrected walk. Only count clear terrain.
    options=Float64[]
    if e.done==e.t
        a.opposite_clear && push!(options,contact_gap(initial;offset=-2e.turn))
    else
        @test final.actor.turn==0
        final.actor.left_clear && push!(options,contact_gap(final;offset=-angle))
        final.actor.right_clear && push!(options,contact_gap(final;offset=angle))
    end
    timing=start<=contacts.diameter ? :overlap : e.done==e.t ? :first : :later
    (;timing,start,closest=contact_gap(final),alternative=maximum(options;init=0.),
        half=contact_gap(final;pace=.5),wait=contact_gap(final;pace=0.),
        still=final.peer.position==final.peer.finish)
end

# Reconstruct private side trials in their original order. Verify the recorded
# choices and next probabilities before interpreting H at a contact.
function contact_learning(trial,details)
    rng=Xoshiro(trial.seed)
    for p in trial.people
        resident=walker(rand(rng,UInt64),Tuple(recorded.setting.sides))
        for turn in p.turns
            before=snapshot(resident,OUTING_MODE)
            attempt=choose_side!(resident,OUTING_MODE,turn.t-1)
            @test attempt.side==turn.side
            if turn.status in ("passed","touch")
                @test finish_side!(resident,OUTING_MODE,attempt,
                    (;travel=turn.travel,passed=turn.status=="passed"))
            else
                resolve_method!(resident.loop,attempt.source,nothing,nothing;creditable=false)
            end
            if turn.status=="touch"
                event=only(e for e in details if e.actor==p.actor && e.t==turn.t)
                first_step=only(f for f in event.history if f.t==turn.t)
                @test first_step.actor.right_probability==before.right_probability
                field=turn.side=="right" ? :right_H : :left_H
                after=snapshot(resident,OUTING_MODE)
                println("H ",(trial.seed,p.actor,turn.t,turn.side,before[field],after[field]))
            end
        end
        @test snapshot(resident,OUTING_MODE).right_probability==p.next_right
    end
end

@testset "Same encounters, actual walk directions and swept contact times" begin
    @test contacts.diameter==2HUMAN_COLLISION_RADIUS
    @test [r.seed for r in contacts.results]==[r.seed for r in recorded.runs if r.enabled]
    seen=Set()
    counts=Dict{Symbol,Int}()
    for r in contacts.results
        trial=only(u for u in recorded.runs if u.enabled && r.seed==u.seed)
        @test [(e.actor,e.peer,e.t,e.done,e.turn) for e in r.details]==
            [(p.actor,t.peer,t.t,t.done,t.turn) for p in trial.people for t in p.turns if t.status=="touch"]
        contact_learning(trial,r.details)
        for e in r.details
            report=contact_comparison(e,recorded.setting.turn)
            key=(r.seed,e.done,minmax(String(e.actor),String(e.peer)))
            println((r.seed,e.actor,e.peer,e.t,e.done)," ",report)
            key in seen && continue
            push!(seen,key)
            counts[report.timing]=get(counts,report.timing,0)+1
        end
    end
    println("Scenes by timing ",counts)
end
