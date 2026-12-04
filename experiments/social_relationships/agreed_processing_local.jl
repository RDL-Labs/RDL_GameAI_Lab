include("camp_trade_processing_checks.jl")
# Historical fixed-category prototype, isolated from the normal LW API.
# Retained only to reproduce the November 29 local experiment.
function legacy_local_work_report!(state,peer,category,revision,now)
    memory=LW.peer_work_state!(state);trial=memory["trial"]
    trial===nothing && return false
    trial["peer"]==peer || return false
    key=(peer,category,revision)
    key in get!(()->Any[],trial,"reports") && return false
    push!(trial["reports"],key)
    category in ("soon","more") || return false
    trial["reported_H_base"]=trial["H"]
    trial["phase_start_us"]=now
    trial["phase_seconds"]=trial["expected_seconds"]*LW.PEER_WORK_STAGE_REMAINING[category=="soon" ? "late" : "middle"]
    trial["next_us"]=now
    true
end
# Local protocol prototype only: mutually agreed terms are a fixture, not a
# claim that two MBs have negotiated a future-goods contract in normal LW.
function agreed_processing_case(seed;stalled=false,wait_benefit=1.,ask=false)
    f=processing_fixture(seed);a,b,c=f.ids
    processing_tick(f,1_000_000)
    agreement=D("buyer"=>a,"supplier"=>b,"output"=>7,"payment"=>1,"status"=>"agreed","settled"=>false)
    before_a=copy(f.foods.personal[a]);before_b=copy(f.foods.personal[b])
    interest=LW.configured_camp_trade_interest(f.event,f.states[b],f.maps[b],f.w.bodies[b],nothing,f.foods.personal[b],1;kitchen=f.kitchen(b),processing_requests=true,items=f.items)
    @test interest!==nothing
    f.states[a]["trade_opportunity"]=D("pending"=>D("benefit"=>wait_benefit))
    meeting=D("peer"=>b,"expires_us"=>nothing,"agreement_id"=>"local:$seed","allow_work_question"=>ask)
    completion=0;receipt=nothing;reports=Any[]
    for tick in 2:600
        now=tick*1_000_000
        if f.foods.personal[b][7]>0
            agreement["status"]="ready";completion=tick;break
        end
        # Observe actual coarse appearance, with normal sight/occlusion gates.
        actions=Dict(b=>(nothing,nothing,"process_food",nothing,"processing"))
        sight=LW.social_sight(f.w,a,0.,now;visual_obstacles=[],activities=actions,food_work=f.foods,illumination=1.)
        LW.peer_work_observe!(f.states[a],sight,now)
        wait=LW.peer_work_wait_plan!(f.states[a],meeting,f.w.bodies[a],now)
        if wait!==nothing && wait["method"]=="ask_peer_work"
            # Supplier's own plan clock, not actual remaining work read from foods.
            # Scripted shared vocabulary; no language learning in this experiment.
            category=stalled ? "stalled" : tick>=83 ? "soon" : "more"
            previous_H=f.states[a]["peer_work"]["trial"]["H"]
            changed=legacy_local_work_report!(f.states[a],b,category,category,now)
            @test f.states[a]["peer_work"]["trial"]["H"]==previous_H
            push!(reports,D("us"=>now,"category"=>category,"updated"=>changed,"H"=>previous_H))
        end
        if wait!==nothing && wait["method"]=="leave_peer_work"
            agreement["status"]="cancelled";break
        end
        # No inventory transfer before completion or after cancellation.
        @test f.foods.personal[a]==before_a
        @test f.foods.personal[b][1]==before_b[1]
        stalled && continue
        plan=LW.configured_camp_processing_plan(f.states[b],f.maps[b],f.w.bodies[b],nothing,f.kitchen(b),now;items=f.items,at_home=true)
        plan===nothing && continue
        if plan["action"]=="retrieve"
            LW.food_retrieve!(f.foods,b,false,nothing,LW.body_energy(f.w.bodies[b]);kind=5)
            f.stores[b]-=1;f.w.inventory[b]+=1
        elseif plan["action"]=="process_food"
            f.w.bodies[b],status,_,_=LW.step(f.w.bodies[b],"process_food",f.w.inventory[b])
            @test status=="worked"
            LW.food_process!(f.foods,b;kind=5,now)
        elseif plan["action"]=="deposit"
            f.stores[b]+=f.w.inventory[b];f.w.inventory[b]=0
            LW.food_deposit!(f.foods,b,false)
        end
    end
    if agreement["status"]=="ready"
        now=completion*1_000_000;give=zeros(Int,8);want=zeros(Int,8);give[1]=1;want[7]=1
        offer=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),a,"agreed:$seed","item_offer",now;target=b,give_food=give,want_food=want)
        @test offer["status"]=="offered"
        offer_id=only(collect(keys(f.items["offers"])))
        receipt=LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),b,"settle:$seed","item_accept",now+1;offer_id)
        @test receipt["status"]=="exchanged"
        agreement["settled"]=true;agreement["status"]="fulfilled"
        @test f.foods.personal[a][7]==before_a[7]+1
        @test f.foods.personal[a][1]==before_a[1]-1
        @test f.foods.personal[b][1]==before_b[1]+1
        totals=deepcopy(f.foods.personal)
        LW.item_execute!(f.items,f.foods,f.w,f.stores,(0.,0.),b,"duplicate:$seed","item_accept",now+2;offer_id)
        @test f.foods.personal==totals
    end
    LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
    D("seed"=>seed,"stalled"=>stalled,"agreement"=>agreement,"completion_second"=>completion,
      "reports"=>reports,"benefit"=>wait_benefit,"waiting"=>get(get(f.states[a],"peer_work",D()),"records",Any[]))
end
if abspath(PROGRAM_FILE)==@__FILE__
@testset "agreed future product local protocol" begin
    low=[agreed_processing_case(seed;wait_benefit=1.) for seed in 1:32]
    results=[agreed_processing_case(seed;wait_benefit=5.) for seed in 1:32]
    stalls=[agreed_processing_case(seed;stalled=true,wait_benefit=5.) for seed in 1:8]
    @test any(r->r["agreement"]["status"]=="fulfilled",results)
    @test all(r->!r["agreement"]["settled"],stalls)
    for r in vcat(low,results,stalls), row in r["waiting"]
        @test row["H"]>0 || (row["choice"]=="wait" && row["selection"]=="agreed_within_forecast")
    end
    output=length(ARGS)>0 ? ARGS[1] : joinpath(tempdir(),"agreed_processing_local.json")
    write(output,JSON3.write(D("low_value"=>low,"ordinary"=>results,"stalled"=>stalls)))
    println(JSON3.write(D("output"=>output,"fulfilled"=>count(r->r["agreement"]["status"]=="fulfilled",results),"cancelled"=>count(r->r["agreement"]["status"]=="cancelled",results))))
end

end
