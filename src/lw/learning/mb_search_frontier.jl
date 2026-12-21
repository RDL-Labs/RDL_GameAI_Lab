# The origin and zero heading are arbitrary for each actor. Only proprioceptive
# receipts move this estimate. An older save starts with no spatial bindings.
function mb_search_frontier!(r)
 get!(() -> D("right"=>0.,"forward"=>0.,"heading"=>0.,"cells"=>D(),
     "order"=>String[],"after_us"=>nothing,"pending"=>nothing),r,"frontier")
end
function mb_search_frontier_step!(s,receipt,plan)
 mb_search_resistance_enabled(s) || return
 grid=mb_search_frontier!(mb_search_resistance_state!(s))
 grid["after_us"]==receipt["after_us"] && return
 sn,cs=sincosd(grid["heading"])
 grid["right"]+=receipt["forward"]*sn+receipt["right"]*cs
 grid["forward"]+=receipt["forward"]*cs-receipt["right"]*sn
 grid["heading"]=wrap_angle(grid["heading"]+receipt["yaw"])
 grid["after_us"]=receipt["after_us"]
 action=receipt["action"]
 searched=haskey(plan,"mb_search_resistance") && get(plan,"purpose_family",nothing)=="food" &&
     receipt["status"]=="performed" && action==plan["action"] &&
     (action=="scan" || hypot(receipt["forward"],receipt["right"])>0)
 grid["pending"]=searched ? action : nothing
end
function mb_search_cell(grid,angle=0.,span=0.)
 sn,cs=sincosd(grid["heading"]+angle)
 width=SEARCH_FRONTIER_RULES.cell_lw
 string(round(Int,(grid["right"]+span*sn)/width),",",round(Int,(grid["forward"]+span*cs)/width))
end

# Keep only coverage and a binding to the observed scene. H is read live
# from that scene, never copied into a second residual ledger.
function mb_search_frontier_observe!(s,move,obs,now,rho)
 r=get(s,"food_search_resistance",nothing)
 (r===nothing || !haskey(r,"frontier") || s["current_us"]!=now) && return
 grid=r["frontier"];action=grid["pending"]
 (action===nothing || grid["after_us"]!=now) && return
 grid["pending"]=nothing
 haskey(move,"food_coverage") || return
 key=mb_search_cell(grid);cells=grid["cells"]
 if !haskey(cells,key)
  length(cells)>=SEARCH_FRONTIER_RULES.max_cells && delete!(cells,popfirst!(grid["order"]))
  push!(grid["order"],key)
  cells[key]=D("seen"=>0.,"scene"=>nothing)
 end
 cell=cells[key]
 cell["seen"]+=mb_search_quality(move,obs,rho,action)
 frame=s["current"]
 if frame!==nothing && haskey(s["nodes"],frame.key)
  cell["scene"]=frame.key
 elseif any(v->get(v,"acquisition","pickup")!="fishing",move["visible"])
  cell["scene"]=nothing # A positive observation supersedes the old local absence.
 end
end

function mb_search_frontier_project!(s,options,family,target,move,now)
 (family=="food" && target===nothing && mb_search_resistance_enabled(s) &&
     s["current_us"]==now && haskey(move,"food_coverage")) || return options
 acquisition=get(s,"acquisition",nothing)
 choice=acquisition===nothing ? nothing : acquisition["choice"]
 (choice!==nothing && choice["technique"]=="explore") || return options
 arrival=get(s,"goal_arrival",nothing)
 arrival!==nothing && arrival["food"]["mode"]=="approach" && return options
 r=mb_search_resistance_state!(s);grid=mb_search_frontier!(r);frame=s["current"]
 for p in options
  action=p["action"]
  action in ("walk","run","scan") || continue
  (haskey(p,"mb_search_resistance") || haskey(p,"food_ref") || get(p,"cue_kind",nothing)=="food" ||
   haskey(p,"social_peer") || haskey(p,"mb_route") || haskey(p,"mb_control") ||
   haskey(p,"mb_path") || haskey(p,"mb_chunk") || haskey(p,"mb_goal_cue") ||
   get(p,"goal_arrival",false) || get(p,"safety",false)) && continue
  if action=="scan"
   key=mb_search_cell(grid)
  else
   angle=get(p,"steering_angle",get(p,"approach_angle",nothing))
   if angle===nothing
    haskey(p,"direction") || continue
    angle=ANGLES[p["direction"]+1]
   end
   # No range estimate (e.g. a light) supports only the next patch.
   distance=get(p,"cue_distance",nothing)
   span=something(distance,0.)+SEARCH_FRONTIER_RULES.cell_lw
   key=mb_search_cell(grid,angle,span)
  end
  cell=get(grid["cells"],key,nothing)
  seen=cell===nothing ? 0. : cell["seen"]
  scene=cell===nothing ? nothing : cell["scene"]
  if action=="scan" && frame!==nothing
   scene=frame.key
  end
  burden=scene!==nothing && haskey(s["nodes"],scene) ? get(r["effort"],scene,0.) : 0.
  # Looking in place cannot claim to have advanced into a new patch.
  unknown=action=="scan" ? 0. : inv(1+seen)
  bonus=log1p(SEARCH_FRONTIER_RULES.unknown_gain*unknown)
  penalty=log1p(burden)
  p["priority"]+=bonus-penalty
  p["mb_search_resistance"]=D("scene"=>scene,"cell"=>key,"effort"=>burden,
      "unknown"=>unknown,"bonus"=>bonus,"penalty"=>penalty)
  r["projected"]+=1
 end
 options
end
