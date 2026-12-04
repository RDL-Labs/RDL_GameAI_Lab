include("agreed_processing_local.jl")
@testset "asking during agreed processing" begin
    cases=Dict(label=>[agreed_processing_case(seed;wait_benefit=1.,ask,stalled) for seed in 1:32]
        for (label,ask,stalled) in (("silent",false,false),("asking",true,false),("stopped",true,true)))
    @test any(!isempty(r["reports"]) for r in cases["asking"])
    @test all(!r["agreement"]["settled"] for r in cases["stopped"])
    for rows in values(cases),r in rows,row in r["waiting"]
        @test row["choice"]!="ask" || row["H"]>0
    end
    # Repeating an unchanged answer cannot postpone the forecast again.
    a,b=LW.IDS[1:2];s=LW.incidental_item_state(a,2)
    m=LW.peer_work_state!(s)
    m["trial"]=D("peer"=>b,"H"=>.6,"expected_seconds"=>120.)
    @test legacy_local_work_report!(s,b,"soon",1,100_000_000)
    @test !legacy_local_work_report!(s,b,"soon",1,110_000_000)
    @test m["trial"]["phase_start_us"]==100_000_000
    @test m["trial"]["H"]==.6
    write(ARGS[1],JSON3.write(cases))
    for (label,rows) in cases
        println(JSON3.write(D("case"=>label,"fulfilled"=>count(r->r["agreement"]["settled"],rows),"asked"=>count(r->!isempty(r["reports"]),rows),"cancelled"=>count(r->r["agreement"]["status"]=="cancelled",rows))))
    end
end
