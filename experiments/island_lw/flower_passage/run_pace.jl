using Test, Base64
include("pace.jl")

function verify_pace(input,report)
    reach=input.walk[end][2]
    patch=report.petals
    @testset "B at 3s: slow only near the observed patch" begin
        @test length(patch)==16
        @test pace_choice(gait_paths(XY[],reach,0),4.)===nothing
        @test subpath(((0.,0.),(1.,1.),(0.,2.)),.25,.75)==[(.5,.5),(1.,1.),(.5,1.5)]
        for s in report.scenarios
            routes=local_paths(reach,s.angle)
            modes=gait_paths(patch,reach,s.angle)
            for (i,path) in enumerate(s.paths)
                @test path.points==routes[i].points
                @test path.ordinary.seconds<path.slow.seconds<PACE.horizon
                @test 2*PACE.paw_half<=path.foot_half<RULES.foot_half
                @test path.ordinary.contact≈expected_contact(path.points,patch)
                @test modes[i].before[end]==path.zone[1]
                @test modes[i].after[1]==path.zone[end]
                duration(points,speed)=sum(distance(a,b) for (a,b) in zip(points,Iterators.drop(points,1)))/speed
                @test path.slow.seconds≈duration(modes[i].before,1.)+
                    duration(path.zone,PACE.speed_ratio)+duration(modes[i].after,1.)
                @test issubset(path.slow.contacts,path.ordinary.contacts)
            end
            for r in s.rows
                @test sum(r.probabilities)≈1
                @test sum(r.routes)≈1
                @test sum(r.counts)==RULES.repetitions
                @test maximum(abs.(r.counts./RULES.repetitions .- r.probabilities))<.04
                # Ordinary gaits recover the previous three-way comparison.
                old=compare_paths(routes,patch,r.bond)
                @test [est.net for est in r.estimates[1:2:end]]≈[est.net for est in old.estimates]
                @test r.routes≈relational_score_distribution([max(r.estimates[i].net,r.estimates[i+1].net)
                    for i in 1:2:6])
                for (i,path) in enumerate(s.paths), (j,gait) in enumerate(GAITS)
                    est=r.estimates[2i-2+j]
                    mode=getproperty(path,gait)
                    @test est.drag≈mode.contact*RULES.resistance
                    @test est.damage≈mode.contact*RULES.fragility*r.bond
                    @test est.net≈-path.length-est.drag-est.damage-PACE.time_cost*(mode.seconds-path.length)
                end
            end
        end
        main,control=report.scenarios
        direct=main.paths[2]
        @test 0<direct.slow.contact<direct.ordinary.contact<1
        @test isempty(direct.ordinary.contacts) && isempty(direct.slow.contacts)
        @test !isempty(control.paths[2].slow.contacts)
        @test all(isempty(getproperty(s.paths[1],g).contacts) for s in report.scenarios for g in GAITS)
        @test argmax.(getproperty.(main.rows,:probabilities))==[3,3,4,4,4,1]
        @test issorted([r.slow_if_straight for r in main.rows])
        @test all(r->r.slow_if_straight≈first(control.rows).slow_if_straight,control.rows)
        cheap,urgent,_=report.controls
        @test all(r->argmax(r.probabilities)!=4,urgent.rows)
        @test argmax(last(cheap.rows).probabilities)==4
        @test argmax(last(control.rows).probabilities)==1
        mirrored=gait_paths(XY[(-x,z) for (x,z) in patch],reach,0)
        for r in main.rows
            @test pace_choice(mirrored,r.bond).probabilities≈r.probabilities[[5,6,3,4,1,2]]
        end
        # With no precision gain, slower steps cannot improve the route.
        for r in report.controls[end].rows
            @test all(r.probabilities[1:2:end].>r.probabilities[2:2:end])
            @test r.routes≈compare_paths(local_paths(reach,0),patch,r.bond).probabilities
        end
        # A synthetic marginal stem in the slow band versus outside it.
        width=(direct.foot_half+RULES.foot_half)/2+RULES.recalled_radius
        stems=[(width,first(direct.zone)[2]+.1,RULES.recalled_radius),(width,1.,RULES.recalled_radius)]
        testpath=audit_pace(gait_paths(patch,reach,0)[2],stems)
        @test testpath.ordinary.contacts==[1,2]
        @test testpath.slow.contacts==[2]
    end
end

function main(input_dir,output_dir)
    input=JSON3.read(read(joinpath(input_dir,"b3.json"),String))
    report=run_pace(input)
    for s in report.scenarios
        println("angle ",s.angle,"  ",[(m.seconds,m.contact,length(m.contacts)) for p in s.paths for m in (p.ordinary,p.slow)])
        for r in s.rows
            println(r.bond,"  ",round.(100 .*r.probabilities;digits=2),"  routes ",
                round.(100 .*r.routes;digits=2),"  slow ",round(100*r.slow_rate;digits=2),"  hit ",round(100*r.hit_rate;digits=2))
        end
    end
    for c in report.controls
        println("time ",c.time_cost," careful ",c.careful,"  ",[argmax(r.probabilities) for r in c.rows])
    end
    verify_pace(input,report)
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
     length(ARGS)>=2 ? ARGS[2] : normpath(joinpath(@__DIR__,"../../../outputs/flower-pace")))
