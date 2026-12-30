using Test
include("peer_face_probe.jl")

@testset "A face is evidence of shape, independent of personal identity" begin
    examples = face_examples()
    @test length(examples.memory) == 9
    @test fieldnames(LW.PeerFacePatch) == (:visible,:deviation,:features,:steps)
    @test all(p->p.steps == 8 && all(!isnothing,p.features),examples.memory)
    @test LW.remember_peer_face!(examples.memory,first(examples.memory)) == 1
    @test length(examples.memory) == 9

    # Keep the true example among compatible shapes across non-nested
    # rounding grids, even at the 4-step mouth-curve boundary.
    for distance in (.25,.75,1.,1.7,2.,2.3,3.,5.), style in examples.labels
        row = expression_trial(examples,style,distance;identity_rho=:fine)
        @test row.status === :unresolved || style in row.after
        @test !row.inspected && row.cost == 0.
    end
    for style in examples.labels
        row = expression_trial(examples,style,1.)
        @test row.after == [style]
        @test row.status === (style === :neutral ? :coarse_only : :distinct)
        @test expression_trial(examples,style,3.).status === :unresolved
    end
    @test expression_trial(examples,:smile,1.).rho == .5
    @test expression_trial(examples,:worried,1.).rho == 1.
    @test expression_trial(examples,:smile,1.7).rho == 1.
    passive = expression_trial(examples,:worried,1.;active=false)
    @test !passive.inspected && passive.status === :ambiguous
    @test Set(passive.after) == Set((:skeptical,:worried,:strained))
    @test expression_trial(examples,:neutral,1.).deviation == 0.
    @test expression_trial(examples,:worried,1.;intensity=.25).status === :unfamiliar
    for angle in (90.,180.)
        row = expression_trial(examples,:worried,1.;angle,identity_rho=:fine)
        @test row.status === :unresolved && row.deviation === nothing && isempty(row.after)
    end
    @test expression_trial(examples,:smile,1.;illumination=0.,identity_rho=:fine).status in (:unseen,:unresolved)
    world,heads = demo_scene(1.)
    geometry = LW.configured_communication_face(:worried)
    hidden = LW.peer_face_patch(LW.configured_communication_face_observe(
        world,OBSERVER,HARU,heads,SAMPLE_US,geometry;rho=1.,illumination=1.,
        visual_obstacles=[LW.RDLMigrationProbe.Circle(0.,.5,.1)]))
    @test LW.peer_face_match(examples.memory,hidden).status === :unseen
    @test LW.remember_peer_face!(examples.memory,hidden) === nothing
    reader = face_reader(world,heads,SAMPLE_US,HARU,geometry)
    @test LW.remember_peer_face!(examples.memory,reader(.5)) === nothing
    @test LW.peer_face_match(LW.PeerFacePatch[],reader(1.)).status === :unfamiliar
    @test length(examples.memory) == 9
    calls = Float64[]
    sample(rho) = (push!(calls,rho); reader(rho))
    costly = LW.attend_peer_face(sample,examples.memory,LW.PEER_FACE_PROBE.levels,1,1.25,0.;
                                 loss=1.,cost=1.)
    @test !costly.inspected && calls == [0.]
    empty!(calls)
    active = LW.attend_peer_face(sample,examples.memory,LW.PEER_FACE_PROBE.levels,1,1.25,0.;
                                 loss=1.,cost=LW.PEER_FACE_PROBE.cost)
    @test active.inspected && calls == [0.,1.]
end

@testset "Expression can change while the person track stays the same" begin
    examples = face_examples()
    weak = weak_expression_trial(examples)
    @test weak.before.after == [:puzzled] && weak.before.rho == .5
    @test weak.after.after == [:example_10] && weak.after.rho == 1.
    @test length(examples.memory) == 9
    changing = reaction_sequence(examples)
    @test all(row->row.guess == "ハル" && iszero(row.H),changing)
    @test all(row->row.reason === :unchanged,changing[2:end])
    @test all(row->row.face.after == [row.style],changing)
    @test changing[2].face.before == changing[3].face.before
    @test changing[2].face.after != changing[3].face.after
    for known in (true,false)
        baseline = worker_encounter(knows_natsu=known)
        probe = worker_faces(examples;knows_natsu=known)
        @test probe == worker_faces(examples;knows_natsu=known,swap_ids=true)
        @test probe.prior == baseline.prior && probe.conflicts == baseline.conflicts
        for (row,old) in zip(probe.series,baseline.series)
            @test Base.structdiff(row,(face=nothing,)) == old
        end
        @test all(row->row.face.status === :unresolved,probe.series[1:3])
        front = last(probe.series)
        @test front.truth == "ナツ" && front.confirmed == (known ? "ナツ" : "ハル")
        @test front.face.after == [:worried]
        @test front.face.inspected == !known
    end
end
