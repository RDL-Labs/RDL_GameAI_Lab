using JSON3
const PATH=raw"C:/Users/ken_m/Documents/Codex/slower-lexical-forgetting-lw-30d-20261205"
x=JSON3.read(read(joinpath(PATH,"run/result.json"),String)); dayus=Int(x.ended_us)÷length(x.daily)
actors=("npc_a","npc_b","npc_c","npc_d")
small(x,ks)=Dict(k=>get(x,k,nothing) for k in ks)
lang=Dict{String,Any}();camp=Dict{String,Any}()
for day in x.daily,actor in actors
    state=day.incidental_items[actor]
    for (key,out) in ((:alphabet_language,lang),(:camp_trade,camp))
        for row in get(state[key],:records,[])
            get(row,:event,"")=="call_skipped" && continue
            out[actor*":"*JSON3.write(row)]=merge(Dict("owner"=>actor),Dict(String(k)=>v for (k,v) in row))
        end
    end
end
sortrecords(rows)=sort!(collect(rows);by=row->(something(get(row,"us",nothing),-1),row["owner"],get(row,"event","")))
langrows=sortrecords(values(lang));camprows=sortrecords(values(camp))
trades=Any[]
for e in x.portable_items.records
    e.status=="exchanged" || continue
    push!(trades,Dict("record"=>e,"day"=>Int(e.us)÷dayus+1,
        "events_near_offer"=>[small(event,("us","actor","action","target","method","status","offer_id","id"))
            for event in x.events if e.created_us-3_000_000<=event.us<=e.us+3_000_000 && event.actor in (e.proposer,e.target)],
        "language_near_offer"=>[row for row in langrows if e.created_us-30_000_000<=something(get(row,"us",nothing),-1)<=e.us+5_000_000],
        "camp_near_offer"=>[row for row in camprows if e.created_us-30_000_000<=something(get(row,"us",nothing),-1)<=e.us+5_000_000]))
end
out=Dict("path"=>PATH,"trades"=>trades,
    "trade_language"=>[row for row in langrows if occursin("trade_outcome",row["event"])||row["event"]=="meeting_bind"],
    "camp_event_counts"=>Dict(actor=>x.daily[end].incidental_items[actor].camp_trade.event_counts for actor in actors),
    "saved_language_rows"=>langrows,"saved_camp_rows"=>camprows,
    "item119"=>only([item for item in x.portable_items.items if item.id==119]),
    "notes"=>["Daily observer logs have bounded history (128 records). Deduplicating across snapshots cannot recover records already evicted within a day.",
        "Portable records are authoritative completed ownership transfers; nearby language is temporal evidence, not a causal link unless an identifier agrees."])
write(joinpath(PATH,"run/review-trade-traces.json"),JSON3.write(out))
println("trades=",JSON3.write(trades))
println("trade_language=",JSON3.write(out["trade_language"]))
println("camp_event_counts=",JSON3.write(out["camp_event_counts"]))
