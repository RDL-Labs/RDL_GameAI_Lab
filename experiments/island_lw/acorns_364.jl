# Trusted six-zone checkpoint. At second 8146, deer 14 was already feeding
# here in the deer-only replay. The two human requests are test inputs only.
include("four_actors.jl")
include("window_391.jl")

const PICKUP_SECOND=8146
const PICKUP_POSITIONS=((-23.,19.),(-22.35,19.),(-5.,6.),(0.,1.))

function competition_replay(source)
    println("Day 360 -> 363 deer only, day 364 four stationary people, A+B request one each at ",
        PICKUP_SECOND," s. Natural deer plans, plant digestion, snow, acorn ageing, no local restock.")
    flush(stdout)
    input_sha=bytes2hex(open(sha256,source))
    saved=deserialize(source)
    @test saved.run.elapsed==360 && saved.layout==:zones && saved.whole_herd && saved.version==VERSION
    (;run,model,acorn_decay,place_checks,whole_herd)=saved
    options=(;ecology=Deer,acorn_decay,place_checks,whole_herd)
    for day in 361:363
        LW.island_day!(run,model;day,options...)
    end
    island=run.trial.island_run
    herd=island.herd
    ground=model.forage.ground
    window=LW.island_observation_window(island,model.forage)
    camp=LW.island_encounter_camp(window,PICKUP_POSITIONS)
    gathering=LW.island_gathering(camp,ground)
    k=LW.island_cell_from_district(camp.land,PICKUP_POSITIONS[1])
    @test LW.island_cell_from_district(camp.land,PICKUP_POSITIONS[2])==k
    acorns=ground.acorns
    samples=NamedTuple[]
    function observe(stamp)
        sec=stamp.local_us÷1_000_000
        sec in (PICKUP_SECOND,PICKUP_SECOND+1) || return
        @assert herd.animals.current_cell[14]==k && herd.alive[14]
        push!(samples,(;sec,point=Deer.position(herd.animals,14),stock=acorns.patches[k].remaining,
            grass=ground.world.grass[k],deer14=acorns.intake[14].consumed,
            snow=ground.vegetation.cells[k].snow,human=sum(values(camp.people.inventory))))
    end
    request_pickups(stamp)=stamp.local_us==PICKUP_SECOND*1_000_000 ? ("npc_a","npc_b") : ()
    report=LW.island_day!(run,model;day=364,options...,joined_day=364,observe,gathering,request_pickups)
    before,after=samples
    winner=only(r.actor for r in gathering.receipts if r.status=="picked_up")
    @test only(gathering.foods.inventory[winner])==LW.RDLBody.RAW_ACORN
    @test report.acorns.picked==after.human==1 && before.human==0
    @test sum(a->LW.island_pickup_result(gathering,363DAY+PICKUP_SECOND,a).received,
        ("npc_a","npc_b"))==1
    @test length(gathering.receipts)==2 && all(r->r.cell==k && r.deer_request>0,gathering.receipts)
    deer_taken=after.deer14-before.deer14
    @test after.grass<before.grass && deer_taken>0
    @test before.stock≈after.stock+deer_taken+report.acorns.picked
    @test deer_taken≈first(gathering.receipts).deer_request
    @test length(gathering.cargo[winner])==1
    @test after.stock>=0 && sum(f->sum(f.quantity),acorn_decay.falls)≈report.acorns.remaining
    @test input_sha==bytes2hex(open(sha256,source))
    (;input_sha,day=report.day,seconds=DAY,cell=k,positions=PICKUP_POSITIONS,
        before,after,deer_taken,winner,gathering.receipts,report.acorns,report.alive)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("acorns_364.jl DAY_360_JLS NEW_OUTPUT")
    ispath(ARGS[2]) && error("choose a fresh output directory")
    result=Ref{NamedTuple}()
    @testset "Shared island acorns on day 364" begin
        result[]=competition_replay(ARGS[1])
    end
    mkpath(ARGS[2])
    open(joinpath(ARGS[2],"comparison.json"),"w") do io
        JSON3.pretty(io,result[])
    end
    println(JSON3.write(result[]))
end
