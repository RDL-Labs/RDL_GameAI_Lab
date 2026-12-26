using Test, Serialization
include("../../src/lw/LW.jl")

const house=(x=4.,z=0.,radius=.6)
const fire=(0.,0.)
const rows=[LW.D("ref"=>"0","cost"=>1.,"clear"=>true)]
const day=17_280_000_000
function body_with_load(fatigue;wear=0.)
    gut=LW.Digestion(macronutrients=true)
    human=LW.configured_capacity_attach(LW.HumanBody(gut.macro_body.body,gut.macro_body.hours_per_second))
    human.activity_capacity.fatigue=fatigue
    human.activity_capacity.physical.wear=wear
    human
end
function camp(m,body,t;position=(1.,0.),at_home=true,blocked=false,night=false,seed=1,enabled=true,
        returning=true,provision_stay=false)
    LW.configured_camp_break!(m,house,fire,position,0.,rows,t*1_000_000,day,body;
        enabled,at_home,available=true,free=true,blocked,night,seed,returning,provision_stay)
end

@testset "short rest before place choice" begin
    @test LW.short_rest_gradient(0.,0.).probability==0.
    @test LW.short_rest_gradient(.5,0.).probability≈.5
    @test LW.short_rest_gradient(.8,.1).probability>LW.short_rest_gradient(.2,.1).probability
    @test LW.short_rest_gradient(.8,.1).probability>LW.short_rest_gradient(.8,.3).probability
    @test LW.short_rest_load(body_with_load(.4;wear=.5))≈.8
    fresh=body_with_load(0.)
    m=LW.D()
    for t in (0,1,64,128,1024)
        reply=camp(m,fresh,t)
        @test reply.deferred && reply.plan===nothing
    end
    state=m["configured_fire_rest"]
    @test state["choices"]==0 && state["opportunities"]==1
    @test m["configured_house"]["mode"]=="active"
    closed=LW.D("daily_plan"=>LW.D("active"=>LW.D("closed"=>true)))
    @test camp(deepcopy(closed),fresh,0;returning=false).deferred
    @test camp(closed,fresh,0).plan["method"]=="personal_house_return"
    @test closed["configured_fire_rest"]["choices"]==0
    @test closed["configured_fire_rest"]["last_end"]["reason"]=="off_duty"
    @test camp(LW.D(),fresh,0;provision_stay=true).plan["method"]=="personal_house_return"
    @test LW.configured_navigation_priority(true,true,0,"return",nothing;allow_rest=false)===nothing
    @test LW.configured_navigation_priority(true,true,1,"return",nothing;allow_rest=false)["action"]=="deposit"
    @test camp(LW.D(),fresh,0;enabled=false).plan["method"]=="personal_house_return"
    @test camp(LW.D(),fresh,0;night=true).plan["method"]=="personal_house_return"
    @test camp(LW.D(),fresh,0;blocked=true).plan===nothing
    @test camp(LW.D(),fresh,0;at_home=false).plan===nothing
    tired=body_with_load(1.)
    reached=Dict{String,Any}()
    for seed in 1:100
        sample=LW.D()
        reply=camp(sample,tired,0;seed)
        reply.plan===nothing && continue
        reached[reply.plan["method"]]=sample
        length(reached)==2 && break
    end
    @test haskey(reached,"personal_house_return") && haskey(reached,"fire_rest_approach")
    house_map=reached["personal_house_return"]
    @test camp(house_map,tired,128;position=(4.,0.),at_home=false).plan["method"]=="personal_house_rest"
    @test house_map["configured_fire_rest"]["choices"]==1
    m=reached["fire_rest_approach"]
    state=m["configured_fire_rest"]
    rng=copy(state["rng"])
    @test state["last_drive"]["draw"]<state["last_drive"]["probability"]
    @test state["last_place"]["choice"]=="fire"
    first_break=camp(m,tired,1;position=(1.52,0.),at_home=false).plan
    focus=LW.task_focus_state()
    LW.task_focus_record!(focus,first_break,"performed",tired,(1.52,0.),0.,"return",0,0,nothing)
    @test LW.task_focus_continue!(focus,tired,(1.52,0.),0.,"return",1_000_000,nothing)
    @test !LW.task_focus_continue!(focus,fresh,(1.52,0.),0.,"return",2_000_000,nothing)
    @test focus["wakeups"]["recovered"]==1
    @test camp(deepcopy(m),tired,3;at_home=false,night=true,position=(1.52,0.)).plan["method"]=="personal_house_return"
    interrupted=deepcopy(m)
    @test LW.configured_rest_decision!(interrupted,house,fire,(1.52,0.),3_000_000;
        eligible=false,blocked=false,night=false,demand=1.,fatigue_ratio=1.)===:inactive
    @test interrupted["configured_fire_rest"]["choice"]=="none"
    obstructed=deepcopy(m)
    @test LW.configured_fire_rest!(obstructed["configured_fire_rest"],(1.,0.),0.,[],4_000_000)===nothing
    @test obstructed["configured_fire_rest"]["last_end"]["reason"]=="blocked"
    for t in (1,64,128,256,1024)
        reply=camp(m,tired,t;position=(1.52,0.),at_home=false)
        @test reply.plan["method"]=="fire_rest"
        @test LW.configured_rest_recovered(LW.D("plan"=>reply.plan),fresh)
        @test !LW.configured_rest_recovered(LW.D("plan"=>reply.plan),tired)
    end
    @test state["choices"]==state["opportunities"]==1 && state["rng"]==rng
    io=IOBuffer();serialize(io,m);seekstart(io);restored=deserialize(io)
    @test camp(restored,tired,1030;position=(1.52,0.),at_home=false).plan["method"]=="fire_rest"
    @test restored["configured_fire_rest"]["rng"]==rng
    @test camp(restored,tired,1031;blocked=true).plan===nothing
    @test restored["configured_fire_rest"]["choice"]=="none"
    @test camp(restored,tired,1032;at_home=false).plan===nothing
    legacy=deepcopy(m);legacy["configured_fire_rest"]["until"]=typemax(Int)
    @test camp(legacy,fresh,2).deferred
    @test !haskey(legacy["configured_fire_rest"],"until")
    ongoing=deepcopy(m)
    @test camp(ongoing,fresh,1031;position=(1.52,0.),at_home=false).deferred
    m["daily_plan"]=LW.D("active"=>LW.D("closed"=>true))
    @test camp(m,fresh,1031;position=(1.52,0.),at_home=false).plan["method"]=="personal_house_return"
    @test state["last_end"]["reason"]=="recovered" && state["rng"]==rng
end
