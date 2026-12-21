# Food acquisition audit. Instrument the disposable four-actor copy only.
include("life_probe_copy.jl")
const acquire_trace=Ref{IO}()
const acquire_seen=Ref{Any}(nothing)
const acquire_review=Ref{Any}(nothing)
const acquire_draw=Ref{Any}(nothing)
const acquire_samples=Dict{String,Any}()
const acquire_shadow=Ref(false)
const isolate_fishing_gate=length(ARGS)==3 && ARGS[3]=="without_fishing_gate"

function instrument_acquisition(root)
    if isolate_fishing_gate
        # Experimental copy only. Keep fishing sites/lessons, choice rules,
        # first-sighting rewards and actual action checks as in the original.
        day=joinpath(root,"src/lw/simulation/day.jl")
        source=read(day,String)
        gate="if mb_simulation && fishing_enabled && !(fishing_training &&"
        @assert length(findall(gate,source))==1
        write(day,replace(source,gate=>"if mb_simulation && !(fishing_training &&"))
    end
    path=joinpath(root,"src/lw/decision/acquisition.jl")
    code=read(path,String)
    for (anchor,change) in [
        "for v in visible;known[Int(v[\"ref\"])]=true;end" =>
            "Main.trace_sighting(known,visible,discovered,trial=get(state,\"active\",nothing))\n for v in visible;known[Int(v[\"ref\"])]=true;end",
        "if choice!==nothing && review===nothing" =>
            "Main.trace_review(choice,review,s)\n if choice!==nothing && review===nothing && !Main.acquire_shadow[]",
        "choice[\"ref\"]===nothing && return Any[]" =>
            "choice[\"ref\"]===nothing && return Main.trace_unbound()",
        "probabilities=relational_candidate_distribution(loop,rows,relation_keys);u=rand(loop.rng)" =>
            """probabilities=relational_candidate_distribution(loop,rows,relation_keys)
            Main.acquire_shadow[] && return Main.trace_comparison(rows,probabilities,visible,loop,anxiety)
            u=rand(loop.rng)""",
        "selected=copy(rows[index])" =>
            """Main.trace_draw(rows,probabilities,visible,loop,anxiety,u,index)
            selected=copy(rows[index])"""]
        @assert length(findall(anchor,code))==1
        code=replace(code,anchor=>change)
    end
    write(path,code)
end

load_life_probe([
    "food_targets=acquisition_targets!(mb_maps[a],food_targets,loops[a][\"food\"],now;" =>
        "Main.acquire_draw[]=nothing; Main.acquire_review[]=nothing; Main.acquire_seen[]=nothing",
    "camp_view=configured_camp_landmark ? configured_camp_landmark_view(" =>
        """if mb_simulation && !acorn_quest && !fishing_lesson_active && phase in ("orientation","exploration")
            Main.acquisition_row(a,now,phase,mb_maps[a],moves[a]["visible"],food_targets,loops[a]["food"],
                dropped["origins"],get(spec,:configured_routine_actions,true);home=home,
                anxiety=food_anxiety(get(mb_maps[a],"food_security",nothing)),committed_ref=committed,
                body=w.bodies[a],gut=guts===nothing ? nothing : guts[a],
                own_stock=foods===nothing ? nothing : shared_stores ? foods.shared : foods.personal[a],
                held=foods===nothing ? () : foods.inventory[a],fishing_available=!tool_blocked)
        end"""
];before_load="Main.instrument_acquisition(trial_root)\n")
include("life_continue.jl")

function trace_sighting(known,visible,discovered;trial)
    acquire_shadow[] && return
    acquire_seen[]=(;known=length(known),new_sites=count(v->!haskey(known,Int(v["ref"])),visible),
        first_new=discovered===nothing ? -1 : visible[discovered]["ref"],
        newly_near=count(v->v["distance"]<=1.25 && !haskey(known,Int(v["ref"])),visible),
        trial=trial===nothing ? "-" : trial["method"],elapsed=trial===nothing ? 0. : trial["elapsed"])
end
function trace_review(choice,review,state)
    acquire_shadow[] && return
    why=choice===nothing ? "unselected" : something(review,"retained")
    if choice===nothing
        acquire_review[]=(;why,unbound=false,center=0.,upper=0.,residual=0.,last_residual=0.,H=0.,base_H=0.)
        return
    end
    commitment=choice["execution"];band=commitment["time_forecast"]
    pressure=get(get(state["sites"],LW.acquisition_key(choice["technique"],choice["ref"]),LW.D()),"H",0.)
    acquire_review[]=(;why,unbound=false,center=band["center_seconds"],upper=band["upper_seconds"],
        residual=LW.time_forecast_residual(band,acquire_seen[].elapsed),
        last_residual=commitment["reviewed_residual"],H=pressure,base_H=commitment["pressure"])
end
function trace_unbound()
    acquire_review[]=merge(acquire_review[],(;unbound=true))
    Any[]
end
function trace_comparison(rows,probs,visible,loop,anxiety)
    candidates=map(rows,probs) do r,p
        parts=LW.method_score_parts(loop,r)
        i=findfirst(v->v["ref"]==r["ref"],visible)
        (;method=r["method"],distance=i===nothing ? nothing : visible[i]["distance"],
          seconds=r["seconds"],score=parts.score,probability=p,gradient=r["gradient"],
          waste=get(r,"expected_extra_waste",0.),sugar=get(get(r,"sugar_forecast",LW.D()),"penalty",0.),
          learned=parts.learned,penalty=parts.penalty)
    end
    (;anxiety,candidates)
end
function trace_draw(rows,probs,visible,loop,anxiety,u,index)
    ispickup(r)=r["technique"]=="pickup"
    near(r)=any(v->v["ref"]==r["ref"] && v["distance"]<=1.25,visible)
    acquire_draw[]=(;draw=true,pickups=count(ispickup,rows),p_pickup=sum((p for (r,p) in zip(rows,probs) if ispickup(r));init=0.),
        p_close=sum((p for (r,p) in zip(rows,probs) if ispickup(r) && near(r));init=0.),
        u,selected=rows[index]["method"])
end

function acquisition_row(a,now,phase,map,visible,targets,loop,origins,enabled;kwargs...)
    sec=mod(now÷1_000_000,DAY)
    sight=acquire_seen[];check=acquire_review[]
    draw=something(acquire_draw[],(;draw=false,pickups=0,p_pickup=0.,p_close=0.,u=-1.,selected="-"))
    state=map["acquisition"];choice=state["choice"]
    nearest=isempty(visible) ? nothing : argmin(v->v["distance"],visible)
    d=nearest===nothing ? Inf : nearest["distance"]
    row=merge((;actor=a,sec,phase,visible=length(visible),nearest=nearest===nothing ? -1 : nearest["ref"],d),
        sight,check,draw,(;technique=choice["technique"],selected_us=choice["selected_us"],
        target_count=length(targets),reward=get(get(state["methods"],"explore",LW.D()),"reward",0.)))
    io=acquire_trace[]
    position(io)==0 && println(io,join(keys(row),'\t'))
    println(io,join(values(row),'\t'))
    # Diagnostic only: compare once at the first close opportunity per actor
    # on an isolated copy. Stop before drawing or committing a decision.
    if phase=="exploration" && d<=1.25 && !isolate_fishing_gate && !haskey(acquire_samples,a)
        hypothetical=try
            acquire_shadow[]=true
            LW.acquisition_targets!(deepcopy(map),deepcopy(visible),deepcopy(loop),now;deepcopy(kwargs)...)
        finally
            acquire_shadow[]=false
        end
        routine=LW.configured_near_food(false,nearest,origins;enabled)
        acquire_samples[a]=(;row,hypothetical,if_nearest_admitted=routine)
    end
end

function audit_day(inputdir,output)
    ispath(output) && error("new directory required")
    ispath(output*".tsv") && error("new trace required")
    println("393 from 392. Remove fishing-site prerequisite on acquisition receipts: ",isolate_fishing_gate,
        ". Trace observed refs, review, actual candidates and target handoff. No additional draw.")
    open(output*".tsv","w") do io
        acquire_trace[]=io
        continue_life(joinpath(inputdir,"joined-392.jls"),joinpath(inputdir,"input.json"),output,1)
    end
    life_write(joinpath(output,"samples.json"),acquire_samples)
    life_write(joinpath(output,"gate.json"),(;isolate_fishing_gate))
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==2 || isolate_fishing_gate || error("life_acquisition_day.jl INPUT_DIR NEW_DIR [without_fishing_gate]")
    audit_day(ARGS[1],ARGS[2])
end
