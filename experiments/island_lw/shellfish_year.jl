# One year of bed supply only. The cells are from the integrated east coast
# (1748,86), island seed 20261216, entry day 496. No private archive needed.
using Test, JSON3, Random
isdefined(@__MODULE__,:LW) || include("../../src/lw/LW.jl")

const COAST_CELLS = [2115462,2125705,2189133,2195281,2197334,2203495,2203500,2205553,
                     2207614,2209654,2213763,2215803,2221951,2228100,2230153]
const BED_KIND = LW.RDLBody.RAW_SHELLFISH
const BED_YEAR = LW.LWGrazing.DeerHerd.ISLAND_YEAR.days

function former_calendar(cell)
    phase=rand(Xoshiro(cell),0:3)
    Int[iszero(mod(day+phase,4)) for day in 1:BED_YEAR]
end

function check_coast(path)
    scene=JSON3.read(read(path)).scene
    beds=findall(f->f.food_kind==BED_KIND,scene.food)
    cells=[LW.island_cell_from_district(scene.landscape,(scene.food[i].x,scene.food[i].z)) for i in beds]
    @test cells==COAST_CELLS
    @test all(i->scene.food[i].stock==LW.ISLAND_DISTRICT.shellfish_stock,beds)
    @test scene.landscape.production[beds]==former_calendar.(cells)
end

# 暫定固定（局所試験だけ、通常LWでは無効）。人の移動や食欲を除くため、
# 決めた間隔で各地点から最大1食を集計用の受け皿へ移す。通常生活では採取判断・
# 競合・持ち物に置換する。受け皿は収支検査専用で、保存や消費の予測には使わない。
function bed_year(production,interval)
    n=length(production)
    capacity=LW.ISLAND_DISTRICT.shellfish_stock
    stock=fill(interval==1 ? 0 : capacity,n)
    w=LW.world(false)
    stores=Dict(a=>0 for a in LW.IDS)
    food=fill((food_kind=BED_KIND,),n)
    foods=LW.food_resources((typed_food=true,),w,food,stock,0,stores)
    state=Dict{Symbol,Any}(:stock=>stock,:foods=>foods,:replenished=>0)
    prior=(sites=n,opening=sum(stock),remaining=sum(stock),picked=0,unavailable=0)
    rows=NamedTuple[]
    for day in 1:BED_YEAR
        planned=sum(s[day] for s in production)
        dawn=LW.island_life_dawn!(state,prior,[],Bool[];land=(;production),day)
        picked=0
        if interval>0 && iszero(mod(day,interval))
            for j in eachindex(stock)
                stock[j]>0 || continue
                stock[j]-=1
                picked+=1
            end
        end
        foods.shared[BED_KIND]+=picked
        prior=merge(prior,(opening=dawn.opening,remaining=sum(stock),picked=prior.picked+picked))
        @assert 0<=dawn.gained<=planned && dawn.lost==0 && all(in(0:capacity),stock)
        @assert prior.opening==prior.remaining+prior.picked
        LW.food_audit!(foods,w,stock,prior.picked,stores)
        push!(rows,(;day,planned,grown=dawn.gained,blocked=planned-dawn.gained,picked,left=sum(stock)))
    end
    function totals(days)
        (;planned=sum(r.planned for r in days),grown=sum(r.grown for r in days),
            blocked=sum(r.blocked for r in days),picked=sum(r.picked for r in days),left=last(days).left)
    end
    quarter=BED_YEAR÷4
    seasons=[totals(rows[i+1:i+quarter]) for i in 0:quarter:BED_YEAR-1]
    (;interval,seasons,year=totals(rows),rows)
end

function shellfish_study(output=nothing,archive=nothing)
    println("局所試験限定　東海岸15地点・1〜360日・人と鹿の行動なし")
    println("空から毎日1食ずつ、満量から4日ごとに1食ずつ、満量で採取なし。各朝の回復後に集計")
    println("旧4日周期と新しい四季倍率（春夏秋冬） ",LW.ISLAND_DISTRICT.shellfish_rate_tenths ./ 10)
    flush(stdout)
    old=former_calendar.(COAST_CELLS)
    seasonal=LW.shellfish_calendar.(COAST_CELLS)
    results=[(;model,bed_year(tables,interval)...) for (model,tables) in
        (("constant",old),("seasonal",seasonal)) for interval in (1,4,0)]
    @testset "One year, same coastal beds" begin
        isnothing(archive) || check_coast(archive)
        @test results[1].year.grown==90*length(COAST_CELLS)
        for run in results
            if run.interval==1
                @test run.year.grown==run.year.picked==run.year.planned
            elseif run.interval==0
                @test all(r->r.left==45 && r.grown==0,run.rows)
            end
        end
        seasonal_year=results[4]
        spring,summer,autumn,winter=seasonal_year.seasons
        @test spring.grown>summer.grown>autumn.grown>winter.grown>0
        @test 69*15<=seasonal_year.year.grown<=70*15
    end
    for run in results
        println(run.model," interval=",run.interval," ",run.year)
        println("    seasons ",run.seasons)
    end
    if !isnothing(output)
        open(output,"w") do io
            JSON3.write(io,(cells=COAST_CELLS,results=results))
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    shellfish_study(ARGS...)
end
