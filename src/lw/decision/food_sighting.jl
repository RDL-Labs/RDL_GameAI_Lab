# Per-actor observation memory. A source ref is a perceived identity, not an
# index to look up in the world. Old known_sources flags have no location.
function food_sightings(map)
 state=get(map,"acquisition",nothing)
 state===nothing ? nothing : get(state,"sightings",nothing)
end
function food_sighting_refs(map)
 seen=food_sightings(map)
 seen===nothing ? () : keys(seen)
end
function food_sighting_grid(map)
 r=get(map,"food_search_resistance",nothing)
 # There is no motion receipt during sleep or an idle pause. The local
 # pose survives the pause; after_us dates the last receipt, not the pose.
 r===nothing || !mb_search_resistance_enabled(map) ? nothing : get(r,"frontier",nothing)
end
food_sighting_located(map,row)=haskey(row,"right") && food_sighting_grid(map)!==nothing ||
    (haskey(row,"scene") && haskey(map["nodes"],row["scene"]))

function food_sighting_observe!(map,visible,now)
 isempty(visible) && return
 grid=food_sighting_grid(map)
 frame=get(map,"current_us",nothing)==now ? get(map,"current",nothing) : nothing
 scene=frame===nothing ? nothing : frame.key
 state=map["acquisition"]
 for v in visible
  get(v,"acquisition","pickup")=="pickup" || continue # A fishing spot is not a sighted fish.
  haskey(v,"forward") && haskey(v,"right") || continue
  ref=Int(v["ref"])
  seen=get!(() -> Dict{Int,Any}(),state,"sightings")
  row=get!(D,seen,ref)
  row["observed_us"]=now
  row["appearance"]=get(v,"appearance",nothing)
  # A continuous look updates the same estimate, never the strength of a
  # successful route. Keep the last usable viewpoint across missing frames.
  if scene!==nothing && haskey(map["nodes"],scene)
   row["scene"]=scene
   row["view_distance"]=v["distance"]
  end
  if grid!==nothing
   sn,cs=sincosd(grid["heading"])
   row["right"]=grid["right"]+v["forward"]*sn+v["right"]*cs
   row["forward"]=grid["forward"]+v["forward"]*cs-v["right"]*sn
  end
 end
end

# Invert only the actor's own movement receipts. No live target, visibility,
# stock, pickup or arrival is inferred, even at zero estimated distance.
function food_sighting_offset(grid,row)
 (grid===nothing || !haskey(row,"right")) && return nothing
 dr=row["right"]-grid["right"];df=row["forward"]-grid["forward"]
 sn,cs=sincosd(grid["heading"])
 (right=dr*cs-df*sn,forward=df*cs+dr*sn)
end
function acquisition_choice(map)
 state=get(map,"acquisition",nothing)
 state===nothing ? nothing : get(state,"choice",nothing)
end
function selected_food_sighting(map,choice=acquisition_choice(map))
 seen=food_sightings(map)
 seen===nothing && return nothing
 (choice===nothing || get(choice,"technique",nothing)!="pickup") && return nothing
 ref=get(choice,"ref",nothing)
 row=get(seen,ref,nothing)
 row!==nothing && food_sighting_located(map,row) ? row : nothing
end
function food_sighting_viewpoint(map)
 row=selected_food_sighting(map)
 row===nothing ? nothing : get(row,"scene",nothing)
end

# A path back to the viewpoint can end several walking steps short of food.
# Freeze this gap with the other route costs. No unobserved edges are added.
function food_viewpoint_approach(map,path)
 isempty(path) && return 0
 row=selected_food_sighting(map)
 (row===nothing || !haskey(row,"scene") || row["view_distance"]<=1.25) && return 0
 edge=get(map["edges"],last(path),nothing)
 (edge===nothing || edge["to"]!=row["scene"]) && return 0
 Int(mb_travel_seconds(row["view_distance"]))
end

# Orient plain steps and visible landmarks toward the selected food memory.
# A learned path already priced for that goal keeps its own evidence.
function food_sighting_bearing(map)
 row=selected_food_sighting(map)
 row===nothing && return
 arrival=get(map,"goal_arrival",nothing)
 arrival!==nothing && arrival["food"]["mode"]=="approach" && return
 offset=food_sighting_offset(food_sighting_grid(map),row)
 (offset===nothing || hypot(offset.right,offset.forward)<=1.25) && return
 atan(offset.right,offset.forward)
end
food_sighting_gain(angle,bearing)=FOOD_SIGHTING_RULES.confidence*cos(angle-deg2rad(bearing))
function food_sighting_project!(map,options;angle=food_sighting_bearing(map))
 angle===nothing && return
 for p in options
  p["action"]=="walk" || continue
  haskey(p,"mb_goal_cue") && continue
  bearing=if haskey(p,"cue_kind") || (haskey(p,"landmark_color") && get(p,"route",nothing)===nothing)
   p["steering_angle"]
  elseif !haskey(p,"method") || startswith(p["method"],"step_")
   # A plain movement row can also be evaluated before method registration.
   ANGLES[p["direction"]+1]
  else
   continue
  end
  p["priority"]+=food_sighting_gain(angle,bearing)
 end
end
