include("run.jl")

# Read the selected house plan before the short-range redirect and peer steering.
# Replay the ranking on the same observation. Never provide a door to the actor.
function trace_house_a(source)
    base=JSON3.read(read(source))
    geometry_file=joinpath(VILLAGE_OUTPUT,"geometry.json")
    geometry=JSON3.read(read(geometry_file))
    geometry_sha=bytes2hex(open(sha256,geometry_file))
    source_sha=bytes2hex(open(sha256,source))
    @assert source_sha==gradient_reference.source_sha==SPACE_REFERENCE.source_sha
    seed,mode,seconds=VILLAGE_SEED,VILLAGE_MODE,VILLAGE_SECONDS
    scene=merge(NamedTuple(base.scene),(village_geometry=geometry,))
    records=NamedTuple[]
    choices=NamedTuple[]
    function house(sec,a,plan,rows,obstacles,structures,w)
        a=="npc_a" && sec>=376 || return
        @assert plan["method"]=="personal_house_return"
        t=plan["house_target"]
        directions=map(rows) do r
            angle=LW.ANGLES[1+parse(Int,r["ref"])]
            viable=r["cost"]!==nothing && r["clear"]
            remaining=viable ? hypot(t["forward"]-cosd(angle),t["right"]-sind(angle)) : nothing
            (;angle,clear=r["clear"],cost=r["cost"],remaining)
        end
        chosen=LW.ANGLES[1+plan["direction"]]
        @assert argmin(d->d.remaining,filter(d->d.remaining!==nothing,directions)).angle==chosen
        refined=get(plan,"approach_angle",chosen)
        rho=get(plan,"rho_profile",nothing)
        # What did the rays contain, and what gaps would the general detector
        # return? This diagnostic never appends a candidate to the house plan.
        rays=[(angle=c["angle"],status=c["status"],distance=c["distance"]) for c in obstacles["samples"]]
        local_map=structures===nothing ? nothing : get(structures,"observation",nothing)
        current=local_map!==nothing && structures["source"]==get(obstacles,"source",nothing) && haskey(local_map,"rho")
        openings=current ? LW.rho_openings(local_map) : nothing
        potentials=NamedTuple[]
        if rho!==nothing
            @assert structures["source"]==get(obstacles,"source",nothing)
            clearance=2.0+.05*min(w.inventory[a],6)+.5*w.bodies[a].damage
            span=plan["approach_span"]
            field=LW.rho_local_field(structures["observation"];clearance,span)
            # Same offsets as rho_descent, independently checked against its winner.
            for offset in (0.,-11.25,11.25,-22.5,22.5,-33.75,33.75,-45.,45.)
                angle=chosen+offset
                v=LW.rho_local_potential(field,(span*sind(angle),span*cosd(angle)),chosen)
                push!(potentials,(;angle,v...))
            end
            @assert only(v.total for v in potentials if v.angle==refined)==plan["potential"].total
            @assert isapprox(minimum(v.total for v in potentials),plan["potential"].total;atol=1e-12)
        end
        push!(choices,(;sec,distance=t["distance"],center=rad2deg(atan(t["right"],t["forward"])),
            directions,chosen,rho,potentials,refined,rays,openings))
    end
    observer=merge(geometry_observer(base.scene,records,false),(;house))
    println((;seed,mode,seconds,source_sha,geometry_sha,actors=LW.IDS,condition="connected"))
    flush(stdout)
    sample=trust_outing((;scene,base.clock,base.config),seed,mode,seconds;observe_geometry=observer)
    raw=(;source_sha,seed,mode,seconds,sample...,geometry_sha)
    for (name,x) in (("connected",raw),("connected-views",records))
        @assert JSON3.write(x)*"\n"==read(joinpath(VILLAGE_OUTPUT,name*".json"),String)
    end
    @assert [c.sec for c in choices]==collect(379:599)
    trace=map(choices) do c
        peer=outing[].steering[(c.sec+1,"npc_a")]
        merge(c,(;peer))
    end
    write(joinpath(VILLAGE_OUTPUT,"house-a.json"),JSON3.write(trace)*"\n")
    println((steps=length(trace),refined=count(r->r.rho!==nothing,trace),replay="identical"))
end

if abspath(PROGRAM_FILE)==@__FILE__
    trace_house_a(ARGS[1])
end
