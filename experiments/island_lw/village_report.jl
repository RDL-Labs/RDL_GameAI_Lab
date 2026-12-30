# Read only the pre-action frames captured by village_encounters.jl. A pair
# can look away and back during one pass without creating a second meeting.
using JSON3, SHA
isdefined(@__MODULE__,:LW) || include("four_actors.jl")

function village_passes(trace,home,radius,near,houses)
    passes=mutual=pair_seconds=both_active=one_way=close_seconds=0
    joint_passes=inactive_at_home=0
    met_pairs=String[]
    for (index,(i,j)) in enumerate(((1,2),(1,3),(1,4),(2,3),(2,4),(3,4)))
        passing=met=joint=at_home=false
        for frame in trace
            # Skip the prescribed starting pose in all arms.
            frame.sec==0 && continue
            gap(a,b)=hypot(a[1]-b[1],a[2]-b[2])
            a,b=frame.positions[i],frame.positions[j]
            if max(gap(a,home),gap(b,home))>radius
                passing=false
                continue
            end
            code=frame.sight[index]
            @assert code in 0:3 && (iszero(code & 1) || frame.active[i]) &&
                (iszero(code & 2) || frame.active[j])
            active=frame.active[i] && frame.active[j]
            both_active+=active
            if gap(a,b)>near
                passing=false
                continue
            end
            if !passing
                passes+=1
                passing=true
                met=joint=at_home=false
            end
            if active && !joint
                joint_passes+=1
                joint=true
                # If the second observer woke during this pass, the pair
                # did have an opportunity to look at one another.
                inactive_at_home-=at_home
            elseif !joint && !at_home && any(k->!frame.active[k] &&
                    gap(frame.positions[k],houses[k].rest_position)<=houses[k].radius,(i,j))
                inactive_at_home+=1
                at_home=true
            end
            close_seconds+=1
            one_way+=code in (1,2)
            code==3 || continue
            pair_seconds+=1
            if !met
                met=true
                mutual+=1
                push!(met_pairs,string("ABCD"[i],"ABCD"[j]))
            end
        end
    end
    @assert mutual<=joint_passes<=passes-inactive_at_home
    (;passes,joint_passes,inactive_at_home,mutual,pair_seconds,one_way,close_seconds,
        both_active,met_pairs=unique(met_pairs))
end

function village_report(source,dir,seconds,repeats)
    base=JSON3.read(read(source))
    rows=NamedTuple[]
    layouts=("auto","plots_only","four_houses")
    starts=("return","doors")
    radius=LW.ISLAND_DISTRICT.clearing
    contact_distance=1.25 # social_sight peer["contact"]
    near_distance=LW.BODY_APPEARANCE_RULES.near_distance
    row=LW.personal_houses(base.scene,LW.IDS)
    plots=LW.personal_houses(LW.island_village(NamedTuple(base.scene),"four_houses"),LW.IDS)
    for start in starts, i in 1:repeats, layout in layouts
        seed=base.config.seed+i-1
        trace=JSON3.read(read(joinpath(dir,"$start-$seed-$layout.json")))
        @assert length(trace)==seconds && all(j->trace[j].sec==j-1,1:seconds)
        houses=layout=="auto" ? row : plots
        if start=="doors"
            @assert Tuple.(first(trace).positions)==[h.entrance for h in houses]
        end
        short=village_passes(trace,base.scene.home,radius,contact_distance,houses)
        near=village_passes(trace,base.scene.home,radius,near_distance,houses)
        push!(rows,(;start,seed,layout,short...,near_mutual=near.mutual,
            near_seconds=near.pair_seconds,first_actions=first(trace).actions))
    end
    totals=NamedTuple[]
    for start in starts,layout in layouts
        group=filter(r->r.start==start && r.layout==layout,rows)
        add(k)=sum(r->getproperty(r,k),group)
        result=(;start,layout,passes=add(:passes),joint_passes=add(:joint_passes),
            inactive_at_home=add(:inactive_at_home),mutual=add(:mutual),
            distinct_pair_trials=sum(r->length(r.met_pairs),group),
            pair_seconds=add(:pair_seconds),one_way=add(:one_way),close_seconds=add(:close_seconds),
            both_active=add(:both_active),near_mutual=add(:near_mutual),near_seconds=add(:near_seconds))
        push!(totals,result)
        println(result)
    end
    (;input_sha256=bytes2hex(open(sha256,source)),seconds,repeats,home=base.scene.home,
        radius,contact_distance,near_distance,totals,rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    result=village_report(ARGS[1],ARGS[2],parse(Int,ARGS[3]),parse(Int,ARGS[4]))
    open(ARGS[5],"w") do io
        JSON3.pretty(io,result)
        println(io)
    end
end
