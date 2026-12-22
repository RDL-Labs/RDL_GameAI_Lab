# Reconcile three existing runs offline. Keep wall-clock bins separate from
# the number of actors actually exploring, heading home or sleeping.
using JSON3, SHA, Test

function district_history(dirs)
    readjson(dir,name)=JSON3.read(read(joinpath(dir,name*".json"),String),Dict{String,Any})
    headers=map(dir->readjson(dir,"started"),dirs)
    @test map(h->h["days"],headers)==[10,5,10]
    hashes=map(h->pop!(h,"source_sha"),headers)
    @test hashes[1]==hashes[2]!=hashes[3]
    for header in headers
        delete!(header,"days")
    end
    @test allequal(headers) && !headers[1]["deer_enabled"] && headers[1]["firstday"]==496
    inputs=map(dir->bytes2hex(open(sha256,joinpath(dir,"input.json"))),dirs)
    @test allequal(inputs)
    for (i,dir) in pairs(dirs)
        done=readjson(dir,"completed")
        @test done["input_sha"]==inputs[i] && done["source_sha"]==hashes[i]
        @test done["lastday"]==(i==2 ? 500 : 505)
    end
    progress=map(dirs) do dir
        [JSON3.read(line,Dict{String,Any}) for line in eachline(joinpath(dir,"progress.jsonl"))]
    end
    # Pair complete 600 s bins wholly inside the search clock (60..8640).
    ratios=[Float64[],Float64[]]
    daily=map(496:505) do day
        rows=NamedTuple[]
        records=Any[]
        bins=Vector{Float64}[]
        for (i,dir) in pairs(dirs)
            day>500 && i==2 && continue
            label=("island","repeat_island","district")[i]
            row=readjson(dir,"day-$day")
            seconds=pop!(row,"elapsed_s")
            steps=filter(r->r["day"]==day,progress[i])
            bystage=Dict((r["stage"],r["sec"])=>pop!(r,"elapsed_s") for r in steps)
            @test length(bystage)==length(steps)
            push!(records,(;row,steps))
            start(phase)=only(t for ((stage,_),t) in bystage if stage==phase)
            tick(sec)=bystage[("running",sec)]
            @test haskey(bystage,("exploration",60)) && haskey(bystage,("return",8640))
            push!(bins,diff(tick.(600:600:8400)))
            @test all(>(0),last(bins))
            bounds=[0.,start("orientation"),start("exploration"),start("return"),
                start("night"),tick(16800),seconds]
            @test issorted(bounds)
            push!(rows,(;label,seconds,until_orientation=bounds[2],
                first_minute=bounds[3]-bounds[2],exploration=bounds[4]-bounds[3],
                return_phase=bounds[5]-bounds[4],night_to_16800=bounds[6]-bounds[5],
                last_480_and_close=seconds-bounds[6],sec601_1200=tick(1200)-tick(600)))
        end
        @test allequal(records)
        if day>=498
            for i in 1:length(bins)-1
                append!(ratios[i],bins[i]./last(bins))
            end
        end
        (;day,rows)
    end
    first_five=[sum(d.rows[i].seconds for d in daily[1:5]) for i in 1:3]
    # Omit first entry and JIT of the first continuation. Compare like clock
    # intervals only; the first stage includes setup in addition to the world.
    function totals(select_row)
        parts=[select_row(d.rows) for d in daily[3:end]]
        (;label=parts[1].label,(k=>sum(r[k] for r in parts) for k in keys(parts[1]) if k != :label)...)
    end
    function spread(samples)
        ordered=sort(samples)
        n=length(ordered)
        median=(ordered[cld(n,2)]+ordered[fld(n,2)+1])/2
        (;n,minimum=first(ordered),median,maximum=last(ordered))
    end
    @test length.(ratios)==[104,39]
    exploration_ratio=(island_over_district=spread(ratios[1]),repeat_over_district=spread(ratios[2]))
    (;input_sha=first(inputs),hashes,first_five,days498_505=[totals(first),totals(last)],
      exploration_ratio,daily)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_district_timeline.jl ISLAND_DIR ISLAND_FIRST5_DIR DISTRICT_DIR NEW_REPORT")
    ispath(ARGS[4]) && error("choose a new report file")
    let report
        @testset "Summer district calendar comparison" begin
            report=district_history(ARGS[1:3])
        end
        open(io->JSON3.pretty(io,report),ARGS[4],"w")
    end
end
