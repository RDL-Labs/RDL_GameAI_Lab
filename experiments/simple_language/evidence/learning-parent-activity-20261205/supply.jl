using JSON3
const RUNS = ("baseline" => "teaching-course-lw-10d-20261205", "parent" => "learning-parent-lw-10d-20261205")
const ACTORS = ("npc_a", "npc_b", "npc_c", "npc_d")
reports = Dict{String,Any}()
for (label, run_name) in RUNS
    run_root = joinpath("C:/Users/ken_m/Documents/Codex", run_name)
    simulation = JSON3.read(read(joinpath(run_root,"run/result.json"),String))
    day_reports = Any[]
    for day_number in 1:10
        daily = simulation.daily[day_number]
        previous_counts = day_number == 1 ? nothing : simulation.daily[day_number-1].counts
        actor_reports = Dict{String,Any}()
        for actor in ACTORS
            physical = daily.physical[actor]
            body = physical.body
            counts = daily.counts[actor]
            actions = Dict(key => get(counts,key,0) - (previous_counts===nothing ? 0 : get(previous_counts[actor],key,0))
                for key in ("pickup","eat","deposit","walk","scan","rest","fish","process_food"))
            actor_reports[actor] = Dict("actions"=>actions,
                "body"=>Dict(key=>get(body,key,nothing) for key in ("sugar","fat","amino","tissue","body_demand","incapacitated","alive")),
                "position"=>physical.position,
                "personal_food"=>daily.food_resources.personal[actor],
                "held_food"=>daily.food_resources.inventory[actor])
        end
        push!(day_reports, Dict("day"=>day_number,"ground_stock"=>daily.ground,
            "shared_stock"=>daily.shared_stock,"consumed_total"=>daily.consumed,
            "food_consumed_by_kind_total"=>daily.food_resources.consumed,
            "actors"=>actor_reports))
    end
    reports[label] = Dict("run"=>run_root,"days"=>day_reports)
end
write(joinpath(@__DIR__,"supply.json"),JSON3.write(reports))
for label in ("baseline","parent")
    for row in reports[label]["days"]
        row["day"] in (4,5,8,9,10) || continue
        println(JSON3.write(Dict("run"=>label,"day"=>row["day"],"ground_stock"=>row["ground_stock"],
            "actors"=>Dict(a=>Dict("sugar"=>v["body"]["sugar"],"fat"=>v["body"]["fat"],
                "stored"=>sum(v["personal_food"]),"pickup"=>v["actions"]["pickup"],"eat"=>v["actions"]["eat"])
                for (a,v) in row["actors"]))))
    end
end
