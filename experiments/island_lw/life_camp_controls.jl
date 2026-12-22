# 暫定固定の切り分け検査。--controls 時だけ、使い捨ての試験内で候補の
# 重複と弱い光の影響を分ける。既定は無介入。実座標は結果集計にだけ使う。
# 通常LWの行動規則には採用せず、将来の関係単位の候補評価と比較するために残す。
using Test
const camp_arm=Ref(:normal)
const contrast_counts=zeros(Int,2)
const camp_duration=1200
struct EndCampContrast <: Exception end

function configured_camp_contrast!(loop,options)
    if camp_arm[] in (:no_dim,:both)
        dim(p)=p["action"]=="walk" && startswith(p["method"],"cue:light:dim:")
        n=count(dim,options)
        if 0<n<length(options)
            filter!(!dim,options)
            contrast_counts[1]+=n
        end
    end
    if camp_arm[] in (:group_worn,:both)
        worn=findall(p->startswith(p["method"],"cue:surface:worn_ground:"),options)
        length(worn)>1 || return
        # One relation gets the mass of the strongest direction. Within it,
        # preserve the relative scores, candidate order and single RNG draw.
        scores=[LW.method_score_parts(loop,options[i]).score for i in worn]
        cost=log(sum(exp.(scores.-maximum(scores))))
        for i in worn
            p=copy(options[i])
            p["observation_log_prior"]=get(p,"observation_log_prior",0.)-cost
            options[i]=p
        end
        contrast_counts[2]+=1
    end
end

function contrast_metrics(rows)
    @assert length(rows)==camp_duration
    distances=[hypot((Tuple(r.position).-LW.ISLAND_DISTRICT.local_home)...) for r in rows]
    outside=findall(>(LW.ISLAND_DISTRICT.clearing),distances)
    methods=[something(r.sig[6],"-") for r in rows if length(r.sig)>=6 && r.sig[2]=="food"]
    (;radius_max=maximum(distances),outside_s=length(outside),
      first_outside_after=isempty(outside) ? nothing : first(outside),
      worn=count(m->startswith(m,"cue:surface:worn_ground:"),methods),
      dim_walk=count(r->length(r.sig)>=6 && r.sig[2]=="food" && r.sig[3]=="walk" &&
          startswith(something(r.sig[6],"-"),"cue:light:dim:"),rows),
      walk=count(r->length(r.sig)>=3 && r.sig[3]=="walk",rows),
      picked=count(r->length(r.sig)>=5 && r.sig[5]=="picked_up",rows),
      filtered=contrast_counts[1],grouped=contrast_counts[2])
end

function camp_contrasts(prefix,out)
    archive=joinpath(prefix,"joined-500.jls")
    input=JSON3.read(read(joinpath(prefix,"input.json"),String))
    normal=collect(Iterators.take((JSON3.read(l) for l in eachline(joinpath(out,"steps.jsonl"))),camp_duration))
    arms=Dict{String,Any}("normal"=>contrast_metrics(normal))
    for arm in (:group_worn,:no_dim,:both)
        GC.gc()
        joined=deserialize(archive)
        @assert LW.island_life_check_resume(joined,input,Deer)==5 && !joined.island.deer_enabled
        rows=NamedTuple[]
        function observe_tick(stamp,w,previous,receipts,activity,cargo)
            push!(rows,(;position=w.positions[CAMP_ACTOR],sig=previous[CAMP_ACTOR]))
            length(rows)==camp_duration && throw(EndCampContrast())
        end
        camp_arm[]=arm
        fill!(contrast_counts,0)
        try
            @test_throws EndCampContrast LW.island_life_continue!(joined,input;ecology=Deer,observe_tick)
        finally
            camp_arm[]=:normal
        end
        @test all(r->Tuple(normal[r].position)==rows[r].position,1:60)
        arms[string(arm)]=contrast_metrics(rows)
        println(arm," ",arms[string(arm)]);flush(stdout)
    end
    life_write(joinpath(out,"controls.json"),(;seconds=camp_duration,arms))
end
