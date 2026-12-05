using JSON3
const RUN=raw"C:/Users/ken_m/Documents/Codex/slower-lexical-forgetting-lw-30d-20261205"
const BASE=raw"C:/Users/ken_m/Documents/Codex/social-vocabulary-training-lw-30d-20261204"
const ACTORS=("npc_a","npc_b","npc_c","npc_d")
const ACTIONS=("walk","rest","fish","pickup","eat","process_food","give","request","refuse","item_offer","item_accept","item_decline")
const CAMP=("calls","heard","replied","negotiated","ignored","expired")
small(x,ks)=Dict(k=>get(x,k,nothing) for k in ks)
function report(path)
 x=JSON3.read(read(joinpath(path,"run/result.json"),String)); ds=x.daily
 dayus=Int(x.ended_us)÷length(ds)
 actiondelta(lo,hi,a,k)=get(ds[hi].counts[a],k,0)-(lo==1 ? 0 : get(ds[lo-1].counts[a],k,0))
 campdelta(lo,hi,a,k)=get(ds[hi].incidental_items[a].camp_trade,k,0)-(lo==1 ? 0 : get(ds[lo-1].incidental_items[a].camp_trade,k,0))
 rows=Any[]
 for (d,z) in enumerate(ds)
  people=Dict{String,Any}()
  for a in ACTORS
   diary=z.symbol_diary[a]
   people[a]=Dict("body"=>small(z.physical[a].body,("alive","incapacitated","energy","sugar","fat","tissue","amino","body_demand")),
      "actions"=>Dict(k=>actiondelta(d,d,a,k) for k in ACTIONS),
      "camp"=>Dict(k=>campdelta(d,d,a,k) for k in CAMP),
      "stock"=>z.physical[a].personal_stock,"inventory"=>z.physical[a].inventory,
      "night_outside_ticks"=>z.night_activity[a].outside_ticks,
      "diary"=>Dict("status"=>diary.status,"entries"=>length(diary.entries),
         "known_words"=>length(diary.available_vocabulary),"new_names"=>length(diary.created_names),
         "revision_changes"=>length(diary.revision_changes),"text_tokens"=>length(split(diary.text))))
  end
  push!(rows,Dict("day"=>d,"actors"=>people))
 end
 periods=Any[]
 for (lo,hi) in ((1,10),(11,20),(21,30))
  push!(periods,Dict("days"=>[lo,hi],
    "actions"=>Dict(k=>sum(actiondelta(lo,hi,a,k) for a in ACTORS) for k in ACTIONS),
    "camp"=>Dict(k=>sum(campdelta(lo,hi,a,k) for a in ACTORS) for k in CAMP),
    "by_actor"=>Dict(a=>Dict("walk"=>actiondelta(lo,hi,a,"walk"),"fish"=>actiondelta(lo,hi,a,"fish"),"meals"=>actiondelta(lo,hi,a,"eat"),
      "fat_start"=>ds[lo].physical[a].body.fat,"fat_end"=>ds[hi].physical[a].body.fat) for a in ACTORS)))
 end
 events=[small(e,("us","actor","action","target","method","status")) for e in x.events if e.action in ("give","request","refuse","item_offer","item_accept","item_decline")]
 for e in events e["day"]=e["us"]÷dayus+1 end
 exchanges=[merge(small(e,("us","id","proposer","target","give_food","want_food","give_items","want_items","status")),Dict("day"=>Int(e.us)÷dayus+1)) for e in x.portable_items.records if e.status=="exchanged"]
 meetings=Any[]
 for (d,z) in enumerate(ds)
  haskey(z,:symbol_diary_meeting)||continue
  m=z.symbol_diary_meeting
  push!(meetings,Dict("day"=>d,"status"=>m.status,"topics"=>length(m.topics),"eligible"=>m.eligible,
   "api_status"=>get(something(m.api,Dict()),:status,nothing),"api_reason"=>get(something(m.api,Dict()),:reason,nothing),"api_attempts"=>get(something(m.api,Dict()),:attempts,nothing)))
 end
 final=Dict(a=>Dict("body"=>rows[end]["actors"][a]["body"],"minimum_daily_energy"=>minimum(ds[d].physical[a].body.energy for d in eachindex(ds)),
  "minimum_daily_fat"=>minimum(ds[d].physical[a].body.fat for d in eachindex(ds)),
  "minimum_daily_tissue"=>minimum(ds[d].physical[a].body.tissue for d in eachindex(ds)),
  "alive_all_day_ends"=>all(ds[d].physical[a].body.alive for d in eachindex(ds)),
  "incapacitated_day_ends"=>[d for d in eachindex(ds) if ds[d].physical[a].body.incapacitated],
  "night_outside_ticks"=>sum(ds[d].night_activity[a].outside_ticks for d in eachindex(ds)),
  "actions"=>Dict(k=>get(ds[end].counts[a],k,0) for k in ACTIONS),
  "camp"=>small(ds[end].incidental_items[a].camp_trade,CAMP),
  "home"=>ds[end].home_activity.totals[a],
  "aid_response"=>small(x.social_response[a],("requests","withheld","give","refuse","experienced")),
  "language"=>ds[end].incidental_items[a].alphabet_language.counters,
  "diary_final"=>rows[end]["actors"][a]["diary"]) for a in ACTORS)
 Dict("path"=>path,"days"=>length(ds),"day_seconds"=>dayus/1e6,"final"=>final,
  "trade_counts"=>x.portable_items.counts,"exchanges"=>exchanges,
  "aid_given"=>count(e->e["action"]=="give"&&e["status"]=="transferred",events),
  "aid_visual_given"=>count(e->e["action"]=="give"&&e["status"]=="transferred"&&startswith(string(e["method"]),"visual_give:"),events),
  "diary_count"=>sum(length(z.symbol_diary) for z in ds),"meetings"=>meetings,"periods"=>periods,"daily"=>rows,"social_events"=>events)
end
out=Dict("current"=>report(RUN),"baseline"=>report(BASE),"notes"=>[
 "Actions are cumulative action ticks differenced by day, not completed outcomes. Rest includes sleep/idle.",
 "Camp negotiated is proposal_evaluated, not a committed offer or successful exchange.",
 "Body minima and incapacity are day-end snapshots, not continuous trajectory extrema.",
 "Native sources differ only in lexical retention (.8 to .95); inputs match. Later API proposals and behavior trajectories may differ, so one run does not establish a general behavior improvement."])
write(joinpath(RUN,"run/review-life-comparison.json"),JSON3.write(out))
for which in ("current","baseline")
 r=out[which]; println(which," trade=",JSON3.write(r["trade_counts"])," aid=",r["aid_given"]," visual=",r["aid_visual_given"]," diaries=",r["diary_count"])
 println("periods=",JSON3.write(r["periods"]))
 println("exchanges=",JSON3.write(r["exchanges"]))
 println("meetings=",JSON3.write(r["meetings"]))
 println("final_bodies=",JSON3.write(Dict(a=>Dict("body"=>r["final"][a]["body"],"incapacitated_day_ends"=>r["final"][a]["incapacitated_day_ends"],"alive_all_day_ends"=>r["final"][a]["alive_all_day_ends"]) for a in ACTORS)))
end



