using Test, Serialization, JSON3
include("../../src/lw/LW.jl")
const AID_ITEM_ACTOR=first(LW.IDS)
const AID_ITEM_PEER=LW.IDS[2]

function aid_item_fixture(;seed=1,likes=(1.,-1.))
    relation=LW.social_relations_state(AID_ITEM_ACTOR;relational=true)
    relation["visual_aid"]=LW.visual_aid_state(AID_ITEM_ACTOR;seed)
    map=LW.mb_map_state(AID_ITEM_ACTOR)
    for (kind,liking) in zip((1,7),likes)
        LW.food_remember_taste!(map,kind,2,liking,0)
    end
    (;relation,map,body=LW.Body(10.,0.,95.,0.))
end
function aid_item_view(;now=0,distress=1.,contact=true)
    LW.D("actor"=>AID_ITEM_ACTOR,"capture_us"=>now,"peers"=>Any[
        LW.D("ref"=>AID_ITEM_PEER,"contact"=>contact,
            "expression"=>(calm=1-distress,distress=distress,fear=0.))])
end
aid_item_rows(f,stock,kinds;body=f.body,view=aid_item_view(),at_home=true)=
    LW.visual_aid_candidates(f.relation,view,body,nothing,stock,kinds;at_home,map=f.map)
aid_kind_row(rows,kind)=only(filter(row->row["food_kind"]==kind,rows))
function aid_item_selected(;stored=false,investment=false)
    for seed in 1:64
        f=aid_item_fixture(;seed)
        f.relation["trade_relationship_investment"]=investment
        if investment
            for tick in 1:4
                LW.social_relation_event!(f.relation,AID_ITEM_PEER,"aid_received","help:$tick",tick;
                    outcome="given",value=1.,context=LW.D("need"=>0.,"distress"=>1.,"fear"=>0.))
            end
        end
        stock=zeros(Int,8);stored && (stock[7]=1)
        kinds=stored ? [6] : [6,7]
        plan=LW.visual_aid_plan!(f.relation,aid_item_view(now=10),f.body,nothing,stock,kinds,10;
            at_home=stored,map=f.map)
        plan===nothing || return (;f,plan,stock,kinds)
    end
    error("controlled optional aid fixture did not select an available food")
end

@testset "all deliverable edible kinds compete by the shared compound value" begin
    f=aid_item_fixture();stock=zeros(Int,8)
    rows=aid_item_rows(f,stock,[6,7,1])
    @test Set(row["food_kind"] for row in rows)==Set((1,7))
    @test all(row->row["action"]=="give",rows)
    @test aid_kind_row(rows,7)["priority"]>aid_kind_row(rows,1)["priority"]
    reversed=aid_item_rows(aid_item_fixture(),stock,[1,7,6])
    @test [(row["method"],row["priority"],row["compound_gradient"]) for row in rows]==
        [(row["method"],row["priority"],row["compound_gradient"]) for row in reversed]
    preferred=aid_item_rows(aid_item_fixture(likes=(-1.,1.)),stock,[6,7,1])
    @test aid_kind_row(preferred,1)["priority"]>aid_kind_row(preferred,7)["priority"]
    @test aid_kind_row(rows,1)["compound_gradient"]["material"]<0
    @test aid_kind_row(rows,7)["compound_gradient"]["material"]>0
    @test length(unique(row["method"] for row in aid_item_rows(f,stock,[7,7,1])))==2

    stored=zeros(Int,8);stored[1]=1;stored[7]=1
    store_rows=aid_item_rows(aid_item_fixture(),stored,Int[])
    @test all(row->row["action"]=="retrieve",store_rows)
    @test [row["food_kind"] for row in store_rows]==[row["food_kind"] for row in rows]
    @test [row["priority"] for row in store_rows]==[row["priority"] for row in rows]
    mixed=aid_item_rows(aid_item_fixture(),stored,[7])
    @test aid_kind_row(mixed,1)["action"]=="retrieve"
    @test aid_kind_row(mixed,7)["action"]=="give"
    @test stored[1]==stored[7]==1 && stock==zeros(Int,8)
end

@testset "own need, observed distress and relationship change optional help value" begin
    stock=zeros(Int,8)
    f=aid_item_fixture(likes=(.5,.5))
    full=aid_item_rows(f,stock,[1,7])
    hungry=aid_item_rows(f,stock,[1,7];body=LW.Body(10.,0.,10.,0.))
    @test length(full)==length(hungry)==2 # no own-need veto
    for kind in (1,7)
        @test aid_kind_row(hungry,kind)["compound_gradient"]["security"]<aid_kind_row(full,kind)["compound_gradient"]["security"]
        @test aid_kind_row(hungry,kind)["priority"]<aid_kind_row(full,kind)["priority"]
    end
    mild=aid_item_rows(f,stock,[1,7];view=aid_item_view(distress=.2))
    @test aid_kind_row(full,1)["compound_gradient"]["aid"]>aid_kind_row(mild,1)["compound_gradient"]["aid"]
    @test aid_kind_row(full,1)["priority"]>aid_kind_row(mild,1)["priority"]
    friendly=aid_item_fixture(likes=(.5,.5))
    for tick in 1:4
        LW.social_relation_event!(friendly.relation,AID_ITEM_PEER,"aid_received","known:$tick",tick;
            outcome="given",value=1.,context=LW.D("need"=>0.,"distress"=>1.,"fear"=>0.))
    end
    related=aid_item_rows(friendly,stock,[1,7])
    @test aid_kind_row(related,1)["priority"]>aid_kind_row(full,1)["priority"]
    friendly.relation["trade_relationship_investment"]=true
    future=aid_kind_row(aid_item_rows(friendly,stock,[1,7]),1)
    @test future["compound_gradient"]["investment"]>0
    @test future["compound_gradient"]["relationship"]==0 # same relationship evidence is not added twice
    @test LW.trade_investment_peer!(friendly.relation,AID_ITEM_PEER)["pending"]===nothing

    # A stored-forecast retention cost already includes spoilage: no second bonus.
    f.map["food_clock"]=(now=0,day_us=17_280_000_000)
    security=LW.food_security_state();security["required"]=3.
    security["expiry"]=LW.food_expiry_forecast(f.map,f.body,nothing)
    security["stock_outlook"]=LW.trade_stock_model(f.map,3.,0.)
    f.map["food_security"]=security
    for row in aid_item_rows(f,stock,[1,7])
        @test row["compound_gradient"]["waste_relief"]==0.
        @test row["priority"]≈row["expected"]*row["compound_gradient"]["total"]
    end
end

@testset "unseen stock and unusable food do not create deliverable candidates" begin
    f=aid_item_fixture();hidden=zeros(Int,8);hidden[1]=10;hidden[7]=20
    @test isempty(aid_item_rows(f,hidden,[5,6];at_home=false))
    local_rows=aid_item_rows(f,zeros(Int,8),[6,7];at_home=false)
    hidden_rows=aid_item_rows(aid_item_fixture(),hidden,[6,7];at_home=false)
    @test length(local_rows)==length(hidden_rows)==1
    @test only(local_rows)["compound_gradient"]==only(hidden_rows)["compound_gradient"]
    @test only(hidden_rows)["food_kind"]==7 && only(hidden_rows)["action"]=="give"
    @test isempty(aid_item_rows(f,hidden,[7];view=aid_item_view(contact=false)))
    @test isempty(aid_item_rows(f,hidden,[7];body=LW.Body(10.,0.,95.,1.)))
end

@testset "selected kind survives retrieval, serialization and persistent loop state" begin
    selected=aid_item_selected(stored=true)
    (;f,plan)=selected
    @test plan["food_kind"]==7 && plan["action"]=="retrieve"
    decision=only(f.relation["gradient_maps"]["records"])
    @test any(row->row["method"]=="continue" && row["probability"]>0,decision["candidates"])
    @test any(row->row["method"]==plan["method"] && row["probability"]>0,decision["candidates"])
    loop=f.relation["visual_aid"]["loop"]
    @test !LW.visual_aid_executed!(f.relation,plan,"performed";now=10)
    # The selected food is appended after an unusable leading item by retrieve.
    next=LW.visual_aid_plan!(f.relation,aid_item_view(now=11),f.body,nothing,zeros(Int,8),[6,7],11;at_home=true,map=f.map)
    @test next["action"]=="give" && next["food_kind"]==7
    @test f.relation["visual_aid"]["loop"]===loop
    @test loop.trial!==nothing
    buffer=IOBuffer();serialize(buffer,f.relation);seekstart(buffer);restored=deserialize(buffer)
    @test restored["visual_aid"]["pending"]["food_kind"]==7
    @test LW.visual_aid_plan!(restored,aid_item_view(now=12),f.body,nothing,zeros(Int,8),[6,1],12;at_home=true,map=f.map)===nothing
    @test restored["visual_aid"]["abandoned"]==1 && restored["visual_aid"]["loop"].trial===nothing
    @test restored["visual_aid"]["transferred"]==0 # another edible kind is not silently substituted

    held=aid_item_selected()
    @test held.plan["action"]=="give" && held.plan["food_kind"]==7
    @test LW.visual_aid_executed!(held.f.relation,held.plan,"unavailable";now=11)
    learned_loop=held.f.relation["visual_aid"]["loop"]
    @test learned_loop.methods[held.plan["method"]].H>0
    prior_penalty=learned_loop.methods[held.plan["method"]].H
    aid_item_rows(held.f,zeros(Int,8),[6,7])
    @test held.f.relation["visual_aid"]["loop"]===learned_loop
    @test learned_loop.methods[held.plan["method"]].H==prior_penalty

    future=aid_item_selected(investment=true)
    @test LW.visual_aid_executed!(future.f.relation,future.plan,"transferred";now=11)
    @test !LW.visual_aid_executed!(future.f.relation,future.plan,"transferred";now=11)
    pending=LW.trade_investment_peer!(future.f.relation,AID_ITEM_PEER)["pending"]
    @test pending!==nothing && pending["source"]==future.plan["visual_aid_source"]
    @test only(future.f.relation["visual_aid"]["records"])["food_kind"]==7
end

function aid_item_evidence(f,stock,kinds;body=f.body,at_home=true,distress=1.)
    # Historical gate only, not a reconstruction of the old candidate utility.
    old_kind=if !isempty(kinds) && LW.RDLBody.food_edible(first(kinds))
        first(kinds)
    elseif isempty(kinds) && at_home
        findfirst(k->stock[k]>0 && LW.RDLBody.food_edible(k),eachindex(stock))
    else
        nothing
    end
    candidates=aid_item_rows(f,stock,kinds;body,at_home,view=aid_item_view(;distress))
    isempty(candidates) && return LW.D("old_first_kind_gate"=>old_kind,"candidates"=>Any[],"help_probability"=>0.,"continue_probability"=>1.)
    for candidate in candidates;candidate["observation_log_prior"]=-log(length(candidates));end
    push!(candidates,LW.D("method"=>"continue","priority"=>0.))
    probabilities=LW.method_distribution(f.relation["visual_aid"]["loop"],candidates)
    rows=[LW.D("kind"=>candidate["food_kind"],"action"=>candidate["action"],
        "priority"=>candidate["priority"],"probability"=>probabilities[i],
        "compound_gradient"=>candidate["compound_gradient"]) for (i,candidate) in enumerate(candidates[1:end-1])]
    LW.D("old_first_kind_gate"=>old_kind,"candidates"=>rows,
        "help_probability"=>1-probabilities[end],"continue_probability"=>probabilities[end])
end
if !isempty(ARGS)
    ispath(ARGS[1]) && error("fresh evidence path required; historical evidence is not overwritten")
    stock=zeros(Int,8)
    evidence=LW.D("scope"=>"controlled planner fixtures; probabilities are not measured world frequencies",
        "inedible_first"=>aid_item_evidence(aid_item_fixture(),stock,[6,7]),
        "liked_first"=>aid_item_evidence(aid_item_fixture(),stock,[1,7]),
        "reordered"=>aid_item_evidence(aid_item_fixture(),stock,[7,1]),
        "reversed_taste"=>aid_item_evidence(aid_item_fixture(likes=(-1.,1.)),stock,[1,7]),
        "hungry"=>aid_item_evidence(aid_item_fixture(),stock,[1,7];body=LW.Body(10.,0.,10.,0.)),
        "mild_distress"=>aid_item_evidence(aid_item_fixture(),stock,[1,7];distress=.2))
    mkpath(dirname(abspath(ARGS[1])))
    write(ARGS[1],JSON3.write(evidence))
    println("visual aid compound evidence: ",abspath(ARGS[1]))
end
println("visual aid compound item choice: planner checks complete; actual selected-kind transfer is covered by the delivery integration checks")
