using Test,JSON3
# Local subjective forecast prototype, not a physiology or world-food rule.
# Quantities use meal-equivalent units. Values/deadlines/procurement are beliefs
# supplied by each actor, not access to another warehouse or future world state.
const STOCK_OUTLOOK_RULE=(days=3,shortage_weight=1.,effort_weight=.1)
function stock_outlook(stock,beliefs;now_need=0.,daily_need=1.,expected_daily=0.,rules=STOCK_OUTLOOK_RULE)
    @assert all(>=(0),stock) && daily_need>0 && now_need>=0 && expected_daily>=0
    remaining=Float64.(stock);immediate=0.;work=0.
    # Same food cannot satisfy both today's chosen meal and tomorrow's stock.
    for k in sort(collect(keys(beliefs));by=k->-beliefs[k].taste)
        b=beliefs[k];b.life>=0 || continue
        n=min(remaining[k],now_need/b.units)
        immediate+=n*b.units*b.taste;work+=n*b.effort
        now_need-=n*b.units;remaining[k]-=n
    end
    deficits=Float64[];trace=Any[]
    for day in 1:rules.days
        need=max(0.,daily_need-expected_daily)
        for k in sort(collect(keys(beliefs));by=k->beliefs[k].life)
            b=beliefs[k];day<=b.life || continue
            n=min(remaining[k],need/b.units)
            need-=n*b.units;remaining[k]-=n;work+=n*b.effort
        end
        push!(deficits,need)
        push!(trace,(day=day,shortfall=need,remaining=copy(remaining)))
    end
    future=-rules.shortage_weight*sum((d/daily_need)^2 for d in deficits)
    effort=-rules.effort_weight*work
    (immediate=immediate,future=future,effort=effort,total=immediate+future+effort,trace=trace)
end
function exchange_outlook(before,give,take,beliefs;kwargs...)
    @assert length(before)==length(give)==length(take)
    @assert all(>=(0),give) && all(>=(0),take) && all(before.>=give)
    after=before.-give.+take
    a=stock_outlook(before,beliefs;kwargs...);b=stock_outlook(after,beliefs;kwargs...)
    (immediate=b.immediate-a.immediate,future=b.future-a.future,effort=b.effort-a.effort,total=b.total-a.total,before=a,after=b)
end
@testset "current desire and future stock exchange" begin
    # Local labels 1=fish, 2=raw acorn. These are NOT production food IDs.
    # Today's fish perishes before tomorrow; raw preparation yield .65 follows
    # the existing food-security approximation, not actual calorie loss.
    beliefs=Dict(1=>(taste=2.,units=1.,life=0,effort=0.),2=>(taste=.5,units=.65,life=30,effort=1.))
    cases=Dict(
        "full_low_stock"=>exchange_outlook([3,0],[1,0],[0,2],beliefs),
        "full_ample_stock"=>exchange_outlook([3,6],[1,0],[0,2],beliefs),
        "wants_fish_ample_stock"=>exchange_outlook([0,8],[0,2],[1,0],beliefs;now_need=1.),
        "wants_fish_low_stock"=>exchange_outlook([0,2],[0,2],[1,0],beliefs;now_need=1.),
        "reliable_procurement"=>exchange_outlook([3,0],[1,0],[0,2],beliefs;expected_daily=1.),
        "net_unchanged"=>exchange_outlook([3,2],[1,0],[1,0],beliefs))
    @test cases["full_low_stock"].immediate==0
    @test cases["full_low_stock"].future>0
    @test cases["full_low_stock"].total>0
    @test cases["full_ample_stock"].total≈0 atol=1e-12
    @test cases["wants_fish_ample_stock"].immediate>0
    @test cases["wants_fish_ample_stock"].total>0
    @test cases["wants_fish_low_stock"].total<cases["wants_fish_ample_stock"].total
    @test cases["reliable_procurement"].total≈0 atol=1e-12
    @test cases["net_unchanged"].total≈0 atol=1e-12
    # Loss of storage knowledge changes the prediction, not physical stock.
    pessimistic=copy(beliefs);pessimistic[2]=merge(beliefs[2],(life=0,))
    @test exchange_outlook([3,0],[1,0],[0,2],pessimistic).total≈0 atol=1e-12
    @test_throws AssertionError exchange_outlook([0,0],[1,0],[0,1],beliefs)
    write(ARGS[1],JSON3.write(cases))
    for (name,r) in sort(collect(cases);by=first)
        println(JSON3.write((name=name,now=r.immediate,future=r.future,effort=r.effort,total=r.total)))
    end
end
