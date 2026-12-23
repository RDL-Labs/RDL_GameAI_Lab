# Local experiment only. No changes to the island policy or saved worlds.
using Test, Random, Statistics, JSON3
include("four_actors.jl")

# 暫定固定（このスクリプトだけ、通常LWでは無効）。食後の集積だけを切り出すため
# 平地、既知の食事席、同数の食事、食後の見回し1回、直線往復を与える。
# 通常接続時には生活動線の記憶、食事イベント、本人の観測・移動見積もりに置換する。
const HOME = LW.ISLAND_DISTRICT.local_home
const SEATS = [HOME .+ (x,z) for x in (-2.,2.) for z in (-2.,2.)]
const SITES = [HOME .+ (x,z) for x in -4.:2.:4. for z in -4.:2.:4.]
const ROUNDS = 8
const SEEDS = 1:64
# (attraction strength, restrict attraction to previously handled refs)
const CONDITIONS = ((nothing,false),(0.,false),(1.,false),(2.,false),(3.,false),(3.,true))
const COOKED = LW.RDLBody.COOKED_SHELLFISH
distance(p,q) = hypot((p .- q)...)

function table_scene()
    w = LW.world(true)
    empty!(w.obstacles)
    for (i,a) in enumerate(LW.IDS)
        w.positions[a] = SEATS[i]
        w.inventory[a] = 0
        w.bodies[a] = LW.RDLBody.Body(10.,0.,90.,0.)
    end
    portions = [k==COOKED ? ROUNDS : 0 for k in LW.RDLBody.FOOD_KIND_IDS]
    spec = (typed_food=true, portable_items=NamedTuple[],
        initial_personal_food_counts=Dict(Symbol(a)=>copy(portions) for a in LW.IDS))
    stores = Dict(a=>ROUNDS for a in LW.IDS)
    foods = LW.food_resources(spec,w,Any[],Int[],0,stores)
    items = LW.portable_items(spec,w)
    observers = Dict(a=>LW.incidental_item_state(a) for a in LW.IDS)
    (;w,items,foods,stores,spec,observers)
end

function meal!(f,a,t)
    f.foods.personal[a][COOKED] -= 1
    f.stores[a] -= 1
    f.w.consumed += 1
    LW.food_record_meal!(f.foods,a,COOKED,1.,t)
    LW.item_meal_shell!(f.items,f.spec,f.w,f.foods,a,"eat:$t",t)
end

# Compare appearances with the nearest loose object. No actor gets the audit
# origin, the meal ID, the shell kind, or a global count at a destination.
function survey(f,a,t)
    p = f.w.positions[a]
    seen = Dict{Int,Tuple{typeof(p),LW.ObservedItemFeatures}}()
    for yaw in (0.,180.)
        rows = LW.item_visible(f.items,f.w,HOME,a,yaw,t;illumination=1.)["visible"]
        sn,cs = sincosd(yaw)
        for r in rows
            r["location"]==LW.ITEM_GROUND || continue
            x,z = r["right"],r["forward"]
            seen[r["ref"]] = (p .+ (x*cs+z*sn,z*cs-x*sn),LW.ObservedItemFeatures(r))
        end
    end
    seen
end

function choose_site(observer,p,seen,strength,own_only,u)
    isempty(seen) && return nothing
    id = argmin(i->(distance(p,seen[i][1]),i),keys(seen))
    source, exemplar = seen[id]
    distance(p,source)<=LW.INCIDENTAL_ITEM_REACH || return nothing
    # Only the other visible objects contribute to the forecast after pickup.
    evidence = zeros(length(SITES))
    familiar = zeros(length(SITES))
    for (other,(q,features)) in seen
        other==id && continue
        i = argmin(j->distance(SITES[j],q),eachindex(SITES))
        fit = LW.incidental_item_fit(observer,exemplar,features)
        evidence[i] += fit
        other in observer["handled_refs"] && (familiar[i] += fit)
    end
    # Local hypothesis. Same spatial cost at all sites, including leaving the
    # object in place. The two relations compete without 24 votes for carrying.
    candidates = LW.D[]
    relations = Symbol[]
    for (i,q) in enumerate(SITES)
        nearby = log1p(evidence[i])
        traffic = exp(-minimum(distance(s,q) for s in SEATS)^2/2)
        nuisance = 2.5 * traffic * (1+nearby)
        effort = q==p ? 0. : .6+.3*distance(p,q)
        attraction = strength * (own_only ? log1p(familiar[i]) : nearby)
        score = attraction - nuisance - effort
        push!(candidates,LW.D("method"=>"floor:$i","priority"=>score))
        push!(relations,q==p ? :leave : :carry)
    end
    probs = LW.relational_candidate_distribution(observer["loop"],candidates,relations)
    index = min(searchsortedfirst(cumsum(probs),u),length(SITES))
    SITES[index]==p ? nothing : (id,SITES[index])
end

function walk_to!(f,a,q)
    w = f.w
    load = w.inventory[a] + LW.item_load(f.items,a)["mass"]
    while w.positions[a]!=q
        p = w.positions[a]
        d = distance(p,q)
        dest = d<=.5 ? q : p .+ (q .- p).*(.5/d)
        clear = LW.movement_clear(w,p,dest,_->1.)
        body,status,span,_ = LW.RDLBody.step(w.bodies[a],"walk",load,1.,clear)
        status=="performed" && span>=min(.5,d) || error("unexpected walk failure: $status")
        w.bodies[a] = body
        w.positions[a] = dest
    end
end

function handle!(f,a,id,action,t)
    result = LW.item_execute!(f.items,f.foods,f.w,f.stores,HOME,a,"$action:$t",action,t;item_id=id)
    result["status"]==(action=="item_pickup" ? "picked_up" : "dropped") || error(result)
end

# Observer-independent scoring after a round. Do not count piles at meals.
function census(f)
    piles = [Int[] for _ in SITES]
    for id in LW.item_ids(f.items)
        item = f.items["items"][id]
        @assert item["location"]==LW.ITEM_GROUND && isnothing(item["owner"])
        push!(piles[findfirst(==(item["position"]),SITES)],id)
    end
    counts = length.(piles)
    away = [i for i in eachindex(SITES) if SITES[i] ∉ SEATS]
    peak = maximum(counts[away])
    winners = [i for i in away if counts[i]==peak && peak>0]
    outside = sum(counts[away])
    function carrier(id)
        event = last(f.items["items"][id]["history"])
        @assert event["action"]=="item_drop"
        event["actor"]
    end
    carriers = [length(unique(carrier(id) for id in piles[i])) for i in winners]
    pairs = sum(n*(n-1) for n in counts[away])
    (;counts,peak,winners,outside,carriers,
        pair_share=outside<2 ? 0. : pairs/(outside*(outside-1)))
end

function trial(seed,strength,own_only;check_retrieval=false)
    rng = Xoshiro(seed)
    f = table_scene()
    @assert isempty(LW.item_ids(f.items))
    moved = Int[]
    carried = 0.
    t = 0
    rounds = NamedTuple[]
    for _ in 1:ROUNDS
        for a in LW.IDS
            meal!(f,a,t+=1)
        end
        # Same order and one draw per person, even when leaving a shell.
        for i in randperm(rng,length(LW.IDS))
            u = rand(rng)
            isnothing(strength) && continue
            a = LW.IDS[i]
            choice = choose_site(f.observers[a],SEATS[i],survey(f,a,t),strength,own_only,u)
            isnothing(choice) && continue
            id,q = choice
            handle!(f,a,id,"item_pickup",t+=1)
            walk_to!(f,a,q)
            handle!(f,a,id,"item_drop",t+=1)
            push!(f.observers[a]["handled_refs"],id)
            walk_to!(f,a,SEATS[i])
            push!(moved,id)
            carried += distance(SEATS[i],q)
        end
        push!(rounds,census(f))
        @assert sum(last(rounds).counts)==f.w.consumed
    end
    LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
    LW.item_audit!(f.items,f.w;foods=f.foods)
    if check_retrieval
        # Post-measurement capability probe only. No material demand injected.
        q = SITES[first(last(rounds).winners)]
        a = first(LW.IDS)
        walk_to!(f,a,q)
        id = first(i for (i,(p,_)) in survey(f,a,t) if p==q)
        handle!(f,a,id,"item_pickup",t+=1)
        @test only(LW.item_inventory(f.items,a)["held"])["ref"]==id
        LW.item_audit!(f.items,f.w;foods=f.foods)
    end
    (;seed,strength,own_only,moves=length(moved),rehandled=length(moved)-length(unique(moved)),
        carried,rounds)
end

function summarize(runs)
    finals = [last(r.rounds) for r in runs]
    peaks = [s.peak for s in finals]
    majority = filter(s->2*s.peak>ROUNDS*length(SEATS),finals)
    (;strength=first(runs).strength,own_only=first(runs).own_only,mean_outside=mean(s.outside for s in finals),
        mean_peak=mean(peaks),median_peak=median(peaks),majorities=length(majority),
        all_four=count(s->only(s.carriers)==length(SEATS),majority),
        majority_sites=length(unique(only(s.winners) for s in majority)),
        pair_share=mean(s.pair_share for s in finals),mean_carried=mean(r.carried for r in runs),
        rehandled=sum(r.rehandled for r in runs))
end

function run_study(path)
    println("局所限定の暫定固定  4席×8食・初期殻なし・平地25地点・昼の両方向観測・直線往復")
    println("放置対照と（集積係数,自分が運んだ殻に限定） $(CONDITIONS[2:end])  共通seed $SEEDS  廃棄所指定なし")
    flush(stdout)
    runs = [[trial(seed,k,own) for seed in SEEDS] for (k,own) in CONDITIONS]
    @testset "Meal shells, choices and custody" begin
        @test all(r->r.moves==0 && last(r.rounds).outside==0,first(runs))
        @test all(r->sum(last(r.rounds).counts)==ROUNDS*length(SEATS),Iterators.flatten(runs))
        @test trial(first(SEEDS),3.,false;check_retrieval=true)==first(runs[5])
        # Before any of the visible shells have been carried by this observer,
        # the private-cue control has exactly the zero-attraction distribution.
        f = table_scene()
        for (i,a) in enumerate(LW.IDS)
            meal!(f,a,i)
        end
        a = first(LW.IDS)
        seen = survey(f,a,length(LW.IDS))
        @test length(seen)==length(SEATS)
        pick(k,own,u) = choose_site(f.observers[a],SEATS[1],seen,k,own,u)
        @test all(u->pick(3.,true,u)==pick(0.,false,u),0.:.01:.99)
        @test pick(3.,false,.5)===nothing || first(pick(3.,false,.5))==1
        delete!(seen,1)
        @test isnothing(pick(3.,false,.5))
    end
    summaries = summarize.(runs)
    for (batch,summary) in zip(runs,summaries)
        println(summary,"  seed 1 peaks ",[s.peak for s in first(batch).rounds])
    end
    if !isnothing(path)
        open(path,"w") do io
            JSON3.write(io,(;seats=SEATS,sites=SITES,summaries,runs))
        end
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_study(isempty(ARGS) ? nothing : only(ARGS))
end
