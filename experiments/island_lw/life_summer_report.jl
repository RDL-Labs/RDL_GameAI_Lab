# Offline audit of the complete daily series. The checkpoint is saved AFTER
# these records. An audit never marks the process or its save as successful.
include("life_summer.jl")

function summer_report(dir)
    readrow(file)=JSON3.read(read(joinpath(dir,file),String))
    header=readrow("started.json")
    input=readrow("input.json")
    land=input.scene.landscape
    @test header.firstday==land.first_day && Tuple(header.actors)==LW.IDS
    anchor=Int.(Tuple(land.origin).+Tuple(input.scene.home))
    @test anchor==Tuple(get(header,:anchor,SUMMER_CAMPS.east))
    lastday=header.firstday+header.days-1
    rows=[readrow("day-$day.json") for day in header.firstday:lastday]
    kind=LW.RDLBody.FRUIT_FOOD
    sites=Dict(c.tree=>c.fruit_site for c in land.tree_crops if c.fruit_site>0)
    @test sort(collect(values(sites)))==findall(f->f.food_kind==kind,input.scene.food)
    opening=Dict(cell=>input.scene.food[j].stock for (cell,j) in sites)
    stock=copy(opening)
    grown=Dict(cell=>0 for cell in keys(sites))
    harvest=Dict(a=>0 for a in LW.IDS)
    beds=Dict{Int,Int}(LW.island_cell_from_district(land,(f.x,f.z))=>j
        for (j,f) in pairs(input.scene.food) if f.food_kind==LW.RDLBody.RAW_SHELLFISH)
    bed_stock=Dict{Int,Int}(cell=>input.scene.food[j].stock for (cell,j) in beds)
    shell_opening=sum(values(bed_stock))
    shell_grown=0
    shell_harvest=copy(harvest)
    arrivals=copy(harvest)
    outstanding=Dict{Tuple{Int,String,Int},Int}()
    daily=NamedTuple[]
    for (index,row) in pairs(rows)
        day=header.firstday+index-1
        @test row.day==day && row.local_food.fruit_lost==0
        @test row.local_food.remaining==row.local_food.opening-row.local_food.unavailable-row.local_food.picked
        new_fruit=0
        new_shellfish=0
        if day>header.firstday
            for (cell,j) in sites
                schedule=land.production[j]
                gain=min(LW.ISLAND_DISTRICT.fruit_stock-stock[cell],schedule[mod1(day,length(schedule))])
                stock[cell]+=gain
                grown[cell]+=gain
                new_fruit+=gain
            end
            for (cell,j) in beds
                schedule=land.production[j]
                gain=min(LW.ISLAND_DISTRICT.shellfish_stock-bed_stock[cell],schedule[mod1(day,length(schedule))])
                bed_stock[cell]+=gain
                new_shellfish+=gain
            end
            shell_grown+=new_shellfish
        end
        for a in LW.IDS
            person=row.people[a]
            @test sum(values(person.actions))==DAY
            @test person.picked==length(person.pickups)
            n=0
            shells=0
            for r in person.pickups
                @test (r.food_kind==kind)==haskey(sites,r.cell)
                @test (r.food_kind==LW.RDLBody.RAW_SHELLFISH)==haskey(beds,r.cell)
                if r.food_kind==LW.RDLBody.RAW_SHELLFISH
                    bed_stock[r.cell]-=1
                    @test bed_stock[r.cell]>=0
                    shells+=1
                end
                r.food_kind==kind || continue
                stock[r.cell]-=1
                @test stock[r.cell]>=0
                key=(day,a,r.cell)
                outstanding[key]=get(outstanding,key,0)+1
                n+=1
            end
            @test n==row.fruit_by_actor[a]
            harvest[a]+=n
            if !isempty(beds) || haskey(row,:shellfish_by_actor)
                @test shells==row.shellfish_by_actor[a]
            end
            shell_harvest[a]+=shells
        end
        for r in row.fruit_arrivals
            key=(r.source.day,r.source.actor,r.source.cell)
            @test r.day==day && get(outstanding,key,0)>0
            outstanding[key]-=1
            arrivals[r.actor]+=1
        end
        @test sum(values(stock))==row.fruit_stock
        @test sum(values(harvest))==row.local_food.fruit_picked
        @test sum(values(bed_stock))==get(row,:shellfish_stock,0)
        @test sum(values(shell_harvest))==get(row.local_food,:shellfish_picked,0)
        push!(daily,(;day,new_fruit,picked=sum(values(row.fruit_by_actor)),
            by_actor=[row.fruit_by_actor[a] for a in LW.IDS],returned=length(row.fruit_arrivals),
            new_shellfish,shellfish_stock=sum(values(bed_stock)),
            shellfish_picked=haskey(row,:shellfish_by_actor) ? sum(values(row.shellfish_by_actor)) : 0,
            remaining=row.fruit_stock,elapsed_s=round(row.elapsed_s;digits=3)))
    end
    @test sum(values(harvest))+sum(values(stock))==sum(values(opening))+sum(values(grown))
    @test sum(values(shell_harvest))+sum(values(bed_stock))==shell_opening+shell_grown
    @test sum(row.people[a].picked for row in rows for a in LW.IDS)==last(rows).local_food.picked
    people=map(LW.IDS) do actor
        person=last(rows).people[actor]
        (;actor,first_incapacitated_at_day_end=findfirst(r->r.people[actor].body.incapacitated,rows),
            alive=person.body.alive,incapacitated=person.body.incapacitated,
            person.bag,person.store,end_distance=round(person.end_distance;digits=2))
    end
    trees=map(sort(collect(keys(sites)))) do cell
        tree=input.scene.food[sites[cell]]
        radius=hypot(((tree.x,tree.z).-LW.ISLAND_DISTRICT.local_home)...)
        (;cell,radius=round(radius;digits=2),opening=opening[cell],grown=grown[cell],
            picked=opening[cell]+grown[cell]-stock[cell],remaining=stock[cell])
    end
    (;seed=input.config.seed,actors=LW.IDS,anchor,firstday=header.firstday,lastday,source_sha=header.source_sha,
        input_sha=bytes2hex(open(sha256,joinpath(dir,"input.json"))),
        completed_file=isfile(joinpath(dir,"completed.json")),
        checkpoint_file=isfile(joinpath(dir,"joined-$lastday.jls")),
        elapsed_s=sum(r.elapsed_s for r in rows),local_food=last(rows).local_food,
        shellfish=(beds=length(beds),opening=shell_opening,grown=shell_grown,
            harvest=shell_harvest,remaining=sum(values(bed_stock))),
        opening=sum(values(opening)),grown=sum(values(grown)),harvest,arrivals,people,trees,daily)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_summer_report.jl OUTPUT_DIR NEW_REPORT_JSON")
    let report
        @testset "Summer fruit receipts, home arrivals, tree and shellfish balances" begin
            report=summer_report(ARGS[1])
        end
        life_write(ARGS[2],report)
    end
end
