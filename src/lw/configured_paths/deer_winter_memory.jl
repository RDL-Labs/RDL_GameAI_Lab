# 暫定固定。河川試験の :winter_banks だけで、各初期群の雌1頭に前冬の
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
