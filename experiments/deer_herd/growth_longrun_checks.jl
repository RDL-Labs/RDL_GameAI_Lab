using Test
include("growth_longrun.jl")

@testset "Stag drive follows the breeding calendar across year boundaries" begin
    active_days=[day for day in 1:3600 if Deer.configured_deer_stag_drive_active(day-1;seasonal=true)]
    @test active_days==[360year+day for year in 0:9 for day in 211:240]
    @test all(Deer.configured_deer_stag_drive_active,0:3599)
end

@testset "Island checkpoint and exact observation prefix" begin
    @test filter(breeding_checkpoint_due,0:3600)==collect(180:180:3600)
    mktempdir() do root
        previous=joinpath(root,"previous")
        resumed=joinpath(root,"resumed")
        first_day=run_breeding(previous;days=1,comparison=:growth,checkpoint=true)
        @test first_day.complete && isfile(joinpath(previous,"state.jls"))
        @test !isdir(joinpath(previous,"checkpoints"))
        @test_throws ErrorException run_breeding(resumed;days=2,resume=previous,comparison=:seasonal_growth)
        @test_throws ArgumentError run_breeding(resumed;days=181,resume_day=180)
        @test_throws ArgumentError run_breeding(resumed;days=181,resume=previous,resume_day=179)
        @test_throws ArgumentError run_breeding(resumed;days=180,resume=previous,resume_day=180)
        @test_throws ErrorException run_breeding(resumed;days=181,resume=previous,resume_day=180,comparison=:growth)
        @test !isfile(joinpath(resumed,"days.jsonl"))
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
        # A state-only handoff need not transfer any of the earlier log files.
        handoff=mkpath(joinpath(root,"only-state"))
        cp(joinpath(previous,"state.jls"),joinpath(handoff,"state.jls"))
        segment=joinpath(root,"segment")
        part=run_breeding(segment;days=2,comparison=:growth,checkpoint=true,
                          resume=handoff,copy_history=false)
        @test part.observations_from_day==2 && part.from_day==1 && part.complete
        @test countlines(joinpath(segment,"days.jsonl"))==1
        @test JSON3.read(only(readlines(joinpath(segment,"days.jsonl")))).energy==JSON3.read(rows[2]).energy
        lengths=Dict(deserialize(joinpath(handoff,"state.jls")).lengths)
        for name in ("family.bin","events.jsonl")
            prefix=lengths[name]
            @test prefix+filesize(joinpath(segment,name))==filesize(joinpath(resumed,name))
            @test read(joinpath(resumed,name))[prefix+1:end]==read(joinpath(segment,name))
        end
        part_state=deserialize(joinpath(segment,"state.jls")).run
        @test part_state.trial.island_run.herd.rng==saved.trial.island_run.herd.rng
        @test part_state.rng==saved.rng && part_state.calendar_rng==saved.calendar_rng
        @test island_stag_balance(saved)==island_stag_balance(direct)
        save_breeding(resumed,saved,4,:family,:growth,true)
        @test !isfile(joinpath(resumed,"state.tmp"))
        seasonal=joinpath(root,"seasonal")
        seasonal_branch=joinpath(root,"seasonal-branch")
        run_breeding(seasonal;days=1,comparison=:seasonal_growth,checkpoint=true)
        @test_throws ErrorException run_breeding(seasonal_branch;days=2,resume=seasonal,comparison=:growth)
        run_breeding(seasonal_branch;days=2,resume=seasonal,comparison=:seasonal_growth)
        @test all(!JSON3.read(line).stag_drive_active for line in eachline(joinpath(seasonal_branch,"days.jsonl")))
    end
end

# Opt in to the full timeline. The year-end save must leave day 180 intact,
# and the final partial half-year must only replace the latest state.
if "--half-year" in ARGS
    @testset "Resume from day 180 after a later year-end and final save" begin
        mktempdir() do root
            original=joinpath(root,"original")
            branch=joinpath(root,"branch")
            run_breeding(original;days=361,comparison=:growth,checkpoint=true)
            @test sort(readdir(joinpath(original,"checkpoints")))==["day-000180.jls","day-000360.jls"]
            resumed=run_breeding(branch;days=361,comparison=:growth,checkpoint=true,
                                 resume=original,resume_day=180)
            @test resumed.complete && resumed.from_day==180 && resumed.days==361
            @test deserialize(breeding_archive(original,180)).run.elapsed==180
            @test deserialize(breeding_archive(original,360)).run.elapsed==360
            @test deserialize(breeding_archive(branch,360)).run.elapsed==360
            for name in ("family.bin","events.jsonl")
                @test read(joinpath(original,name))==read(joinpath(branch,name))
            end
            function comparable(dir)
                [Dict(k=>v for (k,v) in pairs(JSON3.read(line)) if k != :seconds)
                 for line in eachline(joinpath(dir,"days.jsonl"))]
            end
            @test isequal(comparable(original),comparable(branch))
            left=deserialize(joinpath(original,"state.jls")).run
            right=deserialize(joinpath(branch,"state.jls")).run
            @test left.elapsed==right.elapsed==361
            @test left.trial.island_run.herd.rng==right.trial.island_run.herd.rng
            @test left.rng==right.rng && left.calendar_rng==right.calendar_rng
            @test island_stag_balance(left)==island_stag_balance(right)
        end
    end
end
