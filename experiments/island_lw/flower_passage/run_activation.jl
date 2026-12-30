using Test, Base64
include("activation.jl")

function verify_activation(input,report)
    reach=input.walk[end][2]
    patch=report.petals
    main,rotated=report.scenarios
    @testset "B at 3s: observed risk, recall, then selection" begin
        @test walk_recall(XY[],reach,0,4.)===nothing
        for plan in (walk_recall(patch,reach,0,0.;H=20.),
                     walk_recall(patch,reach,0,4.;fragility=0.),
                     walk_recall(XY[(2.,3.)],reach,0,4.))
            @test iszero(plan.current.damage)
            @test plan.band===nothing
            @test activated_walk(plan,0.).indices==[WALK]
        end
        # Calling up a precaution is distinct from the drag of crossing.
        weak=walk_recall(patch,reach,0,.25)
        @test weak.activation==walk_recall(patch,reach,0,.25;resistance=0.).activation
        @test weak.activation==walk_recall(patch,reach,0,1.;fragility=.25).activation
        @test weak.activation==walk_recall(repeat(patch,2),reach,0,.25).activation
        @test weak.activation[4]>walk_recall(patch,reach,0,.25;time_cost=.25).activation[4]
        no_gain=walk_recall(patch,reach,0,4.;gap_ratio=1.,error_ratio=1.)
        @test no_gain.activation[4]==0.
        @test all(r->r.slow_lit==0. && r.slow_rate==0.,rotated.rows)
        @test first(main.rows).only_walk==1. && last(main.rows).only_walk<1.
        @test all(r->0<r.slow_rate<r.slow_lit,main.rows[2:end])
        @test all(r->r.activation[5]==0.,main.rows)
        # Reflection, equal support and a counterfactual with no stems.
        mirror=XY[(-x,z) for (x,z) in patch]
        reflected=walk_recall(mirror,reach,0,.25)
        @test reflected.activation≈weak.activation[[5,6,3,4,1,2]]
        @test activation_distribution(reflected).probabilities≈main.rows[2].probabilities[[5,6,3,4,1,2]]
        centre=walk_recall(XY[(0.,3.)],reach,0,.25)
        @test centre.activation[1]==centre.activation[5]>0.
        @test all(l->(1 in l.indices)==(5 in l.indices),activation_distribution(centre).lists)
        bare=activation_scenario(patch,reach,6,[])
        @test all(r->iszero(r.hit_rate),bare.rows)
        @test first(rotated.rows).hit_rate==1.
        @test [r.counts for r in bare.rows]==[r.counts for r in rotated.rows]
        # Expansion widens recall without reweighting an identical active set.
        wide=walk_recall(patch,reach,0,.25;H=20.)
        @test wide.activation[4]>weak.activation[4]>0.
        @test activated_walk(wide,0.).probabilities==activated_walk(weak,0.).probabilities
        @test all(iszero,wide.activation[[2,5,6]])
        for scene in report.scenarios
            paths=gait_paths(patch,reach,scene.angle)
            @test issorted([r.mean_candidates for r in scene.rows])
            for row in scene.rows
                @test sum(row.probabilities)≈1.
                @test all(row.probabilities .<= row.activation .+ 1e-12)
                @test sum(row.counts)==RULES.repetitions
                @test all(row.counts .<= row.lit_counts)
                @test maximum(abs.(row.lit_counts./RULES.repetitions .- row.activation))<.04
                @test maximum(abs.(row.counts./RULES.repetitions .- row.probabilities))<.04
                @test row.mean_candidates≈sum((l.upper-l.lower)*length(l.indices) for l in row.sets)
                @test row.only_walk≈sum((l.upper-l.lower for l in row.sets if l.indices==[WALK]);init=0.)
                old=pace_choice(paths,row.bond)
                @test row.baseline.probabilities≈old.probabilities
                for l in row.sets
                    @test l.indices==findall(>(l.lower),row.activation)
                    @test length(l.estimates)==length(l.indices)==length(l.probabilities)
                    @test sum(l.probabilities)≈1.
                    @test [e.net for e in l.estimates]≈[old.estimates[i].net for i in l.indices]
                end
            end
        end
    end
end

function main(input_dir,output_dir)
    input=JSON3.read(read(joinpath(input_dir,"b3.json"),String))
    report=run_activation(input)
    for s in report.scenarios
        println("angle ",s.angle,"  bond   lit   chosen   mean   only_walk   counts")
        for r in s.rows
            println(r.bond,"  ",round.(100 .*r.activation;digits=2),"  ",
                round.(100 .*r.probabilities;digits=2),"  ",round(r.mean_candidates;digits=3),
                "  ",round(100*r.only_walk;digits=2),"  ",r.counts)
        end
    end
    for c in report.controls
        println("bond ",c.bond,"  H ",c.H,"  lit ",round.(100 .*c.activation;digits=2))
    end
    verify_activation(input,report)
    mkpath(output_dir)
    json=JSON3.write(report)
    html=replace(read(joinpath(@__DIR__,"pace.html.in"),String),
        "__B3_PNG__"=>"data:image/png;base64,"*base64encode(read(joinpath(input_dir,"b3.png"))),
        "__RESULT_JSON__"=>json)
    write(joinpath(output_dir,"index.html"),html)
    write(joinpath(output_dir,"result.json"),json*"\n")
    println(joinpath(output_dir,"index.html"))
end
main(length(ARGS)>=1 ? ARGS[1] : (@__DIR__),
     length(ARGS)>=2 ? ARGS[2] : normpath(joinpath(@__DIR__,"../../../outputs/flower-activation")))
