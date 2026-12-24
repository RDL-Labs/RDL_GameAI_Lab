# One ordinary continuation of a trusted four-person island save. Use a fresh
# output directory for each policy. The observer never touches choice or RNG.
include("life_berries.jl")

function harvest_stock(foods,actor)
    held=[count(==(k),foods.inventory[actor]) for k in LW.RDLBody.FOOD_KIND_IDS]
    (;held,store=copy(foods.personal[actor]))
end

function harvest_plan_status(mb)
    plan=get(mb,"daily_plan",nothing)
    plan===nothing && return "disabled"
    active=plan["active"]
    active===nothing ? "inactive" : active["closed"] ? "closed" : "open"
end

function harvest_replay(archive,input_file,output,actor="npc_a")
    actor in LW.IDS || error("unknown actor")
    ispath(output) && error("choose a new output directory")
    source_sha=bytes2hex(open(sha256,archive))
    input_sha=bytes2hex(open(sha256,input_file))
    joined=deserialize(archive)
    @assert joined.scene_sha==input_sha
    input=JSON3.read(read(input_file,String))
    @assert input.config.stores=="personal"
    elapsed_days=LW.island_life_check_resume(joined,input,Deer)
    day=joined.island.day+1
    header=(;day,actor,source_sha,input_sha,daily_delivery=get(input.config,:daily_delivery,"off"))
    mkpath(output)
    cp(input_file,joinpath(output,"input.json"))
    life_write(joinpath(output,"started.json"),header)
    println("One continuation from ",archive," ",header)
    flush(stdout)

    state=joined.state
    foods=state[:foods]
    mb=state[:mb_maps][actor]
    trips=joined.trips
    stats=Dict(a=>life_day_metrics() for a in LW.IDS)
    initial=harvest_stock(foods,actor)
    prior_stock=initial
    before_expiry=Dict{String,NamedTuple}()
    raw,cooked=LW.RDLBody.RAW_SHELLFISH,LW.RDLBody.COOKED_SHELLFISH
    pickups,meals,deposits,changes=NamedTuple[],NamedTuple[],NamedTuple[],NamedTuple[]
    decisions,daily,acquisitions,purposes=NamedTuple[],NamedTuple[],NamedTuple[],NamedTuple[]
    started=time_ns()
    function observe_tick(stamp,w,signatures,receipts,activity,cargo)
        life_measure!(stats,trips,stamp,w,signatures,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000
        now=stamp.now_us
        @assert now==elapsed_days*input.clock.day_us+stamp.local_us
        signature=get(signatures,actor,())
        family,action,status=length(signature)>=5 ? (signature[2],signature[3],signature[5]) :
            (nothing,nothing,nothing)
        return_active=state[:purposes][actor]["active"]
        daily_plan=harvest_plan_status(mb)
        purpose=(;family,return_active,daily_plan)
        if isempty(purposes) || last(purposes).purpose!=purpose
            push!(purposes,(;sec,purpose,action,load=sum(prior_stock.held)))
        end
        # Acquisition success can clear the current choice before this hook.
        # The review log retains the selection. Use the receipt for the actual site.
        records=get(get(mb,"acquisition",LW.D()),"records",())
        review=isempty(records) ? nothing : last(records)
        target=review===nothing ? nothing : review["choice"]
        context=(;sec,family,action,status,return_active,daily_plan,target)
        if review!==nothing && review["us"]==now
            push!(acquisitions,(;context...,reason=review["review_reason"],
                candidates=length(review["candidates"]),before=prior_stock))
        end
        # These histories are capped in the simulation. Copy each new row
        # before a later choice can evict or change any nested fields.
        for (key,destination) in (("harvest_intake",decisions),("daily_plan",daily))
            rows=get(get(mb,key,LW.D()),"decisions",())
            for row in Iterators.reverse(rows)
                row["us"]==now || break
                push!(destination,(;context...,before=prior_stock,decision=deepcopy(row)))
            end
        end
        after=harvest_stock(foods,actor)
        if after!=prior_stock
            push!(changes,(;context...,before=prior_stock,after))
        end
        for receipt in receipts
            receipt.actor==actor && receipt.status=="picked_up" || continue
            ref=findfirst(==(receipt.cell),joined.cells)-1
            food_kind=get(receipt,:food_kind,LW.RDLBody.RAW_ACORN)
            push!(pickups,(;context...,ref,food_kind,position=w.positions[actor],receipt,
                before=prior_stock,after))
        end
        if action=="deposit" && status=="performed"
            push!(deposits,(;context...,by_kind=prior_stock.held,after))
        end
        for meal in Iterators.reverse(foods.meals)
            meal.us==now || break
            meal.actor==actor && push!(meals,(;sec,meal...))
        end
        prior_stock=after
        if stamp.closes_day
            for a in LW.IDS
                owned(k)=foods.personal[a][k]+count(==(k),foods.inventory[a])
                before_expiry[a]=(raw=owned(raw),cooked=owned(cooked))
            end
        end
        if (sec+1)%600==0 || stamp.closes_day
            open(joinpath(output,"progress.jsonl"),"a") do io
                println(io,JSON3.write((;day,sec=sec+1,picked=length(pickups),
                    decisions=length(decisions),elapsed_s=(time_ns()-started)/1e9)))
            end
        end
    end
    timed=@timed LW.island_life_continue!(joined,input;ecology=Deer,observe_tick)
    successor=merge(timed.value,(;trips,scene_sha=input_sha))
    @assert successor.island.day==day
    @assert LW.island_life_check_resume(successor,input,Deer)==elapsed_days+1
    row=life_row(successor,stats,trips,joined.local_food,timed.time)
    shellfish=berry_shellfish_day(successor,before_expiry)
    life_write(joinpath(output,"day-$day.json"),(;row...,shellfish,local_food=successor.local_food))
    final_stock=harvest_stock(foods,actor)
    expired=prior_stock.held+prior_stock.store-final_stock.held-final_stock.store
    summary=(;header...,picked=length(pickups),meals=length(meals),deposits=length(deposits),
        shellfish_picked=count(p->p.food_kind==raw,pickups),
        shellfish_meals=count(m->m.kind==cooked,meals),expired_raw=expired[raw],
        expired_cooked=expired[cooked],harvest_decisions=length(decisions),
        daily_decisions=length(daily),acquisition_reviews=length(acquisitions))
    intake_reviews=get(get(mb,"harvest_intake",LW.D()),"reviews",())
    life_write(joinpath(output,"harvest.json"),(;summary,labels=LW.RDLBody.FOOD_KIND_LABELS,intake_reviews,
        initial,pickups,meals,deposits,changes,purposes,decisions,daily,
        before_expiry=prior_stock,final_stock,expired_by_kind=max.(0,expired)))
    life_write(joinpath(output,"acquisitions.json"),acquisitions)
    @assert length(pickups)==stats[actor]["picked"]
    @assert length(deposits)==row.people[actor]["unload_count"]
    @assert summary.shellfish_meals==shellfish.people[actor].meals
    @assert sum(p->p.raw,values(before_expiry))==shellfish.expired_raw
    @assert sum(p->p.cooked,values(before_expiry))==shellfish.expired_cooked
    @assert source_sha==bytes2hex(open(sha256,archive))
    @assert input_sha==bytes2hex(open(sha256,input_file))
    life_write(joinpath(output,"completed.json"),(;summary...,firstday=day,lastday=day,days=1,
        elapsed_s=timed.time))
    println(summary)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (3,4) || error("life_harvest_replay.jl JOINED_JLS INPUT_JSON NEW_OUTPUT [ACTOR]")
    harvest_replay(ARGS...)
end
