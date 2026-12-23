# Offline audit. Use only trusted local checkpoints, under the experiment's
# Julia version and four-actor roster. The saved island, not the summed
# district stock, determines the herd's consumption.
include("life_berries.jl")

function berry_report(dir)
    readrow(name)=JSON3.read(read(joinpath(dir,name),String))
    header=readrow("started.json")
    done=readrow("completed.json")
    input=readrow("input.json")
    @assert header.days==done.days==done.lastday-done.firstday+1
    @assert done.source_sha==header.source_sha && done.deer_enabled
    @assert done.input_sha==bytes2hex(open(sha256,joinpath(dir,"input.json")))
    joined=deserialize(joinpath(dir,"joined-$(done.lastday).jls"))
    @assert joined.input_sha==done.source_sha && joined.scene_sha==done.input_sha
    @assert LW.island_life_check_resume(joined,input,Deer)==header.days
    forage=joined.saved.model.forage
    patches=forage.patches
    balance=Deer.berry_balance(patches)
    @assert all(key->balance[key]≈done.balance[key],keys(balance))
    land=input.scene.landscape
    sites=findall(f->get(f,:berry,false),input.scene.food)
    accessible=Set(joined.cells[sites])
    district=Set(k for k in keys(patches) if LW.district_cell(land,
        H.center(Deer.ground_forage(forage).world,k).-Tuple(land.origin))>0)
    @assert issubset(accessible,district)
    @assert all(j->joined.state[:stock][j]==LW.island_portions(patches[joined.cells[j]]),sites)
    rows=[readrow("day-$d.json") for d in done.firstday:done.lastday]
    harvest=Dict(a=>0 for a in LW.IDS)
    by_cell=Dict{Int,Int}()
    daily=map(rows) do row
        berry=row.berries
        @assert berry.balance.ripened≈berry.balance.picked+berry.balance.eaten+
            berry.balance.remaining+berry.balance.lost
        human=0
        for a in LW.IDS
            pickups=filter(p->get(p,:berry,false),row.people[a].pickups)
            receipts=filter(r->r.actor==a && r.status=="picked_up",row.berry_receipts)
            @assert length(pickups)==length(receipts)==row.berry_by_actor[a]
            @assert [p.cell for p in pickups]==[r.cell for r in receipts]
            harvest[a]+=length(pickups)
            human+=length(pickups)
            for p in pickups
                @assert p.cell in accessible
                by_cell[p.cell]=get(by_cell,p.cell,0)+1
            end
        end
        @assert sum(values(harvest))==row.local_food.berry_picked==berry.balance.picked
        (;row.day,human,returned=length(row.berry_arrivals),deer_eaten=berry.deer_eaten,
          deer_at_sites=berry.deer_at_sites,berry.human_stock,berry.same_tick_claims,
          row.deer,row.deer_seconds,row.elapsed_s)
    end
    @assert all(a->harvest[a]==done.berry_by_actor[a],LW.IDS)
    @assert all(k->get(by_cell,k,0)==patches[k].picked,keys(patches))
    @assert sum(r->r.returned,daily)==done.berry_returned
    @assert sum(r->r.deer_eaten,daily)≈balance.eaten≈sum(p->p.consumed,forage.intake)
    @assert sum(r->r.deer_at_sites,daily)≈sum(k->patches[k].eaten,accessible;init=0.)
    shared=sort!([k for k in keys(by_cell) if patches[k].eaten>0])
    @assert shared==done.shared_patches
    deer_by_id=[(;id,p.consumed) for (id,p) in enumerate(forage.intake) if p.consumed>0]
    people=Dict(a=>(picked=harvest[a],alive=last(rows).people[a].body.alive,
        incapacitated=last(rows).people[a].body.incapacitated) for a in LW.IDS)
    (;done.source_sha,done.input_sha,done.anchor,done.firstday,done.lastday,
      done.elapsed_s,done.save_s,done.wall_s,done.local_food,done.berry_returned,
      balance,daily,people,deer_by_id,shared,patches=length(patches),
      deer_sites=count(p->p.eaten>0,values(patches)),human_sites=length(by_cell),
      district_sites=length(district),accessible_sites=length(accessible),
      district_eaten=sum(k->patches[k].eaten,district;init=0.),
      accessible_ripe=sum(k->patches[k].ripened,accessible;init=0.))
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || error("life_berry_report.jl COMPLETED_DIR NEW_REPORT_JSON")
    life_write(ARGS[2],berry_report(ARGS[1]))
end
