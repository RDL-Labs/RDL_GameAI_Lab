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
 searched=action in ("scan","walk","run") && (haskey(plan,"mb_search_resistance") || haskey(plan,"frontier_goal")) && get(plan,"purpose_family",nothing)=="food" &&
     receipt["status"]=="performed" && action==plan["action"] &&
     (action=="scan" || hypot(receipt["forward"],receipt["right"])>0)
 grid["pending"]=searched ? action : nothing
end
function mb_search_cell(grid,angle=0.,span=0.)
 sn,cs=sincosd(grid["heading"]+angle)
 width=SEARCH_FRONTIER_RULES.cell_lw
 string(round(Int,(grid["right"]+span*sn)/width),",",round(Int,(grid["forward"]+span*cs)/width))
end

# A search samples the patch actually reached. A recurring scene (e.g. a
# forward trail) can occur in multiple patches, so it cannot own their H.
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
 quality=mb_search_quality(move,obs,rho,action)
 cell["seen"]+=quality
 frame=s["current"]
 if frame!==nothing && haskey(s["nodes"],frame.key)
  cell["scene"]=frame.key
 elseif any(v->get(v,"acquisition","pickup")!="fishing",move["visible"])
  cell["scene"]=nothing # A positive observation supersedes the old local absence.
 end
 (;cell,action,quality)
end

function mb_search_cell_effort(cell)
 (cell===nothing || !haskey(cell,"food_place")) && return 0.
 cell["food_place"]["balance"]["H"]
end

function mb_search_frontier_context(s,family,target,move,now)
 (family=="food" && target===nothing && mb_search_resistance_enabled(s) &&
     s["current_us"]==now && haskey(move,"food_coverage")) || return nothing
 acquisition=get(s,"acquisition",nothing)
 choice=acquisition===nothing ? nothing : acquisition["choice"]
 (choice!==nothing && choice["technique"]=="explore") || return nothing
 arrival=get(s,"goal_arrival",nothing)
 arrival!==nothing && arrival["food"]["mode"]=="approach" && return nothing
 r=mb_search_resistance_state!(s)
 (;r,grid=mb_search_frontier!(r),frame=s["current"])
end

# Read the same predicted patch for recall and final pricing. No selection
# evidence or new observation is recorded by this lookup.
function mb_search_frontier_evidence(s,context,scan,angle,distance)
 (;grid,frame)=context
 # No range estimate (e.g. a light) supports only the next patch.
 key=scan ? mb_search_cell(grid) : mb_search_cell(grid,angle,something(distance,0.)+SEARCH_FRONTIER_RULES.cell_lw)
 cell=get(grid["cells"],key,nothing)
 seen=cell===nothing ? 0. : cell["seen"]
 scene=scan && frame!==nothing ? frame.key : cell===nothing ? nothing : cell["scene"]
 effort=mb_search_cell_effort(cell)
 unknown=scan ? 0. : inv(1+seen)
 (;scene,cell=key,effort,unknown,bonus=log1p(SEARCH_FRONTIER_RULES.unknown_gain*unknown),penalty=log1p(effort))
end

function mb_search_frontier_project!(s,options,family,target,move,now;cue_evidence=nothing)
 context=mb_search_frontier_context(s,family,target,move,now)
 context===nothing && return options
 for p in options
  action=p["action"]
  action in ("walk","run","scan") || continue
  (haskey(p,"mb_search_resistance") || haskey(p,"food_ref") || get(p,"cue_kind",nothing)=="food" ||
   haskey(p,"social_peer") || haskey(p,"mb_route") || haskey(p,"mb_control") ||
   haskey(p,"mb_path") || haskey(p,"mb_chunk") || haskey(p,"mb_goal_cue") ||
   get(p,"goal_arrival",false) || get(p,"safety",false)) && continue
  evidence=cue_evidence===nothing || !haskey(p,"cue_kind") ? nothing : get(cue_evidence,p["method"],nothing)
  if evidence===nothing
   angle=get(p,"steering_angle",get(p,"approach_angle",nothing))
   if action!="scan" && angle===nothing
    haskey(p,"direction") || continue
    angle=ANGLES[p["direction"]+1]
   end
   evidence=mb_search_frontier_evidence(s,context,action=="scan",angle,get(p,"cue_distance",nothing))
  end
  p["priority"]+=evidence.bonus-evidence.penalty
  p["mb_search_resistance"]=D("scene"=>evidence.scene,"cell"=>evidence.cell,"effort"=>evidence.effort,
      "unknown"=>evidence.unknown,"bonus"=>evidence.bonus,"penalty"=>evidence.penalty)
  # Difficulty reaching this cell is distinct from not finding food in it.
  patch=get(context.r,"patch_goal",nothing)
  if patch!==nothing && patch["review"] && patch["active"]!==nothing && patch["active"]["key"]==evidence.cell
   p["frontier_travel_H"]=patch["active"]["H"]
   p["priority"]-=log1p(p["frontier_travel_H"])
  end
  context.r["projected"]+=1
 end
 options
end

include("mb_search_patch.jl")
