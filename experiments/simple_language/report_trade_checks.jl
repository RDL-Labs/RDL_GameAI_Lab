using Test, JSON3, Statistics, Serialization
include("../../src/lw/LW.jl")
include("trade_observation.jl")
include("voice_dialogue.jl")
include("reply_trade.jl")
include("../../src/lw/configured_paths/social_report_local.jl")
include("report_trade_fixture.jl")

# 暫定固定: a single report opportunity at 61 seconds, stationary awake actors,
# and at most eight negotiation operations. We follow C's overheard request;
# competing interruptions from B and autonomous daily scheduling are not tested.
const REPORT_EXPERIMENT=(start_us=61_000_000,seeds=64,negotiation_steps=8,benchmark_repeats=40)
function report_timed!(timings,key,operation)
    measurement=@timed operation()
    timings[key]=(seconds=measurement.time,bytes=measurement.bytes,gc_seconds=measurement.gctime)
    measurement.value
end
function report_trial(seed;scenario="baseline",details=false)
    f=report_fixture(seed;scenario);a,b,c=LW.IDS
    memories=Dict(actor=>configured_report_memory() for actor in LW.IDS)
    configured_report_experience!(memories[a],"owner-catch",5,1,60_000_000)
    loop=LW.BasicLoop("$a:report";probabilistic=true,seed)
    timings=Dict{String,Any}()
    emission=report_timed!(timings,"report_selection",()->configured_report_emit!(memories[a],f.voices[a].vocabulary,f.relations[a],loop,REPORT_EXPERIMENT.start_us))
    receptions=Dict{String,Any}();steps=Any[];supply=nothing
    if emission.event!==nothing
        report_timed!(timings,"hearing_interest",()->begin
            for actor in (b,c)
                receptions[actor]=configured_report_receive!(f,actor,emission.event,memories[actor])
            end
        end)
        request=receptions[c].request
        if request!==nothing
            supply=report_timed!(timings,"supply_selection",()->configured_report_supply!(f,a,request))
            if supply!==nothing
                report_timed!(timings,"negotiation",()->begin
                    actor=a;plan=supply;now=request.start_us+request.duration_us
                    for turn in 1:REPORT_EXPERIMENT.negotiation_steps
                        receipt=reply_trade_execute!(f,actor,f.states[actor],f.relations[actor],plan,now)
                        push!(steps,(actor=actor,action=plan["action"],status=receipt["status"],
                            give_food=get(plan,"give_food",nothing),want_food=get(plan,"want_food",nothing)))
                        receipt["status"]=="offered" || break
                        actor=actor==a ? c : a;now+=1_000_000
                        view=LW.item_visible(f.s,f.w,(0.,0.),actor,f.headings[actor],now;open_stores=false,foods=f.foods)
                        LW.item_social_observe!(f.states[actor],view;relation=f.relations[actor])
                        plan=LW.item_social_plan!(f.states[actor],view,f.w.bodies[actor],nothing,f.foods.personal[actor],now;
                            map=f.maps[actor],kitchen=f.kitchen(actor),relation=f.relations[actor])
                        plan===nothing && break
                    end
                    # Deliver completion/refusal notices back to BOTH owners;
                    # resource transfer alone does not close the proposer trial.
                    for participant in (a,c)
                        final_view=LW.item_visible(f.s,f.w,(0.,0.),participant,f.headings[participant],now+1_000_000;
                            open_stores=false,foods=f.foods)
                        LW.item_social_observe!(f.states[participant],final_view;relation=f.relations[participant])
                    end
                end)
            end
        end
    end
    LW.item_audit!(f.s,f.w);LW.food_audit!(f.foods,f.w,Int[],0,f.stores)
    c_reception=get(receptions,c,nothing)
    row=(seed=seed,scenario=scenario,reported=emission.event!==nothing,
        addressee=emission.addressee,report_probability=get(emission.choice.probabilities,"report:$b:owner-catch",0.),
        heard=c_reception===nothing ? "no_report" : c_reception.heard.status,
        words=c_reception===nothing || !hasproperty(c_reception.heard,:words) || c_reception.heard.words===nothing ? "" : c_reception.heard.words.text,
        interest=c_reception===nothing || c_reception.interest===nothing ? nothing : c_reception.interest.gradient,
        request=c_reception===nothing ? nothing : c_reception.request,
        response_probabilities=c_reception===nothing || !hasproperty(c_reception.heard,:response) ? nothing : c_reception.heard.response.probabilities,
        proposal=supply===nothing ? nothing : supply["action"],steps=steps,
        trade_pending=Dict(actor=>get(get(f.states[actor],"social",LW.D()),"pending",nothing)!==nothing for actor in (a,c)),
        learned_exchanges=Dict(actor=>sum((get(m,"successes",0) for m in get(f.states[actor],"exchange_relations",Any[]));init=0) for actor in (a,c)),
        final_food=deepcopy(f.foods.personal),heard_memory=memories[c]["heard"],timings=timings)
    details ? (row=row,fixture=f,memories=memories,emission=emission,receptions=receptions) : row
end

trials=Any[]
@testset "local report: observation, subjective interest, direct negotiation" begin
    # Compilation warmup is kept out of timing summaries below.
    for scenario in ("baseline","satisfied","sold_out","far","unknown","no_payment")
        report_trial(1;scenario)
    end
    for scenario in ("baseline","satisfied","sold_out","far","unknown","no_payment"), seed in 1:REPORT_EXPERIMENT.seeds
        row=report_trial(seed;scenario)
        push!(trials,row)
        @test all(record.current_quantity===nothing && record.source=="heard_report" for record in values(row.heard_memory))
        @test scenario!="far" || row.heard in ("no_report","not_heard")
        @test scenario!="unknown" || row.request===nothing
        @test scenario!="sold_out" || row.proposal===nothing
        @test all(step->step.status!="exchanged",row.steps) || scenario!="no_payment"
    end
    baseline=filter(r->r.scenario=="baseline",trials)
    @test any(r->r.request!==nothing,baseline)
    @test any(r->r.proposal=="item_offer",baseline)
    @test any(r->any(s->s.status=="exchanged",r.steps),baseline)
    for row in filter(r->any(s->s.status=="exchanged",r.steps),baseline)
        @test row.final_food[LW.IDS[1]][1]>0 && row.final_food[LW.IDS[3]][5]>0
        @test all(!pending for pending in values(row.trade_pending))
        @test all(learned>0 for learned in values(row.learned_exchanges))
    end
    # Compare evaluation, not a fixed expectation that satisfied people never talk.
    evaluated=first(filter(r->r.interest!==nothing,baseline))
    satisfied=only(filter(r->r.scenario=="satisfied" && r.seed==evaluated.seed,trials))
    @test satisfied.interest!==nothing
    @test evaluated.interest["total"]>satisfied.interest["total"]
    @test evaluated.response_probabilities["interested"]>satisfied.response_probabilities["interested"]
    sold=only(filter(r->r.scenario=="sold_out" && r.seed==evaluated.seed,trials))
    @test sold.interest==evaluated.interest # No hidden seller-stock access.
    @test sold.heard_memory==evaluated.heard_memory

    a,b,c=LW.IDS;f=report_fixture()
    @test LW.food_trade_evaluation(f.w.bodies[c],nothing,5;map=f.maps[c],kitchen=f.kitchen(c)).output==7
    memory=configured_report_memory()
    @test configured_report_experience!(memory,"catch",5,1,0)
    @test !configured_report_experience!(memory,"catch",5,1,0)
    @test_throws ErrorException configured_report_experience!(memory,"catch",5,2,0)
    close=configured_report_emit!(memory,f.voices[a].vocabulary,f.relations[a],LW.BasicLoop("close";probabilistic=true,seed=1),REPORT_EXPERIMENT.start_us)
    distant_relation=LW.social_relations_state(a;relational=true)
    LW.social_relations_observe!(distant_relation,LW.D("self_id"=>a,"others"=>[LW.D("ref"=>b)]),0)
    distant=configured_report_emit!(memory,f.voices[a].vocabulary,distant_relation,LW.BasicLoop("distant";probabilistic=true,seed=1),REPORT_EXPERIMENT.start_us)
    @test close.choice.probabilities["report:$b:catch"]>distant.choice.probabilities["report:$b:catch"]
    @test configured_report_emit!(memory,ObservedVocabulary(),f.relations[a],LW.BasicLoop("unknown";probabilistic=true,seed=1),REPORT_EXPERIMENT.start_us).event===nothing

    event=(id="dedup-report",source=a,text="魚 得た",volume=1.,start_us=REPORT_EXPERIMENT.start_us,duration_us=SOCIAL_REPORT_LOCAL.utterance_us)
    received_memory=configured_report_memory()
    @test configured_report_receive!(f,c,event,received_memory;now=0).heard.status=="inactive"
    @test isempty(received_memory["handled"])
    first_receipt=configured_report_receive!(f,c,event,received_memory)
    sequence=f.voices[c].attention.sequence
    @test configured_report_receive!(f,c,event,received_memory)===first_receipt
    @test f.voices[c].attention.sequence==sequence
    @test_throws ErrorException configured_report_receive!(f,c,merge(event,(text="魚 欲しい",)),received_memory)
    @test isempty(received_memory["experiences"]) # Hearsay is not own acquisition.
    io=IOBuffer();serialize(io,received_memory);seekstart(io)
    restored=deserialize(io)
    @test restored["heard"]==received_memory["heard"]
    if first_receipt.request!==nothing
        configured_report_supply!(f,a,first_receipt.request)
        @test configured_report_supply!(f,a,first_receipt.request)===nothing
    end
end

# Repeated event benchmark uses independent fixtures prepared outside measurement.
# Selected trial seeds guarantee a live report/request path without overriding
# its choice. Report/no-report counts above retain all 64 seeds.
benchmark_seeds=[r.seed for r in trials if r.scenario=="baseline" && r.proposal!==nothing]
benchmark_rows=Any[]
for i in 1:REPORT_EXPERIMENT.benchmark_repeats
    push!(benchmark_rows,report_trial(benchmark_seeds[mod1(i,length(benchmark_seeds))]))
end
function timing_summary(rows)
    keys_union=sort!(unique(vcat([collect(keys(r.timings)) for r in rows]...)))
    Dict(key=>begin
        measurements=[r.timings[key] for r in rows if haskey(r.timings,key)]
        seconds=[m.seconds for m in measurements]
        (samples=length(seconds),median_ms=1000median(seconds),p90_ms=1000quantile(seconds,.9),
            max_ms=1000maximum(seconds),median_bytes=median([m.bytes for m in measurements]))
    end for key in keys_union)
end
function total_timing(rows)
    seconds=[sum(m.seconds for m in values(r.timings)) for r in rows]
    bytes=[sum(m.bytes for m in values(r.timings)) for r in rows]
    (samples=length(rows),median_ms=1000median(seconds),p90_ms=1000quantile(seconds,.9),
        max_ms=1000maximum(seconds),median_bytes=median(bytes))
end
summary=Dict(scenario=>begin
    rows=filter(r->r.scenario==scenario,trials)
    (trials=length(rows),reports=count(r->r.reported,rows),oriented=count(r->r.heard=="oriented",rows),
        understood=count(r->r.interest!==nothing,rows),requests=count(r->r.request!==nothing,rows),
        proposals=count(r->r.proposal!==nothing,rows),exchanges=count(r->any(s->s.status=="exchanged",r.steps),rows))
end for scenario in ("baseline","satisfied","sold_out","far","unknown","no_payment"))
evidence=(date="2026-12-01",behavior_scope="local explicit include only; normal LW unchanged",
    settings=SOCIAL_REPORT_LOCAL,fixture_settings=REPORT_FIXTURE_RULES,experiment=REPORT_EXPERIMENT,
    summary=summary,benchmark=timing_summary(benchmark_rows),total_benchmark=total_timing(benchmark_rows),trials=trials,
    limits=["Fixed awake positions, identity examples, role vocabulary and experience fixtures",
        "Hearsay does not establish current stock; supplier proposes from own stock",
        "No language syntax/tense learning, autonomous daily scheduling, competing interruptions or long-run validation",
        "Legacy-compatible body state; no physiological progression in this event-only test",
        "Stage timing excludes fixture initialization, compilation warmup and evidence serialization; not per-tick or day cost"])
output=get(ENV,"REPORT_TRADE_RESULT",joinpath(@__DIR__,"report_trade_result.json"))
write(output,JSON3.write(evidence))
println(JSON3.write((summary=summary,benchmark=evidence.benchmark,total_benchmark=evidence.total_benchmark,output=output)))
