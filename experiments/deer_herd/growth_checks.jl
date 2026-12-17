using Test
include("growth_audit.jl")

@testset "Male growth, feeding demand and maternal attention" begin
    male=Deer.DeerLife(female=false,born=0)
    female=Deer.DeerLife(female=true,born=0)
    year=Deer.ISLAND_YEAR.days
    adult=Deer.deer_profile(male,year)
    half=Deer.deer_profile(male,year+year÷2)
    grown=Deer.deer_profile(male,2year)
    @test Deer.deer_profile(male,0)==Deer.DEFAULT_PROFILE
    @test Deer.deer_profile(female,2year)==Deer.DEFAULT_PROFILE
    @test Deer.deer_profile(male,year÷2).cost_factor≈1.05
    @test adult.cost_factor==half.cost_factor==grown.cost_factor==1.10
    @test (adult.maternal_bonus,half.maternal_bonus,grown.maternal_bonus)==(1.,.5,0.)
    @test Deer.deer_profile(male,3year)==grown
    @test Deer.mother_spacing(adult)==Deer.HERD.mother_gap
    @test Deer.mother_spacing(grown)==Deer.HERD.companion_gap
    herd=Deer.build(SCENE,[(-6.,26.),(-6.,29.)],[2,0];seed=first(SEEDS))
    herd.gaze[1]=pi/2
    a=herd.animals
    a.state.=H.GRAZE
    snapshot(profile)=begin
        herd.profiles[1]=profile
        Deer.observe(herd,1,nothing,1.;flight_mode=:sync)
    end
    young,mid,independent=snapshot(adult),snapshot(half),snapshot(grown)
    @test young.contact==independent.contact==(-6.,29.)
    @test young.feeding≈3independent.feeding
    @test mid.feeding≈2independent.feeding
    @test young.pull[2]>mid.pull[2]>independent.pull[2]==0.
    herd.mother[1]=0
    peer=snapshot(Deer.DEFAULT_PROFILE)
    @test peer.feeding==independent.feeding && peer.pull==independent.pull
    herd.mother[1]=2
    a.state[2]=H.FLEE
    herd.moved[2]=true
    @test snapshot(adult).runners==snapshot(grown).runners
    @test snapshot(adult).runner_weight==snapshot(grown).runner_weight
    # Identical rest, same initial energy. Only the physical debit differs.
    herd.profiles[1]=adult
    a.energy.=80.
    for i in 1:2
        Deer.execute!(herd,i,(;state=H.REST,heading=0.,request=0.,calling=false))
    end
    @test 80-a.energy[1]≈(80-a.energy[2])*adult.cost_factor
    @test Deer.feeding_pressure(a.energy[1],0.).drive>Deer.feeding_pressure(a.energy[2],0.).drive
end

@testset "Family proximity is not dispersal" begin
    states=fill(H.REST,5)
    points=[(0.,0.),(30.,0.),(31.,0.),(60.,0.),(30.,1.)]
    with_doe=family_sample(points,states,5,1)
    @test with_doe.mother>FAR_FROM_GROUP && with_doe.founders==1
    points[5]=(53.,0.)
    @test family_sample(points,states,5,1).founders==FAR_FROM_GROUP
    points[5]=(60.,1.)
    beside_stag=family_sample(points,states,5,1)
    @test beside_stag.pair && beside_stag.nearest==1 && beside_stag.founders>FAR_FROM_GROUP
    states[4]=0
    alone=family_sample(points,states,5,1)
    trajectory=[with_doe;fill(alone,FAMILY_DAY-1);beside_stag;with_doe]
    result=family_interval(trajectory,800)
    @test result.far==FAMILY_DAY && result.far_alone==FAMILY_DAY-1
    @test result.runs.at_least_one_day==1 && result.runs.longest==FAMILY_DAY
    @test result.runs.first_day==800 && result.runs.last_day==result.runs.return_day==801
    @test away_runs(trajectory[1:end-1],800).return_day===nothing
    @test away_runs([alone,with_doe,alone],800).longest==1
    @test family_interval(FamilySample[],800)===nothing
    a,b=(;day=1,child=5),(;day=2,child=6)
    paired=paired_away([fill(with_doe,FAMILY_DAY);alone;with_doe],[alone,alone],a,b)
    @test paired.near==paired.both==1 && paired.first_near==paired.last_near==3
    @test paired_away([alone],[alone],a,b).both==0
end

@testset "Samples start after birth and keep stable IDs" begin
    run=breeding_state(:family;growth=true)
    herd=run.trial.island_run.herd
    @test herd.profiles[4].cost_factor==Deer.DEER_GROWTH.stag_cost
    @test all(i->herd.profiles[i]==Deer.DEFAULT_PROFILE,RUT_YEARS.group)
    mktempdir() do out
        path=joinpath(out,"family.bin")
        open(path,"w") do file
            for _ in 1:FAMILY_DAY
                family_frame!(file,herd)
            end
            run.elapsed=1
            run.life[2].sire=4
            Deer.add_fawn!(run,2)
            for k in 1:FAMILY_DAY
                k==FAMILY_DAY && (herd.alive[2]=false)
                family_frame!(file,herd)
            end
        end
        summary=(;complete=true,layout="family",initial=4,sample=FAMILY_SAMPLE,days=2,births=1)
        days=[(;day=1,energy=zeros(5)),(;day=2,energy=zeros(5))]
        read_series()=only(family_samples(out,summary,days,[last(run.events)]))
        samples=read_series()
        @test length(samples)==FAMILY_DAY
        @test first(samples).mother==0. && isnan(last(samples).mother)
        @test family_interval(samples,2).mother_alive==FAMILY_DAY-1
        open(path,"a") do file
            write(file,UInt8(1))
        end
        @test_throws AssertionError read_series()
    end
end
