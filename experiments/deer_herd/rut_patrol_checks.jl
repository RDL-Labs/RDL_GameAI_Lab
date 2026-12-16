using Test
include("rut_patrol.jl")

@testset "Staggered peaks and passive sampling" begin
    state=patrol_state()
    herd=state.trial.island_run.herd
    a=herd.animals
    rut=state.rut
    cfg=Deer.ISLAND_YEAR
    @test all(herd.alive) && length(herd.alive)==last(STAGS)<=64
    @test all(i->herd.world.walkable[H.cell(herd.world,a.x[i],a.z[i])] &&
        H.clear(herd.world,Deer.position(a,i),Deer.position(a,i),herd.obstacle_grid),eachindex(a.x))
    @test all(state.encounters.does[DOES]) && !any(state.encounters.does[STAGS])
    @test all(==(RUT_YEARS.drive),rut.drives[STAGS])
    @test state.encounters.search_H && state.encounters.fade_expansion
    @test_throws ArgumentError Deer.configured_deer_staggered_rut!(rut,1,Xoshiro(1))
    initial_rng=copy(herd.rng)
    calendar_rng=Xoshiro(PATROL.calendar_seed)
    frames=patrol_frames()
    patrol_frame!(frames,1,herd)
    @test frames[ALIVE_ROW,1]==id_bit(last(STAGS)+1)-1
    @test all(iszero,frames[ALIVE_ROW+1:end,1])
    for year in 0:RUT_YEARS.years-1
        elapsed=year*cfg.days
        order=Deer.configured_deer_staggered_rut!(rut,elapsed,calendar_rng)
        @test sort(order)==DOES
        @test all(isnothing,rut.starts[STAGS])
        @test [1+rut.starts[i]÷DAY-elapsed for i in order]==211:240
        @test herd.rng==initial_rng
        @test all(i->Deer.position(a,i)==(reinterpret(Float64,frames[2i-1,1]),
            reinterpret(Float64,frames[2i,1])),eachindex(a.x))
    end
    # A real close contact, including a dead female and a second male.
    i=first(STAGS)
    a.x[i],a.z[i]=Deer.position(a,1)
    herd.alive[2]=false
    patrol_frame!(frames,2,herd)
    @test frames[ALIVE_ROW+1,2]!=0
    @test frames[ALIVE_ROW+1,2] & id_bit(2)==0
    @test frames[ALIVE_ROW+1,2] < id_bit(first(STAGS))
    @test herd.rng==initial_rng
end
