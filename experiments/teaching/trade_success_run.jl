# Local experiment, not a daily-LW curriculum hook. All finite opportunities are
# fixed before running; refusal/no choice ends that opportunity without rerolls.
using JSON3, Serialization
include("trade_success_fixture.jl")
isdefined(LW,:configured_trade_success_training_setup) ||
    Base.include(LW,joinpath(@__DIR__,"../../src/lw/configured_paths/trade_success_training.jl"))

const TRADE_SUCCESS_LOCAL_RULES=(rounds=8,round_us=128_000_000,
    role_offset_us=65_000_000,response_step_us=1_000_000)

function trade_success_timetable(fixture;rounds=TRADE_SUCCESS_LOCAL_RULES.rounds)
    first_actor,second_actor=fixture.actors
    rows=NamedTuple[]
    for round in 1:rounds
        start=fixture.now+(round-1)*TRADE_SUCCESS_LOCAL_RULES.round_us
        for (offset,actors) in ((0,(first_actor,second_actor,first_actor)),
                (TRADE_SUCCESS_LOCAL_RULES.role_offset_us,(second_actor,first_actor,second_actor)))
            for (index,actor) in enumerate(actors)
                push!(rows,(actor=actor,us=start+offset+(index-1)*TRADE_SUCCESS_LOCAL_RULES.response_step_us))
            end
        end
    end
    rows
end

function trade_success_course(fixture,timetable;enabled=true)
    LW.configured_trade_success_training_setup(enabled;actors=fixture.actors,
        source="trade-success-local",start_us=fixture.now,
        finish_us=last(timetable).us+TRADE_SUCCESS_LOCAL_RULES.response_step_us,
        max_steps=length(timetable))
end

function trade_success_step!(fixture,course,row;kwargs...)
    LW.configured_trade_success_training_step!(course,fixture.items,fixture.foods,
        fixture.world,fixture.stores,fixture.states,fixture.maps,fixture.relations,
        fixture.home,fixture.yaw,row.actor,row.us;announced_terms=fixture.announced_terms,
        guts=fixture.guts,illumination=1.,kwargs...)
end

function trade_success_stock(fixture)
    Dict(actor=>copy(fixture.foods.personal[actor]) for actor in LW.IDS)
end

# Read back the ordinary learned predictor on the SAME bundle/context. The
# address comparison runs on copies and cannot teach or consume the real RNG.
function trade_success_memory_report(before,fixture,course)
    reports=Any[]
    for actor in fixture.actors
        peer=only(filter(!=(actor),fixture.actors))
        state=fixture.states[actor];original=before[actor]
        learned=Any[]
        for memory in get(state,"exchange_relations",Any[])
            memory["successes"]>0 || continue
            context=LW.D("need"=>memory["need"])
            old=LW.item_exchange_recall(original,memory["give"],memory["want"],peer,context,0.)
            new=LW.item_exchange_recall(state,memory["give"],memory["want"],peer,context,0.)
            # This is the evidence component used by item_social_plan!, holding
            # its social prior at .5 to separate material history from relations.
            probability(evidence)=(1+evidence.predicted)/(2+evidence.successes+evidence.failures)
            push!(learned,LW.D("partner"=>peer,"give"=>memory["give"],"want"=>memory["want"],
                "successes"=>memory["successes"],"failures"=>memory["failures"],
                "before"=>old,"after"=>new,"fixed_prior_before"=>probability(old),
                "fixed_prior_after"=>probability(new)))
        end
        supplier=LW.D()
        for kind in (Int(LW.RDLBody.FRUIT_FOOD),Int(LW.RDLBody.COOKED_FISH))
            prior=LW.configured_camp_trade_address!(deepcopy(original),kind,course["last_us"]+1)
            after=LW.configured_camp_trade_address!(deepcopy(state),kind,course["last_us"]+1)
            supplier[string(kind)]=LW.D("before"=>prior,"after"=>after)
        end
        push!(reports,LW.D("actor"=>actor,"bundles"=>learned,"address"=>supplier,
            "recalled_choices"=>get(state,"exchange_recalled_choices",0),
            "social_records"=>fixture.relations[actor]["records"]))
    end
    reports
end

function run_trade_success_local(;seed=73,rounds=TRADE_SUCCESS_LOCAL_RULES.rounds)
    fixture=trade_success_fixture(seed)
    timetable=trade_success_timetable(fixture;rounds)
    course=trade_success_course(fixture,timetable)
    before_states=deepcopy(fixture.states);before_stock=trade_success_stock(fixture)
    elapsed=@elapsed for row in timetable
        trade_success_step!(fixture,course,row)
        trade_success_audit!(fixture)
    end
    counts=Dict(status=>count(row->row["status"]==status,course["records"])
        for status in sort!(unique([row["status"] for row in course["records"]])))
    language=Dict(actor=>deepcopy(get(get(fixture.states[actor],"negotiation_language",LW.D()),"counts",LW.D()))
        for actor in fixture.actors)
    pending=LW.D("live_offers"=>length(fixture.items["offers"]),
        "learner_trials"=>LW.D(actor=>get(get(fixture.states[actor],"social",LW.D()),"pending",nothing)!==nothing
            for actor in fixture.actors))
    summary=LW.D("seed"=>seed,"local_only"=>true,"rounds"=>rounds,"steps"=>length(timetable),
        "elapsed_seconds_including_first_call_compilation"=>elapsed,
        "conditions"=>LW.D("actors"=>collect(fixture.actors),"finite_surplus_units_each"=>TRADE_SUCCESS_FIXTURE_RULES.stock_units,
            "private_stores"=>true,"announced_cap"=>TRADE_SUCCESS_FIXTURE_RULES.displayed_cap,"normal_consent"=>true,
            "normal_LW_connected"=>false,"tasting_meals"=>fixture.meals),
        "counts"=>counts,"world_trade_counts"=>fixture.items["counts"],
        "before_stock"=>before_stock,"after_stock"=>trade_success_stock(fixture),
        "learning"=>LW.configured_trade_success_training_learning(fixture.states,fixture.relations,fixture.actors),
        "language"=>language,"pending_at_course_end"=>pending,
        "recall"=>trade_success_memory_report(before_states,fixture,course),
        "records"=>course["records"])
    (;fixture,course,timetable,before_states,before_stock,summary)
end

if abspath(PROGRAM_FILE)==@__FILE__
    destination=isempty(ARGS) ? joinpath(@__DIR__,"evidence/trade_success_local_20261207.json") : ARGS[1]
    println("Local configured trade course: A/B, finite cooked fish/fruit, private stores, actual tasting,")
    println("taught exchange words, 8 fixed role-swapped rounds; ordinary choices/consent; no reroll-until-success.")
    experiment=run_trade_success_local()
    mkpath(dirname(destination))
    open(io->JSON3.pretty(io,experiment.summary),destination,"w")
    println(JSON3.write((counts=experiment.summary["counts"],learning=experiment.summary["learning"],
        elapsed_seconds=experiment.summary["elapsed_seconds_including_first_call_compilation"],output=destination)))
end
