# Local only. Compare equal differences at different positions on the same
# 2/4/8-bin scale. The first feature is visible from the front, not the side.
include("peer_attention_fixture.jl")

const DETAIL_PAIRS = (coarse=(.495,.505), medium=(.745,.755),
                      fine=(.62,.63), unresolved=(.61,.62))

function lookalike_roster(pair;swap_ids=false)
    roster = Dict{String,Any}()
    for (key,row) in crossing_roster(swap_ids)
        name = String(row["name"])
        features = Float64.(collect(row["features"]))
        name == "ハル" && (features[1] = pair[1])
        name == "ナツ" && (features[1] = pair[2])
        roster[key] = Dict("name"=>name,"features"=>features)
    end
    roster
end

# Observer approaches a stationary worker. Place is an observed context
# supplied by the fixture. Processing has to pass through social_sight.
function worker_encounter(;earlier=("ハル",),place="広場",working=true,
                           knows_natsu=true,swap_ids=false,face_probe=nothing)
    roster = lookalike_roster(DETAIL_PAIRS.fine;swap_ids)
    memory = LW.configured_peer_tracking_memory(OBSERVER,roster)
    knows_natsu || delete!(memory,"ナツ")
    focus = LW.configured_peer_contact(memory)
    history = LW.PeerEncounters()
    tracker = LW.PeerTracker()
    world = crossing_world()
    now = 0

    function observe(worker, distance, angle, location, processing)
        now += SAMPLE_US
        world.positions[OBSERVER] = (0.,-distance)
        heads = Dict(OBSERVER=>0.)
        activities = Dict{String,Tuple}()
        for actor in (HARU,NATSU)
            present = roster[actor]["name"] == worker
            world.positions[actor] = present ? (0.,0.) : (0.,-20.)
            heads[actor] = 180. - angle
            if present
                activities[actor] = processing ? (nothing,nothing,"process_food",nothing,"processing") :
                                                 (nothing,nothing,"idle",nothing,"resting")
            end
        end
        rows, silhouettes = attend_frame!(tracker,focus,world,heads,now;
                                          roster,history,place=location,activities)
        if worker === nothing
            @assert isempty(rows)
            return nothing
        end
        row, silhouette = only(rows), only(silhouettes)
        look = only(focus.decisions)
        face = face_probe === nothing ? nothing :
            face_probe(world,heads,now,silhouette,look.rho)
        # Ground truth and exact pose are logged after the decision only.
        truth = roster[silhouette["ref"]]["name"]
        record = (;truth,distance,angle,place=location,activity=silhouette["activity"],
                   rho=look.rho,reason=look.reason,bins=row.glance.bins,
                   detail=first(row.glance.features),guess=row.guess,status=row.status,
                   confirmed=LW.confirmed_peer(row),H=row.rejected_H)
        row,face === nothing ? record : merge(record,(;face))
    end

    encounters = NamedTuple[]
    for worker in earlier
        row,log = observe(worker,1.7,0.,"広場",true)
        @assert LW.record_peer_encounter!(history,log.place,log.activity,row)
        push!(encounters,log)
        observe(nothing,1.7,0.,"広場",false) # Lose contact, no movement prior.
    end
    series = NamedTuple[]
    for (distance,angle) in ((5.,0.),(3.,0.),(1.7,90.),(1.7,0.))
        row,log = observe("ナツ",distance,angle,place,working)
        if LW.confirmed_peer(row) === nothing
            @assert !LW.record_peer_encounter!(history,place,log.activity,row)
        end
        push!(series,log)
    end
    (;encounters,series,prior=LW.peer_support(history,"広場","processing"),
      conflicts=tracker.conflicts)
end

# Shift the same gap over the feature range, avoiding exact bin edges.
# Classify by the actual decision on the first close frontal observation.
function detail_sweep()
    decisions = map(0:98) do i
        pair = ((10i+2)/1000,(10i+12)/1000)
        trial = attention_trace(SWAP;roster=lookalike_roster(pair))
        first_haru = only(r for r in trial.trace if r.truth == "ハル" && r.step == 1)
        first_haru.confirmed === nothing ? :unresolved : first_haru.rho
    end
    (;pairs=length(decisions),coarse=count(==(:coarse),decisions),
      medium=count(==(:medium),decisions),fine=count(==(:fine),decisions),
      unresolved=count(==(:unresolved),decisions))
end

function lookalike_report()
    crossings = map(keys(DETAIL_PAIRS)) do resolution
        pair = DETAIL_PAIRS[resolution]
        trial = attention_trace(SWAP;roster=lookalike_roster(pair))
        (;resolution,pair,trial...)
    end
    (;crossings,sweep=detail_sweep(),same=worker_encounter(),no_history=worker_encounter(earlier=()),
      other_place=worker_encounter(place="浜"),other_activity=worker_encounter(working=false),
      previous_natsu=worker_encounter(earlier=("ナツ",)),
      tied=worker_encounter(earlier=("ハル","ナツ")),
      stranger=worker_encounter(knows_natsu=false))
end

if abspath(PROGRAM_FILE) == @__FILE__
    println(JSON3.write(lookalike_report()))
end
