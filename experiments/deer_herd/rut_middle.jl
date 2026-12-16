# Local midpoint experiment. Keep the original crossing and RNG, then move
# only the unintroduced stag to the half-length point of the frozen trail.
include("rut_time.jl")

# Measure both the first cell and one full smell radius. A trial that never
# gets that far stays undecided. The axis is for scoring only.
const MIDPOINT=(near=Deer.DEER_SCENT.cell,far=Deer.DEER_SCENT.radius)
const MID_ARMS=(:off,:spatial,:timed,:reversed,:equal,:spatial_reversed)
# Matched diagnostic line centered on the crossing lane. One mark every
# cell, with the age difference of a doe crossing that cell at escape speed.
const LINE=(origin=((RUT_TRIAL.west+RUT_TRIAL.east)/2,0.),cells=5,
    spacing=Deer.DEER_SCENT.cell,seconds=round(Int,Deer.DEER_SCENT.cell/Deer.BODY.flee_speed),
    centre_tick=RUT_TRIAL.entry÷2)

function trail_geometry(marks)
    points=sort!(collect(values(marks));by=m->m.tick)
    @assert all(m->m.strength==1.,points)
    arcs=cumsum(vcat(0.,[Deer.distance(points[j-1].point,points[j].point) for j in 2:length(points)]))
    half=arcs[end]/2
    @assert half>MIDPOINT.far
    function along(s)
        j=searchsortedfirst(arcs,s)
        t=(s-arcs[j-1])/(arcs[j]-arcs[j-1])
        (1-t).*points[j-1].point.+t.*points[j].point
    end
    origin=along(half)
    axis=Deer.unit((along(half+MIDPOINT.far).-along(half-MIDPOINT.far))...)
    (;origin,axis,span=arcs[end])
end

projected(p,g)=sum((p.-g.origin).*g.axis)

function middle_crossing(seed,sign_x)
    cfg=RUT_TRIAL
    initial=crossing(seed,sign_x)
    herd=initial.herd
    a=herd.animals
    i=cfg.stag
    g=trail_geometry(initial.rut.marks)
    @assert H.clear(herd.world,g.origin,g.origin,herd.obstacle_grid)
    @assert g.axis[1]*sign_x>0
    @assert iszero(a.distance[i]) && iszero(a.previous_cell[i])
    a.x[i],a.z[i]=g.origin
    a.current_cell[i]=H.cell(herd.world,g.origin...)
    gap=minimum(Deer.distance(g.origin,Deer.position(a,j)) for j in cfg.group)
    visible=Deer.observe(herd,i,nothing,1.).nearby
    eligible=gap>Deer.SENSE.companion_range && visible==0 && !any(herd.calling)
    # Check which sides can initially contribute after personal adaptation.
    local_marks=[m for m in values(initial.rut.marks) if
        Deer.DEER_SCENT.inspected<Deer.distance(g.origin,m.point)<Deer.DEER_SCENT.radius]
    forward=count(m->projected(m.point,g)>0,local_marks)
    backward=count(m->projected(m.point,g)<0,local_marks)
    facing=sum((cos(a.heading[i]),sin(a.heading[i])).*g.axis)
    info=(;seed,sign_x,g...,gap,visible,eligible,forward,backward,facing)
    (;initial=merge(initial,(;gap,eligible)),info)
end

# The same ground and same stag face both versions. Only the clock labels
# on the marks differ. No grazing, alarm or visual evidence from other deer.
function symmetric_line(seed;uniform=false)
    cfg=RUT_TRIAL
    herd=Deer.build(deer_scene(cfg.side),[LINE.origin],[0];seed,
        habitat_seed=cfg.habitat_seed,indexed=true,collective_walk=true)
    herd.tick=cfg.entry
    if uniform
        # Only level the initial grass stock/capacity on cells growing
        # grass. Keep terrain, obstacles, body, gaze and random draws.
        w=herd.world
        level=w.capacity[herd.animals.current_cell[1]]
        @assert level>0
        w.capacity[w.capacity.>0].=level
        w.grass.=w.capacity
        w.initial=sum(w.grass)
    end
    marks=Deer.RutMarks()
    for k in -LINE.cells:LINE.cells
        p=LINE.origin.+(k*LINE.spacing,0.)
        @assert H.clear(herd.world,p,p,herd.obstacle_grid)
        Deer.leave_rut_mark!(marks,p,1.,LINE.centre_tick+k*LINE.seconds)
    end
    @assert length(marks)==2*LINE.cells+1
    (;herd,marks,info=(;seed,origin=LINE.origin,axis=(1.,0.),facing=cos(herd.animals.heading[1]),
        uniform,start_grass=herd.world.grass[herd.animals.current_cell[1]]))
end

function set_age_control!(marks,arm)
    if arm in (:reversed,:spatial_reversed)
        old_ticks=sort([m.tick for m in values(marks)])
        reverse_ages!(marks)
        @assert old_ticks==sort([m.tick for m in values(marks)])
    elseif arm==:equal
        tick=round(Int,sum(m.tick for m in values(marks))/length(marks))
        for (cell,m) in marks
            marks[cell]=Deer.RutMark(m.point,m.strength,tick)
        end
    end
end

# One arm lasts the full observation window, even if the first foray
# ends immediately. The axis and gate crossings are never inputs to step!.
function probe_middle(ground,marks,info,arm,i)
    herd=deepcopy(ground)
    herd.alive .= false
    herd.alive[i]=true
    @assert !any(herd.calling)
    temporal=arm in (:timed,:reversed,:equal)
    rut=nothing
    if arm!=:off
        rut=Deer.configured_deer_rut(herd;stags=(i=>1.,),temporal)
        merge!(rut.marks,marks)
        set_age_control!(rut.marks,arm)
    end
    near=far=0
    at_far=nothing
    on_trail=false
    trend_before_far=false
    for second in 1:RUT_TRIAL.window
        obs=Deer.step!(herd;rut,flight_mode=:sync)
        @assert obs[i].nearby==0 && obs[i].heard==0 && herd.alive[i]
        far==0 || continue
        if rut!==nothing && herd.moved[i]
            nose=rut.noses[i]
            trend_before_far |= nose.cue.signal>0 && nose.sample!==nothing && hypot(nose.sample.trend...)>0
        end
        point=Deer.position(herd.animals,i)
        along=projected(point,info)
        if near==0 && abs(along)>=MIDPOINT.near
            near=Int(sign(along))
        end
        if abs(along)>=MIDPOINT.far
            far=Int(sign(along))
            at_far=second
            on_trail=any(m->Deer.distance(point,m.point)<Deer.DEER_SCENT.radius,values(marks))
        end
    end
    @assert herd.world.initial+herd.world.grown≈sum(herd.world.grass)+herd.world.eaten
    @assert sum(herd.animals.consumed)≈herd.world.eaten
    (;arm,near,far,at_far,on_trail,trend_before_far),herd.rng
end

function run_probes(herd,marks,info,i)
    rows=NamedTuple[]
    control_rng=nothing
    for arm in MID_ARMS
        row,rng=probe_middle(herd,marks,info,arm,i)
        if control_rng===nothing
            control_rng=rng
        else
            @assert control_rng==rng
        end
        push!(rows,row)
    end
    rows
end

function live_probe(initial)
    initial.eligible || return nothing
    runs=NamedTuple[]
    control_rng=nothing
    for arm in MID_ARMS
        ground=deepcopy(initial)
        set_age_control!(ground.rut.marks,arm)
        row,rng=follow_trail(ground,arm==:off ? :off : :trail;temporal=arm in (:timed,:reversed,:equal))
        if control_rng===nothing
            control_rng=rng
        else
            @assert control_rng==rng
        end
        push!(runs,(;arm,row.first_seen,row.first_group))
    end
    runs
end

function summarize_middle(rows)
    map(enumerate(MID_ARMS)) do (j,arm)
        runs=[r.probes[j] for r in rows]
        @assert all(v->v.arm==arm,runs)
        (;arm,n=length(runs),toward=count(v->v.far==1,runs),away=count(v->v.far== -1,runs),
            undecided=count(v->v.far==0,runs),near_toward=count(v->v.near==1,runs),
            near_away=count(v->v.near== -1,runs),on_trail=count(v->v.on_trail,runs))
    end
end

function run_middle(out)
    cfg=RUT_TRIAL
    println("Deer midpoint | ",cfg," | ",MIDPOINT," | ",MID_ARMS,
        " | original preparation only, no new deposits | scent only: stag alone",
        " | live: 3 does beyond visual range | diagnostic line ",LINE,
        " | same line with uniform initial grass on productive cells")
    trials=NamedTuple[]
    symmetric=NamedTuple[]
    uniform=NamedTuple[]
    for seed in cfg.habitat_seed:cfg.habitat_seed+cfg.seeds-1
        for sign_x in (1,-1)
            start=middle_crossing(seed,sign_x)
            initial,info=start.initial,start.info
            probes=run_probes(initial.herd,initial.rut.marks,info,cfg.stag)
            push!(trials,(;info,probes,live=live_probe(initial)))
        end
        line=symmetric_line(seed)
        probes=run_probes(line.herd,line.marks,line.info,1)
        push!(symmetric,(;line.info,probes))
        flat=symmetric_line(seed;uniform=true)
        @assert flat.herd.rng==line.herd.rng && flat.info.facing==line.info.facing
        flat_probes=run_probes(flat.herd,flat.marks,flat.info,1)
        push!(uniform,(info=flat.info,probes=flat_probes))
    end
    both=filter(t->t.info.forward>0 && t.info.backward>0,trials)
    summary=(;all=summarize_middle(trials),both=summarize_middle(both),line=summarize_middle(symmetric),
             uniform=summarize_middle(uniform))
    for (condition,rows) in pairs(summary)
        println(condition)
        foreach(println,rows)
    end
    eligible=filter(t->t.info.eligible,trials)
    println("live ",length(eligible)," | groups ",[count(t->t.live[j].first_group!==nothing,eligible) for j in eachindex(MID_ARMS)])
    mkpath(out)
    write(joinpath(out,"results.json"),JSON3.write((;config=cfg,midpoint=MIDPOINT,line=LINE,
        scent=Deer.DEER_SCENT,time=Deer.DEER_SCENT_TIME,summary,trials,symmetric,uniform)))
end

if abspath(PROGRAM_FILE)==@__FILE__
    run_middle(isempty(ARGS) ? joinpath(@__DIR__,"../../outputs/deer-rut-middle") : only(ARGS))
end
