# Local experiment. Only the adapter may dereference a visible silhouette.
include("peer_lookalike_probe.jl")
Base.include(LW,joinpath(@__DIR__,"../../src/lw/perception/peer_face.jl"))
Base.include(LW,joinpath(@__DIR__,"../../src/lw/decision/peer_face_attention.jl"))

function face_reader(world,heads,now,subject,geometry;illumination=1.)
    rho -> LW.peer_face_patch(LW.configured_communication_face_observe(
        world,OBSERVER,subject,heads,now,geometry;rho,illumination))
end

function demo_scene(distance,angle=0.)
    world = crossing_world()
    world.positions[HARU] = (0.,distance)
    world.positions[NATSU] = (0.,-20.)
    heads = Dict(OBSERVER=>0.,HARU=>180. - angle,NATSU=>0.)
    world,heads
end

function face_examples()
    world,heads = demo_scene(.25)
    memory = LW.PeerFacePatch[]
    labels = Symbol[] # Used only to display the inferred exemplar after matching.
    for style in keys(LW.COMMUNICATION_FACE_PROTOTYPES)
        geometry = LW.configured_communication_face(style)
        read_patch = face_reader(world,heads,(length(labels)+1)*SAMPLE_US,HARU,geometry)
        index = LW.remember_peer_face!(memory,read_patch(1.))
        @assert index == length(labels)+1
        push!(labels,style)
    end
    (;memory,labels)
end

function read_expression(examples,world,heads,now,silhouette,identity_rho,geometry;
                         active=true,illumination=1.)
    task = LW.configured_peer_face_task(identity_rho;active)
    read_patch = face_reader(world,heads,now,silhouette["ref"],geometry;illumination)
    reading = LW.attend_peer_face(read_patch,examples.memory,task.levels,task.initial,
                                  silhouette["range_upper"],silhouette["angle"];
                                  loss=task.loss,cost=task.cost)
    (;initial=task.levels[task.initial],reading.rho,reading.inspected,reading.cost,reading.net,
      before=examples.labels[reading.before.candidates],after=examples.labels[reading.after.candidates],
      status=reading.after.status,deviation=reading.observed.deviation,
      features=reading.observed.features,steps=reading.observed.steps)
end

function expression_trial(examples,style,distance;angle=0.,intensity=1.,
                          identity_rho=:coarse,active=true,illumination=1.)
    world,heads = demo_scene(distance,angle)
    sight = LW.social_sight(world,OBSERVER,heads,SAMPLE_US;illumination)
    isempty(sight["peers"]) && return (;style,distance,angle,intensity,status=:unseen)
    geometry = LW.configured_communication_face(style;intensity)
    face = read_expression(examples,world,heads,SAMPLE_US,only(sight["peers"]),
                           identity_rho,geometry;active,illumination)
    (;style,distance,angle,intensity,face...)
end

function worker_faces(examples;kwargs...)
    # Both workers make the same public shape. No identity hint in the face.
    geometry = LW.configured_communication_face(:worried)
    probe = (world,heads,now,slot,rho)->read_expression(examples,world,heads,now,slot,rho,geometry)
    worker_encounter(;face_probe=probe,kwargs...)
end

function reaction_sequence(examples)
    world,heads = demo_scene(1.)
    tracker = LW.PeerTracker()
    focus = LW.configured_peer_contact(TRACK_MEMORY)
    map(enumerate((:smile,:skeptical,:worried,:surprise,:neutral))) do (step,style)
        now = step*SAMPLE_US
        rows,slots = attend_frame!(tracker,focus,world,heads,now)
        person = only(rows)
        decision = only(focus.decisions)
        geometry = LW.configured_communication_face(style)
        face = read_expression(examples,world,heads,now,only(slots),decision.rho,geometry)
        (;step,style,person.guess,person.status,reason=decision.reason,H=person.rejected_H,face)
    end
end

function weak_expression_trial(examples)
    # The original nine examples are left unchanged. The tenth is just
    # another pattern of public motion, not a taught interpretation.
    expanded = deepcopy(examples)
    world,heads = demo_scene(.25)
    geometry = LW.configured_communication_face(:worried;intensity=.5)
    sample = face_reader(world,heads,SAMPLE_US,HARU,geometry)(1.)
    index = LW.remember_peer_face!(expanded.memory,sample)
    @assert index == length(expanded.labels)+1
    push!(expanded.labels,:example_10)
    (;before=expression_trial(examples,:worried,1.;intensity=.5),
      after=expression_trial(expanded,:worried,1.;intensity=.5))
end

function peer_face_report()
    examples = face_examples()
    cases = [expression_trial(examples,style,distance) for distance in (5.,3.,1.7,1.,.25)
                                                       for style in examples.labels]
    (;settings=LW.PEER_FACE_PROBE,labels=examples.labels,cases,
      varying=[expression_trial(examples,:worried,1.;intensity) for intensity in (.25,.5,.75,1.)],
      passive=expression_trial(examples,:worried,1.;active=false),
      weak=weak_expression_trial(examples),changing=reaction_sequence(examples),familiar=worker_faces(examples),
      stranger=worker_faces(examples;knows_natsu=false))
end

if abspath(PROGRAM_FILE) == @__FILE__
    println(JSON3.write(peer_face_report()))
end
