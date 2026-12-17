using Test
include("growth_longrun.jl")

@testset "Island checkpoint and exact observation prefix" begin
    mktempdir() do root
        previous=joinpath(root,"previous")
        resumed=joinpath(root,"resumed")
        first_day=run_breeding(previous;days=1,comparison=:growth,checkpoint=true)
        @test first_day.complete && isfile(joinpath(previous,"state.jls"))
        # A completed log line and a partial frame beyond the save must not
        # become part of the resumed run.
        for name in ("events.jsonl","days.jsonl","family.bin")
            open(joinpath(previous,name),"a") do io
                write(io,"tail")
            end
        end
        second_day=run_breeding(resumed;days=2,comparison=:growth,checkpoint=true,resume=previous)
        @test second_day.complete && second_day.from_day==1 && second_day.days==2
        @test endswith(read(joinpath(previous,"events.jsonl"),String),"tail")
        @test_throws ErrorException run_breeding(resumed;comparison=:growth,days=3,resume=previous)
        @test_throws ErrorException run_breeding(joinpath(root,"bad");comparison=:control,days=3,resume=previous)
        direct=breeding_state(:family;growth=true)
        frames=IOBuffer()
        rows=readlines(joinpath(resumed,"days.jsonl"))
        @test length(rows)==2
        for day in 1:2
            row=breeding_day!(direct,frames)
            @test row.energy==JSON3.read(rows[day]).energy
        end
        @test read(joinpath(resumed,"family.bin"))==take!(frames)
        @test readlines(joinpath(resumed,"events.jsonl"))==JSON3.write.(direct.events)
        saved=deserialize(joinpath(resumed,"state.jls")).run
        @test saved.trial.island_run.herd.rng==direct.trial.island_run.herd.rng
        @test saved.rng==direct.rng && saved.calendar_rng==direct.calendar_rng
        @test saved.trial.island_run.herd.profiles==direct.trial.island_run.herd.profiles
        @test island_stag_balance(saved)==island_stag_balance(direct)
        save_breeding(resumed,saved,4,:family,:growth,true)
        @test !isfile(joinpath(resumed,"state.tmp"))
    end
end
