using Test, Base64
include("probe.jl")

function verify(input,report)
    @testset "B return, 3s: cost versus damage" begin
        @test any(p->p[1]==70&&p[2]==40,input.pixels)
        @test !isempty(report.petals)
        @test minimum(first,report.petals)<input.radius
        @test isempty(verify_path(input.walk,report.stems))
        @test verify_path([(0.,0.),(0.,1.),(0.,0.)],[(0.,.5,.032)])==[1]
        @test report.scenarios[1].paths[2].hit==0
        @test report.scenarios[2].paths[2].hit>0
        reach=input.walk[end][2]
        for s in report.scenarios
            routes=local_paths(reach,s.angle)
            @test all(p->p.points[end]==routes[2].points[end],routes)
            @test routes[1].length≈routes[3].length>routes[2].length
            @test compare_paths(routes,XY[],4.)===nothing
            @test all(p->0<=p.contact<=1,s.paths)
            @test s.paths[1].contact<s.paths[2].contact<=s.paths[3].contact
            @test s.paths[1].hit==0<s.paths[3].hit
            @test issorted([r.probabilities[1] for r in s.rows])
            @test issorted([r.hit_rate for r in s.rows],rev=true)
            @test argmax(first(s.rows).probabilities)==2
            @test argmax(last(s.rows).probabilities)==1
            @test last(s.rows).hit_rate<first(s.rows).hit_rate
            for row in s.rows
                @test sum(row.counts)==RULES.repetitions
                @test sum(row.probabilities)≈1
                @test maximum(abs.(row.counts./RULES.repetitions .- row.probabilities))<.04
                for i in 1:3
                    term=row.estimates[i]
                    @test term.drag==first(s.rows).estimates[i].drag
                    @test term.damage≈s.paths[i].contact*row.bond*RULES.fragility
                    @test term.net≈-s.paths[i].length-term.drag-term.damage
                end
            end
            # The two perturbations are independent. A durable patch can still
            # resist passage. A fragile patch can be damaged despite zero drag.
            protected=compare_paths(routes,report.petals,4.;fragility=0.)
            @test protected.probabilities==first(s.rows).probabilities
            frictionless=compare_paths(routes,report.petals,4.;resistance=0.)
            @test argmax(frictionless.probabilities)==1
            @test all(estimate->iszero(estimate.drag),frictionless.estimates)
            @test all(i->frictionless.estimates[i].damage==last(s.rows).estimates[i].damage,1:3)
            @test first(s.rows).probabilities==compare_paths(routes,repeat(report.petals,2),0.).probabilities
            # No inherent preference for the left. Reflect only the observation.
            if s.angle==0
                mirror=XY[(-x,z) for (x,z) in report.petals]
                @test compare_paths(routes,mirror,4.).probabilities≈reverse(last(s.rows).probabilities)
            end
        end
    end
end

function main(input_dir,output_dir)
    input=JSON3.read(read(joinpath(input_dir,"b3.json"),String))
    report=run_probe(input)
    verify(input,report)
    mkpath(output_dir)
    json=JSON3.write(report)
    html=replace(read(joinpath(@__DIR__,"plot.html.in"),String),
        "__B3_PNG__"=>"data:image/png;base64,"*base64encode(read(joinpath(input_dir,"b3.png"))),
        "__RESULT_JSON__"=>json)
    write(joinpath(output_dir,"index.html"),html)
    write(joinpath(output_dir,"result.json"),json*"\n")
    for s in report.scenarios
        println("heading ",s.angle,"  stems ",map(p->p.hit,s.paths))
        for row in s.rows
            println(row.bond,"  ",round.(100 .*row.probabilities;digits=2),"  contact ",
                round(100*row.hit_rate;digits=2),"%  n=",row.counts)
        end
    end
    println(joinpath(output_dir,"index.html"))
end
main(length(ARGS)>=1 ? ARGS[1] : (@__DIR__),
     length(ARGS)>=2 ? ARGS[2] : normpath(joinpath(@__DIR__,"../../../outputs/flower-b3")))
