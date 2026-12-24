# Offline audit of the coastal berry experiment, using trusted local saves.
# A harvested shell lasts to day close, whether raw or roasted. Count losses
# on the expiry day, separately from later observation and disposal.
include("life_berries.jl")

function shellfish_period(rows)
    picked=sum(r->r.picked,rows)
    eaten=sum(r->r.eaten,rows)
    spoiled=sum(r->r.expired_raw+r.expired_cooked,rows)
    people=Dict{String,NamedTuple}()
    for a in LW.IDS
        personal=[r.people[a] for r in rows]
        amounts=[r.picked for r in personal]
        losses=all(r->r.spoiled!==nothing,personal) ? sum(r->r.spoiled,personal) : nothing
        people[a]=(;picked=sum(amounts),eaten=sum(r->r.meals,personal),spoiled=losses,
            gathering_days=count(>(0),amounts),peak=maximum(amounts),
            loss_days=losses===nothing ? nothing : count(r->r.spoiled>0,personal),
            incapacitated=last(personal).incapacitated,retention=last(personal).retention)
    end
    (;firstday=first(rows).day,lastday=last(rows).day,picked,eaten,spoiled,
      spoiled_share=picked==0 ? nothing : spoiled/picked,people,
      opening=first(rows).opening,restocked=sum(r->r.replenished,rows)-first(rows).replenished,
      remaining=last(rows).remaining,seconds=sum(r->r.elapsed_s,rows))
end

function shellfish_report(dir)
    readrow(name)=JSON3.read(read(joinpath(dir,name),String))
    done=readrow("completed.json")
    input=readrow("input.json")
    saved=deserialize(joinpath(dir,"joined-$(done.lastday).jls"))
    @assert saved.input_sha==done.source_sha && saved.scene_sha==done.input_sha==bytes2hex(open(sha256,joinpath(dir,"input.json")))
    @assert LW.island_life_check_resume(saved,input,Deer)==done.days==done.lastday-done.firstday+1
    raw,cooked=LW.RDLBody.RAW_SHELLFISH,LW.RDLBody.COOKED_SHELLFISH
    history=saved.state[:daily]
    # Older runs lack a pre-expiry observer. Only infer individual losses
    # from pickups minus meals for this private-store, no-exchange setup
    # if there was no shellfish transfer between people.
    transfers=count(values(saved.state[:w].receipts)) do (_,receipt)
        receipt["status"]=="transferred" &&
            (!haskey(receipt,"food_kind") || receipt["food_kind"] in (raw,cooked))
    end
    private_run=input.config.stores=="personal" &&
        !get(input.scene,:item_exchange,get(input.scene,:incidental_items,false))
    # Replay only the observed world's bed stock. This is not a claim that
    # an actor knew the count, saw every bed, or could gather the remainder.
    beds=findall(f->get(f,:shellfish_bed,false),input.scene.food)
    bed_at=Dict(saved.cells[j]=>j for j in beds)
    stock=Dict(j=>input.scene.food[j].stock for j in beds)
    total=0
    daily=map(eachindex(history)) do i
        row=readrow("day-$(done.firstday+i-1).json")
        current=history[i]["food_resources"]
        previous=i==1 ? nothing : history[i-1]["food_resources"]
        increment(key,k)=get(current[key],k,0)-(previous===nothing ? 0 : get(previous[key],k,0))
        expired_raw=increment("expired_by_kind",raw)
        expired_cooked=increment("expired_by_kind",cooked)
        eaten=increment("consumed",cooked)
        @assert increment("processed_inputs",raw)==eaten+expired_cooked
        shell=get(row,:shellfish,nothing)
        observed=shell!==nothing && !isempty(shell.before_expiry)
        if shell!==nothing
            @assert (shell.eaten,shell.expired_raw,shell.expired_cooked)==(eaten,expired_raw,expired_cooked)
        end
        if observed
            @assert sum(shell.before_expiry[a].raw for a in LW.IDS)==expired_raw
            @assert sum(shell.before_expiry[a].cooked for a in LW.IDS)==expired_cooked
        end
        people=Dict{String,NamedTuple}()
        for a in LW.IDS
            picked=count(p->p.food_kind==raw,row.people[a].pickups)
            meals=count(m->m.actor==a && m.kind==cooked && (i-1)*DAY*1_000_000<=m.us<i*DAY*1_000_000,current["meals"])
            spoiled=observed ? shell.before_expiry[a].raw+shell.before_expiry[a].cooked :
                (private_run && transfers==0 ? picked-meals : nothing)
            @assert spoiled===nothing || spoiled>=0
            if observed && private_run && transfers==0
                @assert picked==meals+spoiled
            end
            if shell!==nothing
                @assert meals==shell.people[a].meals
            end
            people[a]=(;picked,meals,spoiled,incapacitated=row.people[a].body.incapacitated,
                learned=shell===nothing ? nothing : shell.people[a].learned,
                retention=shell===nothing ? nothing : shell.people[a].retention)
        end
        picked=sum(p->p.picked,values(people))
        # Detect incomplete capped meal histories or unexpected supply/uses.
        @assert sum(p->p.meals,values(people))==eaten
        @assert picked==eaten+expired_raw+expired_cooked
        if i>1
            for j in beds
                calendar=input.scene.landscape.production[j]
                stock[j]=min(LW.ISLAND_DISTRICT.shellfish_stock,stock[j]+calendar[mod1(row.day,length(calendar))])
            end
        end
        pickups=sort!([(p.sec,a,bed_at[p.cell]) for a in LW.IDS for p in row.people[a].pickups
                       if p.food_kind==raw])
        harvested=unique(last.(pickups))
        available=sum(j->stock[j],harvested;init=0)
        for (_,_,j) in pickups
            @assert stock[j]>0
            stock[j]-=1
        end
        harvested_beds=[(;cell=saved.cells[j],remaining=stock[j]) for j in harvested]
        total+=picked
        @assert total==row.local_food.shellfish_picked
        remaining=current["initial"][raw]+current["added"][raw]-total
        @assert remaining==sum(values(stock))
        (;row.day,picked,eaten,expired_raw,expired_cooked,people,opening=remaining+picked,
          available_at_harvested_beds=available,harvested_beds,
          replenished=increment("added",raw),remaining,row.elapsed_s)
    end
    @assert all(j->stock[j]==saved.state[:stock][j],beds)
    (;done.source_sha,done.input_sha,done.wall_s,done.save_s,transfers,
      overall=shellfish_period(daily),periods=map(shellfish_period,Iterators.partition(daily,10)),daily)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_shellfish_report.jl COMPLETED_DIR NEW_REPORT_JSON")
    life_write(ARGS[2],shellfish_report(ARGS[1]))
end
