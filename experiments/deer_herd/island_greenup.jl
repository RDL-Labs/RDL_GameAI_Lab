# Daily census on the same seasonal island. No animal decisions or grazing.
include("fixture.jl")

const VEGETATION_TRIAL=(warmup=Deer.ISLAND_YEAR.days÷2,days=Deer.ISLAND_YEAR.days,
    # Downsample only for display. The counters below use all land cells.
    block=4,display_limit=2.,levels=UInt8(253),water=UInt8(254),ocean=UInt8(255))
const VEGETATION_REGIONS=(:island,Deer.ISLAND_ZONES...)

Base.@kwdef mutable struct DailyPasture
    cells::Int=0
    temperature::Float64=0.
    precipitation::Float64=0.
    light::Float64=0.
    snow::Float64=0.
    soil::Float64=0.
    runoff::Float64=0.
    evap::Float64=0.
    growth::Float64=0.
    decayed::Float64=0.
    young::Float64=0.
    mature::Float64=0.
    dry::Float64=0.
    exposed::Float64=0.
end

function census_grid(pasture)
    cfg=VEGETATION_TRIAL
    n=pasture.map.n
    side=div(n,cfg.block)
    @assert side*cfg.block==n
    # Linear raster order is west to east, north to south.
    raster=zeros(Int32,n*n)
    area=zeros(Int,side^2)
    pixels=fill(cfg.ocean,side^2)
    for k in eachindex(raster)
        col=div(mod(k-1,n),cfg.block)
        row=div(n-cld(k,n),cfg.block)
        px=row*side+col+1
        raster[k]=px
        if pasture.map.surface[k]==H.WATER
            pixels[px]=cfg.water
        elseif pasture.map.surface[k]!=H.OCEAN
            area[px]+=1
        end
    end
    @assert sum(area)==length(pasture.land)
    (;side,raster,area,pixels,amount=zeros(side^2))
end

vegetation_day!(pasture,grid;observe=nothing)=Deer.advance_vegetation!(pasture;observe)

function daily_census!(pasture,grid,stream;step! = vegetation_day!)
    cfg=VEGETATION_TRIAL
    regions=[DailyPasture() for _ in Deer.ISLAND_ZONES]
    fill!(grid.amount,0.)
    function observe(k,weather,update)
        cell=update.cell
        @assert min(cell.soil,cell.snow,cell.young,cell.mature,cell.dry)>=0
        @assert cell.soil<=Deer.ISLAND_WATER.soil_limit
        @assert Deer.biomass(cell)<=pasture.capacity[k]+1e-10
        region=regions[pasture.map.zone[k]]
        region.cells+=1
        region.temperature+=weather.temperature
        region.precipitation+=weather.precipitation
        region.light+=weather.light
        region.snow+=cell.snow
        region.soil+=cell.soil
        region.runoff+=weather.runoff
        region.evap+=weather.evap
        region.growth+=update.growth
        region.decayed+=update.decayed
        region.young+=cell.young
        region.mature+=cell.mature
        region.dry+=cell.dry
        amount=Deer.available_grass(cell).young
        region.exposed+=amount
        grid.amount[grid.raster[k]]+=amount
        nothing
    end
    step!(pasture,grid;observe)
    for px in eachindex(grid.pixels)
        area=grid.area[px]
        area>0 || continue
        level=min(1.,grid.amount[px]/area/cfg.display_limit)
        grid.pixels[px]=round(UInt8,cfg.levels*level)
    end
    write(stream,grid.pixels)
    total=DailyPasture((sum(r->getfield(r,f),regions) for f in fieldnames(DailyPasture))...)
    @assert total.cells==length(pasture.land)
    @assert sum(grid.amount)≈total.exposed
    [total;regions]
end

function pasture_stock(pasture)
    grass=sum(k->Deer.biomass(pasture.cells[k]),pasture.land)
    water=sum(k->Deer.water_store(pasture.cells[k]),pasture.land)
    (;grass,water)
end

function run_vegetation(out;side=Deer.ISLAND_TERRAIN.side,moving_clouds=false,
                        step! = vegetation_day!,metadata=(;))
    cfg=VEGETATION_TRIAL
    mkpath(out)
    println((;side,terrain_seed=Deer.ISLAND_TERRAIN.seed,weather_seed=Deer.ISLAND_WATER.seed,
        deer=0,trial=cfg,moving_clouds,metadata))
    pasture=Deer.island_vegetation(;side,first_day=1-cfg.warmup,moving_clouds)
    grid=census_grid(pasture)
    for _ in 1:cfg.warmup
        step!(pasture,grid)
    end
    @assert pasture.day==0
    initial=pasture_stock(pasture)
    println("Winter initialization complete. Land cells = ",length(pasture.land))
    history=Vector{DailyPasture}[]
    open(joinpath(out,"young.u8"),"w") do stream
        for day in 1:cfg.days
            regions=daily_census!(pasture,grid,stream;step!)
            @assert pasture.day==day
            push!(history,regions)
            if iszero(day%30)
                println("Day ",day,"    available young grass / land cell = ",
                    round(regions[1].exposed/regions[1].cells;digits=4))
            end
        end
    end
    vegetation_report(out,pasture,grid,initial,history,metadata)
end

function vegetation_report(out,pasture,grid,initial,history,metadata)
    cfg=VEGETATION_TRIAL
    side=pasture.map.n*Deer.ISLAND_TERRAIN.cell
    @assert length(history)==cfg.days
    @assert filesize(joinpath(out,"young.u8"))==cfg.days*grid.side^2
    final=pasture_stock(pasture)
    growth=sum(row->row[1].growth,history)
    decay=sum(row->row[1].decayed,history)
    rain_snow=sum(row->row[1].precipitation,history)
    evap=sum(row->row[1].evap,history)
    runoff=sum(row->row[1].runoff,history)
    @assert initial.grass+growth≈final.grass+decay
    @assert initial.water+rain_snow≈final.water+evap+runoff
    balance=(;initial,final,growth,decay,rain_snow,evap,runoff)
    fields=Base.tail(fieldnames(DailyPasture))
    open(joinpath(out,"daily.csv"),"w") do io
        println(io,"day,region,cells,",join(fields,","))
        for (day,region_rows) in pairs(history), (j,region) in pairs(region_rows)
            @assert region.cells>0
            print(io,day,",",VEGETATION_REGIONS[j],",",region.cells)
            for f in fields
                print(io,",",round(getfield(region,f)/region.cells;digits=6))
            end
            println(io)
        end
    end
    peaks=map(eachindex(VEGETATION_REGIONS)) do j
        daily=[regions[j].exposed/regions[j].cells for regions in history]
        peak,day=findmax(daily)
        spring,first_day=findmax(@view daily[1:cfg.days÷2])
        autumn,second_day=findmax(@view daily[cfg.days÷2+1:end])
        (;region=VEGETATION_REGIONS[j],cells=history[1][j].cells,day,peak,
            first_day,spring,second_day=second_day+cfg.days÷2,autumn,
            midpoints=daily[collect(Deer.ISLAND_YEAR.midpoints)])
    end
    report=(;side,pixels=grid.side,trial=cfg,land=length(pasture.land),terrain_seed=Deer.ISLAND_TERRAIN.seed,
        water=Deer.ISLAND_WATER,grass=Deer.ISLAND_GRASS,deer=0,peaks,balance,metadata...)
    write(joinpath(out,"year.json"),JSON3.write(report))
    foreach(println,peaks)
    println("Grass and water balanced, day ",pasture.day)
    report
end

if abspath(PROGRAM_FILE)==@__FILE__
    @time run_vegetation(only(ARGS))
end
