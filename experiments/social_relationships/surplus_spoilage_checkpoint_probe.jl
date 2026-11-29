# Observer-local function probe, not a new world run. The two conditions share
# checkpoint body/gut, inventory, clock, and learned MB. Only the after condition's
# food_conditions.storage is replaced with the prior actual-disposal evidence.
# Counterfactual additions below are stock-array probes, never actual acquisitions
# or an announced sale. The current seller forecast is overlaid explicitly;
# each arm uses the same owner-known foods and conditional payment hypotheses.
using JSON3, Serialization, SHA, Test

length(ARGS)==4 || error("usage: surplus_spoilage_checkpoint_probe.jl BASE LOSS_ARTIFACT OUTPUT EVIDENCE_JSON")
const probe_base=abspath(ARGS[1])
const probe_loss=abspath(ARGS[2])
const probe_output=abspath(ARGS[3])
const probe_evidence_path=abspath(ARGS[4])
ispath(probe_output) && error("fresh output required")
ispath(probe_evidence_path) && error("fresh evidence path required; preserve historical evidence")
mkpath(probe_output)
cp(joinpath(probe_base,"source"),joinpath(probe_output,"source"))
const probe_source=joinpath(probe_output,"source/src")
function probe_hash(root)
    paths=sort([joinpath(folder,name) for (folder,_,names) in walkdir(root) for name in names if endswith(name,".jl")])
    bytes2hex(sha256(join([relpath(path,root)*":"*bytes2hex(sha256(read(path))) for path in paths],"\n")))
end
const probe_original_code=probe_hash(probe_source)
const probe_overlays=["lw/configured_paths/camp_surplus_local.jl","lw/decision/sale_outlook.jl"]
for relative_path in probe_overlays
    cp(joinpath(@__DIR__,"../../src",relative_path),joinpath(probe_source,relative_path);force=true)
end
include(joinpath(probe_output,"source/integrations/lightweight_julia/native.jl"))
@assert Tuple(IDS)==("npc_a","npc_b","npc_c","npc_d")
const probe_input=JSON3.read(read(joinpath(probe_base,"input.json"),String),Dict{String,Any})
const probe_identity=deepcopy(probe_input)
delete!(probe_identity["config"],"days")
const probe_day_us=Int(probe_input["clock"]["day_us"])
const probe_facilities=food_facilities(JSON3.read(read(joinpath(probe_base,"input.json"),String)).scene)

function probe_condition(actor_input,learned_storage,now,added_kind)
    owner=deepcopy(actor_input)
    map=owner.map
    learned_storage===nothing || (map["food_conditions"]["storage"]=deepcopy(learned_storage))
    added_kind==0 || (owner.stock[added_kind]+=1)
    map["food_clock"]=(now=now,day_us=probe_day_us)
    security=food_security_for!(map,owner.relation)
    # Both representations of the owner's forecast must refresh at the same
    # instant. Otherwise a cached stock model would hide the storage difference.
    security["next_us"]=0
    security["stock_outlook_next_us"]=0
    physical_before=(body=bodydict(owner.body),gut=digestion_snapshot(owner.gut))
    food_security_update!(security,map,owner.body,owner.gut,owner.stock,owner.held,
        owner.metabolic_loss,now,probe_day_us;target=nothing)
    kitchen=(actor=owner.incidental["actor"],foods=owner.foods,facilities=probe_facilities,
        position=owner.position,processing=get(probe_input["scene"],"food_processing",false))
    candidates=configured_surplus_candidates(map,owner.body,owner.gut,owner.stock;
        state=owner.incidental,relation=owner.relation,kitchen,items=owner.items)
    recalled=trade_request_recall(map)
    known_for_sale=sale_known_foods(map,owner.incidental)
    valuation=trade_valuation_context(owner.body,owner.gut,security,D(),nothing)
    diagnostics=Any[]
    for kind in RDLBody.FOOD_KIND_IDS
        has_stock=owner.stock[kind]>=CAMP_TRADE_CALL_RULES.offered_quantity
        edible=RDLBody.food_edible(kind)
        remembered=kind in recalled
        known=kind in known_for_sale
        unconditional=nothing
        weight=nothing
        # Keep the old food-only, uncompensated removal diagnostic separate from
        # the actual selected conditional sale row and its use-value correction.
        if has_stock
            given=copy(owner.stock);given[kind]-=CAMP_TRADE_CALL_RULES.offered_quantity
            weight=food_trade_weight(owner.body,owner.gut,kind;map)
            material=weight*(log1p(given[kind])-log1p(owner.stock[kind]))
            unconditional=trade_compound_gradient(owner.stock,given,material,valuation)
        end
        selected=findfirst(row->row["kind"]==kind,candidates)
        sale=selected===nothing ? nothing : candidates[selected]
        reason=!known ? "not_known_for_sale" : !has_stock ? "insufficient_stock" : sale===nothing ? "no_positive_conditional_candidate" : "eligible"
        push!(diagnostics,D("kind"=>kind,"label"=>RDLBody.FOOD_KIND_LABELS[kind],"count"=>owner.stock[kind],
            "recalled_for_meal_trade"=>remembered,"known_for_sale"=>known,"edible"=>edible,"candidate"=>sale!==nothing,
            "reason"=>reason,"legacy_food_only_weight"=>weight,"unconditional_give_gradient"=>unconditional,
            "sale_candidate"=>sale,"gradient"=>sale===nothing ? nothing : sale["gradient"],
            "payment_hypotheses"=>known && has_stock ? sale_payment_hypotheses(map,owner.incidental,kind,CAMP_TRADE_CALL_RULES.offered_quantity,owner.stock) : Any[]))
    end
    @testset "local valuation contracts" begin
        @test get(map,"trade_stock_outlook",false)
        @test security["stock_outlook"]!==nothing
        @test physical_before.body==bodydict(owner.body)
        @test physical_before.gut==digestion_snapshot(owner.gut)
        @test [row["kind"] for row in candidates]==[row["kind"] for row in diagnostics if row["reason"]=="eligible"]
        @test all(row["kind"] in known_for_sale && row["forecast_stage"]=="conditional_agreement" && !row["payment_observed"] for row in candidates)
        @test all(row["gradient"]===nothing || row["gradient"]["waste_relief"]==0 for row in diagnostics)
    end
    D("stock"=>copy(owner.stock),"held"=>copy(owner.held),"recalled"=>recalled,"known_for_sale"=>known_for_sale,
        "storage"=>deepcopy(map["food_conditions"]["storage"]),
        "survival_next_day"=>D(string(kind)=>food_storage_survival(map,kind,1) for kind in (5,7,8)),
        "security"=>D(key=>deepcopy(security[key]) for key in ("required","supplied","H","expiry","stock_outlook","rate","estimate")),
        "candidate_count"=>length(candidates),"candidates"=>candidates,"diagnostics"=>diagnostics)
end

function probe_checkpoint(checkpoint_day,actor)
    checkpoint_path=joinpath(probe_base,"checkpoints/day-"*lpad(string(checkpoint_day),3,'0')*".jls")
    saved=checkpoint_load(checkpoint_path,probe_identity,probe_original_code,checkpoint_day+1)
    audit_path=joinpath(probe_loss,"changed/day-"*lpad(string(checkpoint_day+1),3,'0')*"/audit.json")
    audit=JSON3.read(read(audit_path,String),Dict{String,Any})
    learned_storage=audit["after"]["actors"][actor]["food_conditions"]["storage"]
    actor_input=(map=saved.state[:mb_maps][actor],body=saved.state[:w].bodies[actor],
        gut=saved.state[:guts][actor],stock=saved.state[:foods].personal[actor],
        held=saved.state[:foods].inventory[actor],relation=saved.state[:relations][actor],
        incidental=saved.state[:incidental_items][actor],foods=saved.state[:foods],items=saved.state[:items],position=saved.state[:w].positions[actor],
        metabolic_loss=saved.state[:metabolism][actor])
    # Last simulated tick in the checkpoint day; no expiry or other world update.
    now=checkpoint_day*probe_day_us-1_000_000
    scenarios=Any[]
    for (label,added_kind) in (("actual_checkpoint_stock",0),("counterfactual_next_raw_fish_plus_one",5),("counterfactual_next_cooked_fish_plus_one",7))
        before=probe_condition(actor_input,nothing,now,added_kind)
        after=probe_condition(actor_input,learned_storage,now,added_kind)
        @testset "storage-only contrast" begin
            @test before["stock"]==after["stock"]
            @test before["held"]==after["held"]
            @test before["recalled"]==after["recalled"]
            @test after["survival_next_day"]["5"]<before["survival_next_day"]["5"]
            @test after["survival_next_day"]["7"]==before["survival_next_day"]["7"]
            @test after["survival_next_day"]["8"]==before["survival_next_day"]["8"]
            @test after["security"]["expiry"]["capacity"]==before["security"]["expiry"]["capacity"]
        end
        push!(scenarios,D("scenario"=>label,"added_kind"=>added_kind,"added_quantity"=>Int(added_kind!=0),
            "before"=>before,"after"=>after))
    end
    D("checkpoint_day"=>checkpoint_day,"actor"=>actor,"probe_us"=>now,
        "original_checkpoint_sha256"=>bytes2hex(sha256(read(checkpoint_path))),
        "learning_artifact"=>audit_path,"learning_artifact_sha256"=>bytes2hex(sha256(read(audit_path))),
        "body"=>bodydict(actor_input.body),"gut"=>actor_input.gut.gut,"scenarios"=>scenarios)
end

const probe_rows=Any[]
const probe_timing=@timed for (checkpoint_day,actor) in ((18,"npc_a"),(22,"npc_b"),(26,"npc_a"))
    push!(probe_rows,probe_checkpoint(checkpoint_day,actor))
    println(JSON3.write(D("checkpoint_day"=>checkpoint_day,"actor"=>actor,
        "scenarios"=>[D("scenario"=>row["scenario"],"before_candidates"=>row["before"]["candidate_count"],
            "after_candidates"=>row["after"]["candidate_count"],"raw_survival_before"=>row["before"]["survival_next_day"]["5"],
            "raw_survival_after"=>row["after"]["survival_next_day"]["5"]) for row in last(probe_rows)["scenarios"]])))
    flush(stdout);GC.gc()
end
const probe_report=D("experiment"=>"surplus-spoilage-checkpoint-probe","base"=>probe_base,"output"=>probe_output,
    "scope"=>"Function-only contrast; no tick replay, acquisition, announcement, buyer or exchange.",
    "clock"=>"Final simulated tick of checkpoint day, identical in both conditions; no world expiry applied.",
    "contrast"=>"After overlays food_conditions.storage only from actual disposal replay; all other checkpoint memory/body/gut/inventory held equal. Both food security and stock outlook caches explicitly refreshed.",
    "counterfactual"=>"Add exactly one raw fish or one cooked fish to a copied personal stock array. The two additions are separate scenarios, not sequential processing.",
    "limitations"=>["Raw fish may enter through owner observations or exchange memory; food_edible is recorded, not an admission gate.","Raw-fish storage experience is not propagated to cooked/salted-fish storage.","Stock-outlook already includes retention, so separate waste_relief remains zero.","Requested payment is conditional on agreement, not observed buyer stock or guaranteed income.","unconditional_give_gradient is the legacy food-only removal diagnostic without compensation/use correction; gradient and sale_candidate report the actual selected sale forecast."],
    "source"=>D("original_code"=>probe_original_code,"probe_code"=>checkpoint_code_hash(),"overlay_files"=>probe_overlays,"ids"=>collect(IDS)),
    "elapsed_seconds_including_compilation"=>probe_timing.time,"cases"=>probe_rows)
mkpath(dirname(probe_evidence_path))
write(probe_evidence_path,JSON3.write(probe_report))
write(joinpath(probe_output,"completed.json"),JSON3.write(D("cases"=>length(probe_rows),"scenarios"=>9,"conditions"=>18,"seconds"=>probe_timing.time,"evidence"=>probe_evidence_path)))
cp(@__FILE__,joinpath(probe_output,"runner.jl"))
