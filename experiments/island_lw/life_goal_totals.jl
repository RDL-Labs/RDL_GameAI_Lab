# Offline, trusted life_continue files only. Count waking work since the
# shared checkpoint. Never attribute a raw crossing or a proposal to a goal.
include("life_continue.jl")

function wake_counters(path,day)
    saved=deserialize(path)
    @test saved.island.day==day
    Dict(actor=>begin
        mb=saved.state[:mb_maps][actor]
        rejected=mb["recognition"]["rejections"]
        (;observations=mb["observations"],attempts=mb["searches"],
            no_link=get(rejected,"wake:no_goal_link",0),
            expanded=mb["expanded"],proposals=mb["proposals"])
    end for actor in LW.IDS)
end

function continued_work(dir,start,initial)
    header=JSON3.read(read(joinpath(dir,"completed.json"),String))
    # Intermediate save days are an I/O option, not a simulation input.
    @test all(header[k]==start[k] for k in (:source_sha,:input_sha,:firstday,:days))
    @test header.lastday==start.firstday+start.days-1
    @test bytes2hex(open(sha256,joinpath(dir,"input.json")))==start.input_sha
    final=wake_counters(joinpath(dir,"joined-$(header.lastday).jls"),header.lastday)
    people=Dict{String,Any}()
    for actor in LW.IDS
        change=map(-,final[actor],initial[actor])
        @test all(>=(0),change)
        @test change.no_link<=change.attempts
        @test change.expanded<=64*(change.attempts-change.no_link)
        rows=[JSON3.read(read(joinpath(dir,"day-$day.json"),String)).people[actor]
            for day in start.firstday:header.lastday]
        trips=sum(r.food_trips for r in rows)
        returned=sum(r.food_returns for r in rows)
        @test returned<=sum(r.returns for r in rows)
        @test all(sum(values(r.actions))==DAY for r in rows)
        people[actor]=(;wake=change,trips,returned,reentries=sum(r.returns for r in rows),
            pickup_attempts=sum(r.attempts for r in rows),picked=sum(r.picked for r in rows),
            carried_back=sum(r.carried_back for r in rows),unloaded=sum(r.unloaded_units for r in rows))
    end
    total=reduce((a,b)->map(+,a,b),(p.wake for p in values(people)))
    (;seconds=header.elapsed_s,total,people)
end

# A new set of proposed methods can change daily.physical.loops even when
# actions, home crossings and bodies coincide. Expose the exact differences
# alongside unmodified snapshot equality. Leave the strict comparator intact.
function compare_goal_history(before,after,start)
    lastday=start.firstday+start.days-1
    states=map((before,after)) do dir
        deserialize(joinpath(dir,"joined-$lastday.jls")).state
    end
    old,new=states
    @test length(old[:daily])==length(new[:daily])
    first_index=length(old[:daily])-start.days+1
    first_us=(first_index-1)*DAY*1_000_000
    executions=map(states) do state
        count(e->e["us"]>=first_us && startswith(something(get(e,"method",nothing),""),"mb_sim:"),state[:events])
    end
    # The event log records transitions. These counts are not durations.
    events_equal=isequal(old[:events],new[:events])
    rng_equal=all(a->keys(old[:loops][a])==keys(new[:loops][a]) &&
        all(v.rng==new[:loops][a][k].rng for (k,v) in old[:loops][a]),LW.IDS)
    differences=NamedTuple[]
    times=NamedTuple[]
    for index in first_index:length(old[:daily])
        day=start.firstday+index-first_index
        rows=map(dir->JSON3.read(read(joinpath(dir,"day-$day.json"),String),Dict{String,Any}),(before,after))
        old_s,new_s=map(r->pop!(r,"elapsed_s"),rows)
        x,y=old[:daily][index],new[:daily][index]
        push!(times,(;day,old_s,new_s,row_equal=isequal(rows...),physical_equal=isequal(x["physical"],y["physical"]),
            home_equal=isequal(x["home_activity"],y["home_activity"]),counts_equal=isequal(x["counts"],y["counts"])))
        for actor in LW.IDS
            p,q=x["physical"][actor],y["physical"][actor]
            isequal(p,q) && continue
            copies=deepcopy.((p,q))
            methods=map(v->pop!(v["loops"]["home"],"methods"),copies)
            changed_keys=sort([k for k in union(keys.(methods)...) if
                !haskey(methods[1],k) || !haskey(methods[2],k) || !isequal(methods[1][k],methods[2][k])])
            push!(differences,(;day,actor,body_equal=isequal(p["body"],q["body"]),
                outside_home_methods_equal=isequal(copies...),
                before_only=[k for k in changed_keys if !haskey(methods[2],k)],
                after_only=[k for k in changed_keys if !haskey(methods[1],k)],
                modified=[k for k in changed_keys if all(m->haskey(m,k),methods)]))
        end
    end
    (;events_equal,rng_equal,mb_sim_event_starts=executions,times,differences)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_goal_totals.jl START_JLS OLD_DIR NEW_DIR OUTPUT_JSON")
    let archive=ARGS[1],before=ARGS[2],after=ARGS[3],output=ARGS[4],result
        @testset "Paired island waking work" begin
            start=JSON3.read(read(joinpath(before,"started.json"),String))
            @test start.source_sha==bytes2hex(open(sha256,archive))
            @test realpath(before)!=realpath(after)
            initial=wake_counters(archive,start.firstday-1)
            GC.gc()
            old=continued_work(before,start,initial)
            GC.gc()
            new=continued_work(after,start,initial)
            GC.gc()
            history=compare_goal_history(before,after,start)
            result=(;start,old,new,history)
        end
        life_write(output,result)
        println(JSON3.write((;old=result.old.total,new=result.new.total)))
    end
end
