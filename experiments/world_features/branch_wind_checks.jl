using Test, Serialization, JSON3
include("../../src/lw/LW.jl")
const L=LW
@testset "Wind in the shared rod landscape" begin
    input=JSON3.read(read(joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json")))
    trees=L.scene_tree_resources(input.scene,input.config.seed)
    weather=L.BranchWeather(trees)
    ids=sort(collect(keys(trees.trees)))
    branches=[p for id in ids for p in L.tree_parts(trees,id,:branch,1)]
    affected=first(filter(p->L.branch_exposure(p)==:exposed,branches))
    @test_throws ArgumentError L.branch_wind!(weather,affected,:unknown,1)
    @test_throws ArgumentError L.branch_wind!(weather,first(L.tree_parts(trees,first(ids),:root,1)),:storm,1)
    @test L.branch_wind!(weather,affected,:breeze,1)==:slight
    @test L.branch_wind!(weather,affected,:gust,1)==:deep
    @test L.branch_wind!(weather,affected,:breeze,1)==:slight
    @test L.branch_wind!(weather,affected,:calm,1)==:returned
    @test isempty(weather.bent) && isempty(trees.ready)
    for wind in (:breeze,:gust,:storm)
        results=[L.branch_wind!(weather,p,wind,1) for p in branches]
        println(wind," ",[(k,count(==(k),results)) for k in (:slight,:deep,:fallen)])
        @test length(weather.bent)+length(weather.fallen)==length(branches)
        wind==:storm || @test isempty(weather.fallen)
    end
    @test affected in weather.fallen
    @test !L.take_tree_piece!(trees,affected,1)
    @test L.branch_wind!(weather,affected,:storm,1)==:unavailable
    io=IOBuffer()
    serialize(io,weather)
    saved=deserialize(seekstart(io))
    @test saved.bent==weather.bent && saved.fallen==weather.fallen
    @test L.pick_fallen_branch!(saved,affected)==affected
    @test isnothing(L.pick_fallen_branch!(saved,affected))
    @test all(L.branch_wind!(saved,p,:calm,2)==:returned for p in collect(keys(saved.bent)))
    @test isempty(saved.bent)
    total(day)=sum(length(L.tree_parts(saved.trees,id,:branch,day)) for id in ids)
    @test total(60)+length(saved.fallen)+1==length(branches)
    @test total(61)==length(branches)
    @test L.branch_wind!(saved,affected,:storm,61)==:unavailable
end
