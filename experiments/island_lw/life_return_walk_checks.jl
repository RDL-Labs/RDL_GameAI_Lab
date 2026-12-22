# The reference is the candidate-local lookup from b62505ed.
using Test, Random
include("four_actors.jl")
const D=LW.D

function original_destination(edges,ids,anchor,angle,span)
    endpoints=String[]
    for id in ids
        e=get(edges,id,nothing)
        e===nothing && continue
        e["action"]=="walk" && abs(LW.wrap_angle(anchor+e["offset"]-angle))<=7.5 &&
            abs(e["distance"]-span)<=.1 && push!(endpoints,e["to"])
    end
    unique!(endpoints)
    length(endpoints)==1 ? only(endpoints) : nothing
end

struct CountReturnReads
    edges::D
    reads::Vector{String}
end
function Base.get(counter::CountReturnReads,key,default)
    push!(counter.reads,key)
    get(counter.edges,key,default)
end

@testset "One outgoing read per decision, no cached judgement" begin
    edges=D("left"=>D("action"=>"walk","to"=>"home","offset"=>2.,"distance"=>.5),
        "same"=>D("action"=>"walk","to"=>"home","offset"=>2.,"distance"=>.5),
        "turn"=>D("action"=>"scan"),"far"=>D("action"=>"walk","to"=>"else","offset"=>2.,"distance"=>2.))
    ids=["missing","left","turn","far","same"]
    counter=CountReturnReads(edges,String[])
    s=D("edges"=>counter,"nodes"=>D("home"=>D("home"=>true)))
    # No chain edges here. All edge reads belong solely to endpoint lookup.
    state=D("outgoing"=>D("here"=>ids),"known"=>0,"unknown"=>0,"evaluated"=>0,
        "records"=>Any[],"paths"=>D("home"=>D("path"=>String[],"energy"=>2.)))
    ctx=(;state,frame=(key="here",anchor=177.),current=nothing)
    walk(cost)=D("action"=>"walk","priority"=>1.,"approach_angle"=>-181.,
        "mb_parent_estimate"=>D("energy"=>cost))
    project!(cs)=LW.mb_project_return!(s,cs,ctx,25.,10)
    project!([D("action"=>"scan","priority"=>1.),merge(walk(1.),D("mb_expected"=>"home"))])
    @test isempty(counter.reads)
    pair=[walk(1.),walk(10.)]
    @test project!(pair)===pair
    @test counter.reads==ids
    first_out,second_out=getindex.(pair,"mb_return_outlook")
    @test first_out["margin"]==22. && second_out["margin"]==13.
    @test first_out!==second_out && pair[1]["priority"]>pair[2]["priority"]
    @test first_out!==pair[1]["mb_parent_estimate"]["return_home"]
    @test state["known"]==3 && state["unknown"]==1
    known()=only(project!([walk(1.)]))["mb_return_outlook"]["status"]=="observed_chain"
    edges["same"]["to"]="else"
    @test !known()
    delete!(edges,"same")
    @test known()
    s["nodes"]["home"]["home"]=false
    @test !known()
    s["nodes"]["home"]["home"]=true
    push!(state["paths"]["home"]["path"],"broken")
    @test !known()
    @test last(counter.reads)=="broken"
    empty!(state["outgoing"])
    empty!(counter.reads)
    @test !known() && isempty(counter.reads)
end

@testset "Projection matches the original wrap, span and ambiguity rules" begin
    rng=Xoshiro(501)
    for n in (0,1,2,25,512), anchor in (0.,-179.,177.5)
        ids=string.(1:n)
        edges=D(id=>D("action"=>"walk","to"=>string(rand(rng,1:4)),
            "offset"=>rand(rng,-180:180)*1.,"distance"=>rand(rng,(.1,.5,.6))) for id in ids)
        n>0 && (edges["1"]=D("action"=>"walk","to"=>"a","offset"=>0.,"distance"=>.1))
        walks=LW.mb_return_walks(edges,ids,anchor)
        for angle in (anchor-7.5,anchor+7.5,anchor+7.50000001,anchor-360.,LW.ANGLES...,rand(rng)*360),
            span in (0.,.1,.2,nextfloat(.2),.5,.6)
            @test LW.mb_return_destination(walks,angle,span)==original_destination(edges,ids,anchor,angle,span)
        end
    end
end
