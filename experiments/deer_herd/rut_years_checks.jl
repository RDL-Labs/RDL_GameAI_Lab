using Test
include("rut_years.jl")

@testset "Calendar rollover updates emission only" begin
    state=island_stag()
    (;trial,rut,encounters)=state
    cfg=RUT_YEARS
    year=Deer.ISLAND_YEAR
    herd=trial.island_run.herd
    @test length(herd.alive)==4 && all(herd.alive)
    @test encounters.search_H && encounters.fade_expansion && encounters.recall
    @test encounters.drives===rut.drives && only(filter(>(0),rut.drives))==cfg.drive
    @test all(i->encounters.does[i],cfg.group) && !encounters.does[cfg.stag]
    @test_throws ArgumentError Deer.configured_deer_island_rut!(rut,cfg.source,1)
    @test_throws ArgumentError Deer.configured_deer_island_rut!(rut,cfg.stag,0)
    monitor=RutObserver()
    row=island_stag_day!(state,monitor)
    @test row.day==1 && row.active==DAY && herd.tick==DAY
    @test row.smell_seconds==0
    @test row.episodes>=row.new_places==row.retained+row.evictions
    @test 0<=row.group_seconds<=DAY && 0<=row.detail_seconds<=DAY
    @test trial.migration.lesson===nothing
    @test island_stag_balance(state).eaten≈sum(row.intake)
    history=encounters.observers[cfg.stag]
    before=copy(history.places)
    rng=copy(herd.rng)
    positions=copy(row.positions)
    for index in 0:cfg.years-1
        day=index*year.days
        Deer.configured_deer_island_rut!(rut,cfg.source,day)
        onset=(day+year.midpoints[3]-1)*DAY
        @test Deer.configured_deer_emission(onset,rut.starts[cfg.source])==1.
        @test all(j->j==cfg.source || Deer.configured_deer_emission(onset,rut.starts[j])==0.,cfg.group)
        @test Deer.configured_deer_emission((day+year.days)*DAY-1,rut.starts[cfg.source])==0.
        @test history.places==before && herd.rng==rng
        @test all(i->Deer.position(herd.animals,i)==positions[i],eachindex(positions))
    end
end
