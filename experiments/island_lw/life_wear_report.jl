# Offline diagnostics. Coordinates and distances are never returned to policy.
using JSON3, Test, Statistics
const WEAR_HOME=(0.,6.)
const WEAR_EXCURSION=(inner=2.,outer=4.)
const WEAR_CLEARING=6.
const WEAR_IDS=["npc_a","npc_b","npc_c","npc_d"]
radius(r)=hypot(r.x-WEAR_HOME[1],r.z-WEAR_HOME[2])
radius_after(r)=hypot(r.x2-WEAR_HOME[1],r.z2-WEAR_HOME[2])
stride(r)=hypot(r.x2-r.x,r.z2-r.z)
turned(r)=mod(r.yaw2-r.yaw+180,360)-180
is_worn(r)=startswith(r.method,"cue:surface:worn_ground:")
is_walk(r)=r.executed in ("walk","run") && stride(r)>0.
function motion_group(r)
    startswith(r.method,"cue:light:") && return "light"
    startswith(r.method,"cue:shape:") && return "shape"
    startswith(r.method,"cue:food:") && return "food"
    startswith(r.method,"ground_") && return "ground"
    startswith(r.method,"step_") && return "step"
    r.method=="mb_return_link" && return "return_link"
    "other"
end
function read_trajectory(file)
    data=Dict(a=>NamedTuple[] for a in WEAR_IDS)
    open(file) do io
        header=Tuple(Symbol.(split(readline(io),'\t')))
        for line in eachline(io)
            fields=NamedTuple{header}(Tuple(split(line,'\t')))
            num(k)=parse(Float64,fields[k])
            push!(data[fields.actor],(;sec=parse(Int,fields.sec),x=num(:x),z=num(:z),yaw=num(:yaw),
                method=String(fields.method),action=String(fields.action),executed=String(fields.executed),
                x2=num(:x2),z2=num(:z2),yaw2=num(:yaw2),target=parse(Int,fields.target),
                worn=parse(Int,fields.worn),worn_mass=num(:worn_mass),peak=num(:peak),
                band_mass=num(:band_mass),move_mass=num(:move_mass),method_H=num(:method_H),
                learned=num(:learned),parent_H=num(:parent_H)))
        end
    end
    data
end

# Count complete excursions only. Do not bridge a gap in the choice trace.
function loops(rows)
    near=false;far=false;start=0;peak=0.;cycles=NamedTuple[]
    for (i,r) in enumerate(rows)
        if i==1 || rows[i-1].sec+1!=r.sec
            near=radius(r)<=WEAR_EXCURSION.inner
            far=false;start=r.sec;peak=radius(r)
        end
        d=radius_after(r)
        near && d>=WEAR_EXCURSION.outer && (far=true)
        peak=max(peak,d)
        if d<=WEAR_EXCURSION.inner
            far && push!(cycles,(;start,stop=r.sec,peak))
            near=true;far=false;start=r.sec+1;peak=d
        end
    end
    cycles
end
function walk_stats(rows)
    inward=count(r->radius_after(r)<radius(r),rows)
    (;n=length(rows),inward,delta=sum(r->radius_after(r)-radius(r),rows;init=0.),
        length_lw=sum(stride,rows;init=0.))
end
function scan_stats(rows,wear)
    scans=[i for (i,r) in enumerate(rows) if r.executed=="scan" && is_worn(r)==wear]
    after=[rows[i+1] for i in scans if i<length(rows) && rows[i+1].sec==rows[i].sec+1 && is_walk(rows[i+1])]
    # A positive dot product means heading toward home, not an intended goal.
    toward(r,angle)=(WEAR_HOME[1]-r.x)*sind(angle)+(WEAR_HOME[2]-r.z)*cosd(angle)>0.
    (;n=length(scans),moved=count(i->stride(rows[i])>0.,scans),
        facing_in_before=count(i->toward(rows[i],rows[i].yaw),scans),
        facing_in_after=count(i->toward(rows[i],rows[i].yaw2),scans),
        right=count(i->turned(rows[i])>0.,scans),left=count(i->turned(rows[i])<0.,scans),
        with_learned_reward=count(i->rows[i].learned>0.,scans),
        with_method_H=count(i->rows[i].method_H>0.,scans),
        immediate_walk=walk_stats(after),immediate_light=count(r->motion_group(r)=="light",after))
end
function summarize(rows)
    walks=filter(is_walk,rows)
    outer=filter(r->radius(r)>=WEAR_EXCURSION.outer,walks)
    cycle=loops(rows)
    by_kind=Dict(k=>walk_stats(filter(r->motion_group(r)==k,walks))
        for k in ("light","shape","food","step","ground","return_link","other"))
    @test sum(m.n for m in values(by_kind))==length(walks)
    @test all(r->r.action==r.executed,rows)
    @test all(r->!is_worn(r) || r.executed=="scan",rows)
    @test all(r->r.worn_mass<1.,rows)
    (;decisions=length(rows),with_target=sum(r->r.target,rows),walk=walk_stats(walks),by_kind,
      outside_walk=count(r->radius_after(r)>WEAR_CLEARING,walks),
      outer_walk=walk_stats(outer),
      outer_dim=walk_stats(filter(r->startswith(r.method,"cue:light:dim:"),outer)),
      grass_scans=count(r->startswith(r.method,"cue:surface:grass:") && r.executed=="scan",rows),
      radius_max=maximum(radius_after,rows),radius_mean=mean(radius_after,rows),
      crossings=length(cycle),first_cycle=isempty(cycle) ? nothing : first(cycle),
      worn_offered=count(r->r.worn>0,rows),worn_options=sum(r->r.worn,rows),
      worn_p=mean(r->r.worn_mass,rows),strongest_worn_p=mean(r->r.peak,rows),
      # Same choice set, holding all other scores constant. Give the observed
      # worn surface the mass of its strongest direction and renormalize.
      worn_grouped_p=mean(r->r.peak/(1-r.worn_mass+r.peak),rows),
      walk_grouped_p=mean(r->r.move_mass/(1-r.worn_mass+r.peak),rows),
      band_p=mean(r->r.band_mass,rows),walk_p=mean(r->r.move_mass,rows),
      walk_p_renormalized=mean(r->r.move_mass/(1-r.worn_mass),rows),
      worn=scan_stats(rows,true),other_scans=scan_stats(rows,false))
end

function wear_report(root,arms)
    results=Dict{String,Any}()
    for arm in arms
        readrun(f)=JSON3.read(read(joinpath(root,arm,f*".json"),String))
        endrow=readrun("completed")
        d=endrow.firstday
        @test endrow.days==1 && endrow.lastday==d
        @test endrow.source_sha==JSON3.read(read(joinpath(root,first(arms),"completed.json"),String)).source_sha
        @test endrow.input_sha==JSON3.read(read(joinpath(root,first(arms),"completed.json"),String)).input_sha
        scene=readrun("input").scene
        @test Tuple(scene.home)==WEAR_HOME
        data=read_trajectory(joinpath(root,arm*".tsv"))
        daily=readrun("day-$d")
        stats=Dict{String,Any}()
        compact_paths=Dict{String,Any}()
        for a in WEAR_IDS
            rows=data[a]
            @test all(i->rows[i].sec<rows[i+1].sec,1:length(rows)-1)
            @test all(i->rows[i].sec+1!=rows[i+1].sec ||
                (rows[i].x2,rows[i].z2)==(rows[i+1].x,rows[i+1].z),1:length(rows)-1)
            if arm=="normal"
                @test [r.sec for r in rows]==collect(60:8639)
            end
            s=summarize(rows)
            if arm in ("plain","no_scan")
                @test s.worn_options==0
            elseif arm=="no_dim_walk"
                @test all(r->!startswith(r.method,"cue:light:dim:") || r.action!="walk",rows)
            end
            person=daily.people[a]
            @test s.outside_walk<=person.food_walk_s
            stats[a]=merge(s,(;all_day_max=person.max_radius,trips=person.food_trips,
                returns=person.food_returns,picked=person.picked))
            # Local plot only. Read coordinates from before/after each step, never infer
            # a path through an unobserved interval. Integers are hundredths of an LW unit.
            path=Int[]
            for (i,r) in enumerate(rows)
                if i==1 || rows[i-1].sec+1!=r.sec
                    append!(path,(-r.sec,round(Int,r.x*100),round(Int,(r.z-6)*100)))
                end
                if is_walk(r)
                    append!(path,(r.sec+1,round(Int,r.x2*100),round(Int,(r.z2-6)*100)))
                end
            end
            compact_paths[a]=path
        end
        if arm=="normal" && d==393
            # Original day-end action log, restricted to exploration. The full
            # food trace also contains 14, 14, 20, 23 scans before second 60.
            @test [stats[a].worn.n for a in WEAR_IDS]==[2004,1988,1820,1995]
        end
        open(joinpath(root,arm,"plot.json"),"w") do io
            JSON3.write(io,compact_paths)
        end
        results[arm]=(;input_sha=endrow.input_sha,source_sha=endrow.source_sha,day=d,
            removed=readrun("arm").removed,people=stats)
        println(arm," ",[(a,s.walk.n,s.worn.n,s.radius_max,s.crossings,s.outside_walk,s.picked) for (a,s) in sort(collect(stats);by=first)])
    end
    open(joinpath(root,"report.json"),"w") do io
        JSON3.pretty(io,results)
    end
end
if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("life_wear_report.jl ROOT ARM ...")
    @testset "food navigation and visual cues" begin
        wear_report(ARGS[1],ARGS[2:end])
    end
end
