# Isolate a visual cue from the other uses of worn ground, on disposable source only.
include("life_probe_copy.jl")
const WEAR_ARMS=("normal","no_scan","plain","no_dim_walk","frontier")
const wear_arm=Ref("normal")
const wear_rows=Dict{String,Any}()
const wear_trace=Ref{IO}()
const wear_removed=Ref(0)

function install_wear_mask(root)
    path=joinpath(root,"src/lw/perception/ground_pattern.jl")
    code=read(path,String)
    anchor="wear>=10 ? \"bare_ground\""
    @assert length(findall(anchor,code))==1
    # Keep the very same ground samples, weather, obstacle mask, wear and resistance.
    write(path,replace(code,anchor=>"Main.wear_arm[]==\"plain\" ? \"grass\" : "*anchor))
end
load_life_probe([
    # Keep the four historical diagnostic arms on pre-frontier scoring.
    "mb_search_frontier_project!(mb_maps[a],candidates,family,target,moves[a],now)" =>
        "Main.wear_arm[]==\"frontier\" &&",
    "route_review=mb_simulation ? mb_route_observer(mb_maps[a],now) : nothing" =>
        "phase==\"exploration\" && family==\"food\" && Main.wear_filter!(candidates)",
    "if haskey(plan,\"social_peer\")" =>
        "phase==\"exploration\" && family==\"food\" && Main.wear_choice(a,now,s,candidates,plan,w.positions[a],yaw[a],target,moves[a],mb_maps[a])",
    "island_life.observe_tick(tick_time,w,previous," =>
        "Main.wear_outcome(w,yaw,previous)"
];before_load="Main.install_wear_mask(trial_root)\n")
include("life_continue.jl")

wear_scan(p)=startswith(p["method"],"cue:surface:worn_ground:")
dim_walk(p)=startswith(p["method"],"cue:light:dim:") && p["action"]=="walk"
function wear_filter!(options)
    arm=wear_arm[]
    arm in ("no_scan","no_dim_walk") || return
    n=length(options)
    filter!(arm=="no_scan" ? !wear_scan : !dim_walk,options)
    @assert !isempty(options)
    wear_removed[]+=n-length(options)
end

function wear_choice(a,now,loop,options,plan,position,yaw,target,move,map)
    @assert !haskey(wear_rows,a) && loop.probabilistic
    probs=LW.method_distribution(loop,options)
    idx=only(findall(p->p["method"]==plan["method"],options))
    @assert probs[idx]≈plan["selection_probability"]
    n=0;mass=0.;move_mass=0.;band_mass=0.;peak=0.
    for (p,q) in zip(options,probs)
        if wear_scan(p)
            @assert p["action"]=="scan"
            n+=1;mass+=q;peak=max(peak,q)
        end
        p["action"] in ("walk","run") && (move_mass+=q)
        get(p,"question",nothing)=="ground_extension" && (band_mass+=q)
    end
    wear_arm[] in ("no_scan","plain") && @assert n==0
    wear_arm[]=="no_dim_walk" && @assert !any(dim_walk,options)
    parts=LW.method_score_parts(loop,options[idx])
    wear_rows[a]=(;actor=a,sec=mod(now÷1_000_000,DAY),x=position[1],z=position[2],yaw,
        method=plan["method"],action=plan["action"],question=get(plan,"question","-"),
        target=Int(target!==nothing),parent_H=loop.H,method_H=loop.methods[plan["method"]].H,
        learned=parts.learned,penalty=parts.penalty,score=parts.score,p=probs[idx],
        offered=length(options),worn=n,worn_mass=mass,peak,move_mass,band_mass,
        cue_angle=get(plan,"cue_angle",NaN),cue_distance=get(plan,"cue_distance",NaN))
    if wear_arm[]=="frontier"
        chosen=get(plan,"mb_search_resistance",LW.D())
        choice=get(map["acquisition"],"choice",nothing)
        terms=[p["mb_search_resistance"] for p in options if haskey(p,"mb_search_resistance")]
        adjusted=LW.relational_score_distribution([LW.method_score_parts(loop,p).score-
            (haskey(p,"mb_search_resistance") ? p["mb_search_resistance"]["bonus"]-p["mb_search_resistance"]["penalty"] : 0.) for p in options])
        wear_rows[a]=merge(wear_rows[a],(;priced=length(terms),penalized=count(t->t["effort"]>0,terms),
            visible=length(move["visible"]),near=count(v->v["distance"]<=1.25,move["visible"]),
            technique=choice===nothing ? "-" : choice["technique"],
            unknown=get(chosen,"unknown",0.),place_H=get(chosen,"effort",0.),
            bonus=get(chosen,"bonus",0.),loss=get(chosen,"penalty",0.),
            walk_prior=sum((q for (p,q) in zip(options,adjusted) if p["action"] in ("walk","run"));init=0.)))
    end
end
function wear_outcome(w,yaw,previous)
    for a in LW.IDS
        row=pop!(wear_rows,a,nothing)
        row===nothing && continue
        x2,z2=w.positions[a]
        sig=previous[a]
        actual=merge(row,(;x2,z2,yaw2=yaw[a],executed=sig[3],status=sig[5]))
        io=wear_trace[]
        position(io)==0 && println(io,join(keys(actual),'\t'))
        println(io,join(values(actual),'\t'))
    end
end

function wear_day(dir,day,output,arm)
    arm in WEAR_ARMS || error("unknown arm")
    ispath(output) && error("new directory required")
    wear_arm[]=arm;wear_removed[]=0
    arm=="frontier" && println("Unmasked LW, personal 2 LW search cells, live scene H. No extra draw.")
    arm!="frontier" && println("Historical wear experiment, frontier scoring disabled in the trial copy.")
    println("Diagnostic arm ",arm,". Food exploration only for no_scan (remove worn scans) ",
        "or no_dim_walk (remove dim light walks). Plain masks worn ground appearance only.")
    mkpath(dirname(output))
    ispath(output*".tsv") && error("new trace required")
    open(output*".tsv","w") do io
        wear_trace[]=io
        continue_life(joinpath(dir,"joined-$(day-1).jls"),joinpath(dir,"input.json"),output,1)
    end
    @assert isempty(wear_rows)
    life_write(joinpath(output,"arm.json"),(;arm,removed=wear_removed[]))
    println("Finished ",arm," removed ",wear_removed[]);flush(stdout)
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=4 || error("life_wear_day.jl INPUT_DIR DAY NEW_ROOT ARM ...")
    for arm in ARGS[4:end]
        wear_day(ARGS[1],parse(Int,ARGS[2]),joinpath(ARGS[3],arm),arm)
        GC.gc()
    end
end
