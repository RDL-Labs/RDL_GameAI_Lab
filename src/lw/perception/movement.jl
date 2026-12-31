include("../../perception/load.jl")
isdefined(@__MODULE__, :LocalLightingField) || include("local_lighting.jl")
# Existing inclusive daylight range for food points, in LW units.
const FOOD_VISUAL_RANGE=12.
food_point(f)=(Float64(f.x),Float64(f.z))
prepare_food_points(food)=NTuple{2,Float64}[food_point(f) for f in food]

function food_segment_clear(origin,point,site,obstacles)
    trunk=get(site,:target_trunk,nothing)
    !any(o->o!==trunk && segment_hit(origin,point,o,0.),obstacles)
end

function visible_food_sites(origin,heading,food,stock,visual_obstacles,known_food_sites,illumination,lighting,food_points)
    s,c=sincos(deg2rad(heading));visible=Any[];empty_sites=Int[]
    ambient_food_range=FOOD_VISUAL_RANGE*AmbientVision.range_factor(:human,illumination)
    # A lit target can be seen beyond the ambient range. Keep a rounding
    # margin here and let the original rotated distance decide at the edge.
    reach=lighting===nothing ? ambient_food_range : FOOD_VISUAL_RANGE
    reach_squared=(reach*(1+sqrt(eps(Float64))))^2
    for j in eachindex(food)
        point=food_points===nothing ? food_point(food[j]) : food_points[j]
        dx,dz=point[1]-origin[1],point[2]-origin[2]
        dx*dx+dz*dz<=reach_squared || continue
        forward,right=dx*s+dz*c,dx*c-dz*s
        forward>=0 || continue
        distance=hypot(forward,right)
        food_visual_range=lighting===nothing || distance<=ambient_food_range ? ambient_food_range :
            local_visual_range(lighting,point,illumination,FOOD_VISUAL_RANGE)
        distance<=food_visual_range || continue
        f=food[j]
        fishing=get(f,:acquisition,"pickup")=="fishing"
        # Confirm absence only within both the close inspection radius and the
        # current visual range. An unseen known site is unknown, not empty.
        if !fishing && stock[j]==0 && j-1 in known_food_sites && distance<=1.25 && food_segment_clear(origin,point,f,visual_obstacles)
            push!(empty_sites,j-1)
        end
        if (fishing || stock[j]>0) && food_segment_clear(origin,point,f,visual_obstacles)
            push!(visible,D("ref"=>j-1,"forward"=>forward,"right"=>right,"distance"=>distance,
                "appearance"=>hasproperty(f,:appearance) ? f.appearance : "brown_capped_ovoid","condition"=>get(f,:condition,0)))
            fishing && (last(visible)["acquisition"]="fishing")
        end
    end
    coverage=length(visible)>5 ? "partial" : "complete"
    sort!(visible,by=v->(v["distance"],v["ref"]));resize!(visible,min(5,length(visible)))
    visible,empty_sites,coverage
end

function perceive_movement(w,actor,yaw,food,stock;resistance_at=p->1.5,run_resistance_at=resistance_at,running=false,visual_obstacles=w.obstacles,known_food_sites=(),illumination=AmbientVision.illumination(w.seconds),lighting=nothing,food_points=nothing,physical_obstacles=w.obstacles)
    origin=w.positions[actor]
    visible,empty_sites,coverage=visible_food_sites(origin,yaw[actor],food,stock,visual_obstacles,known_food_sites,illumination,lighting,food_points)
    b=w.bodies[actor];surface=Any[];walks=NamedTuple[];runs=NamedTuple[]
    for (j,angle) in enumerate(ANGLES)
        theta=deg2rad(yaw[actor]+angle);endpoint=(origin[1]+sin(theta),origin[2]+cos(theta))
        clear=movement_clear(w,origin,endpoint,resistance_at,physical_obstacles)
        push!(surface,D("direction_deg"=>angle,"status"=>clear ? "sampled" : "blocked",
            "height_delta"=>clear ? 0. : nothing))
        midpoint=(origin[1]+sin(theta)*.25*(1-b.damage),origin[2]+cos(theta)*.25*(1-b.damage))
        push!(walks,(ref=string(j-1),angle=angle,clear=clear,resistance=resistance_at(midpoint)))
    end
    if running
        for (j,angle) in enumerate(ANGLES)
            theta=deg2rad(yaw[actor]+angle);distance=1.5*(1-b.damage)
            endpoint=(origin[1]+sin(theta)*distance,origin[2]+cos(theta)*distance)
            midpoint=((origin[1]+endpoint[1])/2,(origin[2]+endpoint[2])/2)
            clear=movement_clear(w,origin,endpoint,run_resistance_at,physical_obstacles)
            push!(runs,(ref=string(j-1),clear=clear,resistance=run_resistance_at(midpoint)))
        end
    end
    (body=b,load=w.inventory[actor],visible=visible,empty_sites=empty_sites,coverage=coverage,surface=surface,walks=walks,runs=runs)
end
