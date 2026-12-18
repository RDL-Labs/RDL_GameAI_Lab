using Test
include("river_audit.jl")

@testset "Crossing requires both banks and sampled water within one reach" begin
    function trip(sides...)
        trace=BankTrace()
        [bank_event!(trace,s) for s in sides]
    end
    @test trip(:west,:water,:water,:east)==[:none,:none,:none,:crossed]
    @test trip(:east,:water,:west,:water,:east)[[3,5]]==[:crossed,:crossed]
    @test last(trip(:east,:water,:east))==:returned
    @test last(trip(:outside,:water,:east))==:unresolved
    @test trip(:west,:water,:outside,:east)==[:none,:none,:unresolved,:none]
    @test last(trip(:west,:east))==:none
end

@testset "Initial bank labels are observations, not group assignments" begin
    run=breeding_state(:banks;growth=true)
    herd=run.trial.island_run.herd
    island=run.trial.island_run.pasture.map
    founders=bank_founders()
    @test length(founders)==length(unique(f.point for f in founders))==24
    @test all(herd.alive) && all(iszero,herd.mother)
    @test run.trial.migration.guide===nothing && run.trial.migration.lesson===nothing
    @test run.rut.drives===run.encounters.drives
    for reach in RIVER_REACHES
        area=bank_sections(island.surface,reach)
        @test bank_at(area,reach.x,reach.z)==:water
        for side in BANK_SIDES
            ids=findall(f->f.reach==reach.name && f.side==side,founders)
            @test length(ids)==4 && count(i->run.life[i].female,ids)==3
            for id in ids
                p=Deer.position(herd.animals,id)
                @test p==founders[id].point && bank_at(area,p...)==side
                @test island_sample(island,p...)==herd.world.material[herd.animals.current_cell[id]]
                @test H.clear(herd.world,p,p,herd.obstacle_grid)
                @test maximum(abs,p.-CAMP_WINDOW.centre)>CAMP_WINDOW.half
            end
        end
    end
    @testset "One previous winter place per bank, without training or extra draws" begin
        migration=run.trial.migration
        rngs=deepcopy((run.calendar_rng,run.rng,herd.rng))
        @test all(m->all(isnothing,m.previous),migration.memory)
        record=configured_bank_winter_memory!(run)
        @test [r.id for r in record.seeds]==[1,5,9,13,17,21]
        @test rngs==(run.calendar_rng,run.rng,herd.rng)
        @test migration.guide===migration.lesson===nothing
        @test sum(m->count(!isnothing,m.previous),migration.memory)==length(record.seeds)
        @test Deer.configured_deer_season(270)==3 && Deer.configured_deer_season(271)==record.season
        for r in record.seeds
            memory=migration.memory[r.id]
            place=memory.previous[record.season]
            @test run.life[r.id].female && isempty(memory.current)
            @test Deer.distance(place.centre.+r.origin,r.target)<1e-7
            @test hypot(Deer.recall_pull(place,migration.displacement[r.id])...)>0
            @test isnothing(memory.previous[migration.season])
        end
        @test migration.memory[17].previous[4] !== migration.memory[21].previous[4]
        @test_throws AssertionError configured_bank_winter_memory!(run)
    end
    @testset "Arrival ends this winter's recall, not feeding or future learning" begin
        migration=run.trial.migration
        @test isnothing(configured_winter_arrivals(run))
        run.elapsed=3*(Deer.ISLAND_YEAR.days÷4)
        migration.season=Deer.configured_deer_season(run.elapsed+1)
        arrived=configured_winter_arrivals(run)
        @test !any(arrived)
        memory=migration.memory[17]
        place=memory.previous[migration.season]
        radius=Deer.DEER_PLACE.radius
        before_rng=deepcopy(herd.rng)
        outside=place.centre.+(radius+1.,0.)
        migration.displacement[17]=outside
        configured_check_winter_arrivals!(run,arrived,0)
        @test !any(arrived)
        migration.displacement[17]=place.centre.+(radius,0.)
        configured_check_winter_arrivals!(run,arrived,1)
        @test findall(arrived)==[17]
        @test last(run.events)==(;kind=:winter_arrival,day=271,second=1,id=17,gap=radius)
        migration.displacement[17]=outside
        configured_check_winter_arrivals!(run,arrived,2)
        @test count(e->e.kind==:winter_arrival,run.events)==1
        @test memory.previous[4]===place && herd.rng==before_rng
        @test configured_winter_arrivals(run)==arrived
        pull_args=(migration,17,(0.,0.),(grass=0.,),(drive=1.,),herd.attention[17],herd.animals.current_cell[17])
        @test Deer.migration_pull(pull_args...)[1]<0
        @test Deer.migration_pull(pull_args...;place_reached=arrived[17])==(0.,0.)
        # Restoring the existing event list also works on the following day.
        buf=IOBuffer()
        serialize(buf,run.events)
        run.events=deserialize(seekstart(buf))
        run.elapsed+=1
        @test configured_winter_arrivals(run)==arrived
        Deer.record_bite!(memory,outside,1.)
        Deer.finish_season!(memory,migration.season)
        @test memory.previous[4].centre==outside
        run.elapsed+=Deer.ISLAND_YEAR.days
        @test !any(configured_winter_arrivals(run))
    end
end

@testset "Sampled crossings, downstream swims and camp visits are distinct" begin
    mktempdir() do dir
        founders=bank_founders()
        open(joinpath(dir,"family.bin"),"w") do io
            for tick in 1:DAY÷FAMILY_SAMPLE, (id,f) in pairs(founders)
                # Synthetic samples only. Deer 1 crosses the measured channel,
                # deer 5 swims downstream, and deer 2 visits camp for one frame.
                point=if id==1 && tick>=2
                    tick==2 ? (1055.,134.) : (1061.,134.)
                elseif id==5 && tick==2
                    (1158.,-38.)
                elseif id==2 && tick==3
                    Float64.(CAMP_WINDOW.centre)
                else
                    f.point
                end
                write(io,point...,UInt8(H.REST))
            end
        end
        row=(;day=1,energy=ones(length(founders)),alive=length(founders),pregnant=0)
        write(joinpath(dir,"days.jsonl"),JSON3.write(row)*"\n")
        summary=audit_banks(dir,1)
        @test summary.reach_crossings==1 && only(summary.events).id==1
        @test summary.water_samples==2 && summary.water_ids==[1,5]
        @test length(summary.wet_trips)==2 && summary.unfinished_water_samples==0
        @test only(summary.visits)==(;day=1,id=2,samples=1)
        @test only(first(summary.cohorts).opposite)==(;id=1,day=1)
    end
end
