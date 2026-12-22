# Offline comparison of two trusted life_continue runs, without rerunning ticks.
isdefined(@__MODULE__, :life_measure!) || include("life_continue.jl")

function check_ground_save(before,after,day)
    readsave(dir)=deserialize(joinpath(dir,"joined-$day.jls"))
    old=readsave(before)
    new=readsave(after)
    check_human_ground_save(old,new,day)
    @test old.island.acorns==new.island.acorns
    h=old.saved.run.trial.island_run.herd
    g=new.saved.run.trial.island_run.herd
    @test h.alive==g.alive && h.animals.x==g.animals.x && h.animals.z==g.animals.z
    @test h.rng==g.rng
    nothing
end

function check_human_ground_save(old,new,day)
    @test old.island.day==new.island.day==day
    for key in (:scene_sha,:cells,:trips,:local_food,:dawn)
        @test isequal(old[key],new[key])
    end
    x,y=old.state,new.state
    for key in (:counts,:yaw,:stock,:stores,:cargo)
        @test isequal(x[key],y[key])
    end
    @test length(x[:events])==length(y[:events])
    @test all(isequal(a,b) for (a,b) in zip(x[:events],y[:events]))
    @test length(x[:daily])==length(y[:daily])
    for key in ("physical","home_activity","counts")
        @test all(isequal(a[key],b[key]) for (a,b) in zip(x[:daily],y[:daily]))
    end
    @test x[:w].inventory==y[:w].inventory
    @test x[:w].positions==y[:w].positions
    @test x[:foods].meals==y[:foods].meals
    for a in LW.IDS
        @test LW.bodydict(x[:w].bodies[a])==LW.bodydict(y[:w].bodies[a])
        @test keys(x[:loops][a])==keys(y[:loops][a])
        @test all(v.rng==y[:loops][a][k].rng for (k,v) in x[:loops][a])
    end
    nothing
end

function compare_ground_runs(before,after)
    realpath(before)!=realpath(after) || error("two different runs required")
    loadrow(dir,name)=JSON3.read(read(joinpath(dir,"$name.json"),String),Dict{String,Any})
    start=loadrow(before,"started")
    @test start==loadrow(after,"started")
    firstday=start["firstday"]
    lastday=firstday+start["days"]-1
    rows=NamedTuple[]
    saves=Int[]
    for day in firstday:lastday
        a,b=loadrow(before,"day-$day"),loadrow(after,"day-$day")
        old_s,new_s=pop!(a,"elapsed_s"),pop!(b,"elapsed_s")
        @test a["day"]==day && isequal(a,b)
        @test all(sum(values(p["actions"]))==DAY for p in values(a["people"]))
        push!(rows,(;day,old_s,new_s))
        if day==firstday || iseven(day-firstday+1) || day==lastday
            check_ground_save(before,after,day)
            push!(saves,day)
            GC.gc()
        end
    end
    old_s=sum(r->r.old_s,rows)
    new_s=sum(r->r.new_s,rows)
    for (dir,total) in ((before,old_s),(after,new_s))
        done=loadrow(dir,"completed")
        @test all(done[k]==v for (k,v) in start)
        @test done["lastday"]==lastday && done["elapsed_s"]≈total
        @test bytes2hex(open(sha256,joinpath(dir,"input.json")))==start["input_sha"]
    end
    (;start,saves,old_s,new_s,speedup=old_s/new_s,days=rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==3 || error("life_ground_compare.jl BASELINE_DIR PREPARED_DIR NEW_JSON")
    let comparison
        @testset "Island ground lookup / paired continuation" begin
            comparison=compare_ground_runs(ARGS[1],ARGS[2])
        end
        life_write(ARGS[3],comparison)
    end
end
