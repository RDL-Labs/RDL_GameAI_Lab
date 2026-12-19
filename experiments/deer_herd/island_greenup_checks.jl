using Test, Serialization
include("island_greenup.jl")

@testset "Snow stores precipitation, hides grass, and returns meltwater" begin
    previous=Deer.MeadowCell(0.,20.,1.,2.,1.)
    water=Deer.ISLAND_WATER
    cold=Deer.meadow_weather(-8.,water.snow_cover_mm,1.,false,previous)
    @test cold.snow==water.snow_cover_mm && cold.cover==1
    @test cold.soil==previous.soil && cold.evap==0
    buried=Deer.MeadowCell(cold.snow,cold.soil,1.,2.,1.)
    @test Deer.biomass(buried)==Deer.biomass(previous)
    @test Deer.available_grass(buried).young≈1-Deer.ISLAND_YEAR.snow_loss
    @test Deer.meadow_growth(previous,6.,cold).growth==0
    for temp in (-10.,-2.,0.,2.,10.,25.), rain in (0.,3.,90.), bank in (false,true)
        weather=Deer.meadow_weather(temp,rain,.6,bank,buried)
        @test 0<=weather.soil<=water.soil_limit && weather.snow>=0
        @test Deer.water_store(buried)+rain≈weather.soil+weather.snow+weather.runoff+weather.evap
        update=Deer.meadow_growth(buried,6.,weather)
        @test Deer.biomass(buried)+update.growth≈Deer.biomass(update.cell)+update.decayed
    end
    thaw=Deer.meadow_weather(18.,0.,1.,false,buried)
    @test thaw.snow==0 && thaw.soil>buried.soil
    @test Deer.meadow_weather(18.,0.,1.,true,buried).soil>thaw.soil
end

@testset "Young, mature and dry biomass advance at most one step per day" begin
    empty_soil=Deer.MeadowCell(0.,60.,0.,0.,0.)
    sunny=Deer.meadow_weather(18.,0.,1.,false,empty_soil)
    dark=Deer.meadow_weather(18.,0.,0.,false,empty_soil)
    @test Deer.meadow_growth(empty_soil,6.,dark).growth==0
    parched=Deer.MeadowCell(0.,0.,0.,0.,0.)
    @test Deer.meadow_growth(parched,6.,Deer.meadow_weather(18.,0.,1.,false,parched)).growth==0
    first_day=Deer.meadow_growth(empty_soil,6.,sunny).cell
    @test first_day.young>0 && first_day.mature==first_day.dry==0
    second_day=Deer.meadow_growth(first_day,6.,sunny).cell
    @test second_day.mature>0 && second_day.dry==0
    third_day=Deer.meadow_growth(second_day,6.,sunny)
    @test third_day.cell.dry>0 && third_day.decayed==0
    @test Deer.meadow_growth(third_day.cell,6.,sunny).decayed>0
    @test Deer.meadow_growth(empty_soil,0.,sunny).growth==0
end

@testset "Year boundary, terrain exclusions, deterministic restore and passive census" begin
    pasture=Deer.island_vegetation(side=512,first_day=Deer.ISLAND_YEAR.days)
    Deer.advance_vegetation!(pasture)
    buffer=IOBuffer()
    serialize(buffer,pasture)
    restored=deserialize(seekstart(buffer))
    grid=census_grid(restored)
    raw=IOBuffer()
    totals=daily_census!(restored,grid,raw)
    Deer.advance_vegetation!(pasture)
    @test pasture.day==restored.day==361
    @test pasture.rng==restored.rng && pasture.cells==restored.cells
    @test totals[1].cells==sum(grid.area)
    @test totals[1].young≈sum(c->c.young,pasture.cells)
    @test length(take!(raw))==grid.side^2
    @test all(eachindex(pasture.cells)) do k
        surface=pasture.map.surface[k]
        cell=pasture.cells[k]
        surface in (H.OCEAN,H.WATER) && return Deer.water_store(cell)==Deer.biomass(cell)==0
        0<=Deer.biomass(cell)<=pasture.capacity[k]
    end
end
