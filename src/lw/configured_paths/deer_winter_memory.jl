# 暫定固定。河川試験の :winter_banks と :winter_arrival で、各初期群の雌1頭に前冬の
# 採食経験を1件与える。既定の :banks では無効。初期条件は winter_seed.json。
# 将来は越冬した実個体の記憶に置換。誘導・行動の上書き・記憶の再注入なし。
const DEER_BANK_WINTER=(
    season=4, food_days=Deer.ISLAND_YEAR.days÷4,
    # World LW coordinates. Groups may remember the same pasture independently.
    sites=((1155.,-154.),(1587.,122.),(-685.,-420.),(-649.,-396.),(435.,574.),(435.,574.)))

function configured_bank_winter_memory!(run)
    cfg=DEER_BANK_WINTER
    migration=run.trial.migration
    herd=run.trial.island_run.herd
    founders=bank_founders()
    @assert run.elapsed in (0,Deer.ISLAND_YEAR.days÷2)
    @assert migration.guide===nothing && migration.lesson===nothing && migration.use_memory
    @assert length(founders)==length(run.life)==length(migration.memory)
    @assert all(m->isnothing(m.previous[cfg.season]),migration.memory)
    groups=unique((f.reach,f.side) for f in founders)
    @assert length(groups)==length(cfg.sites)
    evidence=cfg.food_days*Deer.DEER_PLACE.support_food
    seeds=NamedTuple[]
    for ((reach,side),target) in zip(groups,cfg.sites)
        id=findfirst(f->f.female && f.reach==reach && f.side==side,founders)
        @assert run.life[id].female && herd.alive[id]
        @assert herd.world.walkable[H.cell(herd.world,target...)]
        # FeedingPlace is relative to the individual's day-one origin, even
        # when branching from a later checkpoint. The log retains world coordinates.
        origin=founders[id].point
        @assert Deer.distance(Deer.position(herd.animals,id).-migration.displacement[id],origin)<1e-7
        place=Deer.FeedingPlace(target.-origin,evidence)
        migration.memory[id].previous[cfg.season]=place
        push!(seeds,(;id,reach,side,target,origin,evidence))
    end
    (;elapsed=run.elapsed,season=cfg.season,food_days=cfg.food_days,seeds)
end

# 暫定固定。:winter_arrival のみ（既定は無効）。本人の移動積算上で
# 採食圏に入ったら今冬の想起による方向付けを終了。世界座標は参照しない。
# 将来は現地の採食経験から到着を認識する。履歴から再開時の状態も復元する。
function configured_winter_arrivals(run)
    run.trial.migration.season==DEER_BANK_WINTER.season || return nothing
    arrived=falses(length(run.life))
    year_start=run.elapsed-mod(run.elapsed,Deer.ISLAND_YEAR.days)
    for event in run.events
        event.kind==:winter_arrival && event.day>year_start && (arrived[event.id]=true)
    end
    arrived
end

function configured_check_winter_arrivals!(run,arrived,second)
    migration=run.trial.migration
    migration.use_memory || return
    alive=run.trial.island_run.herd.alive
    for i in eachindex(arrived)
        (arrived[i] || !alive[i]) && continue
        place=migration.memory[i].previous[migration.season]
        place===nothing && continue
        gap=Deer.distance(place.centre,migration.displacement[i])
        gap<=Deer.DEER_PLACE.radius || continue
        arrived[i]=true
        push!(run.events,(;kind=:winter_arrival,day=run.elapsed+1,second,id=i,gap))
    end
end
