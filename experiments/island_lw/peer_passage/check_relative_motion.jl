using Test
include("relative_motion.jl")

const APPROACH_RULES=merge(gradient_rules,(relative=true,max_step=BODY_ACTION.run_distance))

@testset "Innate closing pressure precedes identity and outcome" begin
    rules=APPROACH_RULES
    @test configured_running_pass(BODY_ACTION,"A",1)===nothing
    run=configured_running_pass(BODY_ACTION,"A",1;enabled=true,relative=true)
    plan=D("action"=>"walk","approach_span"=>.5)
    @test !configured_running_step!(plan,"B",1,run)
    @test !configured_running_step!(plan,"A",2,run)
    @test configured_running_step!(plan,"A",1,run)
    @test !haskey(plan,"approach_span") && plan["action"]=="run"
    pressure(p,v,u)=relative_approach(p,v,u,rules.diameter,rules.step,rules.lookahead)
    p=(0.,2.)
    walk=(0.,rules.step)
    sprint=(0.,rules.max_step)
    @test pressure(p,walk,walk).pressure==pressure(p,sprint,walk).pressure==0.
    @test pressure(p,.-sprint,walk).pressure>pressure(p,.-walk,walk).pressure>0
    @test pressure(p,.-sprint,walk)==pressure(p,.-walk,sprint)
    @test pressure(p,.-sprint,walk).pressure>pressure((1.,2.),.-sprint,walk).pressure
    @test pressure((0.,1.),.-sprint,walk).closest==0.
    @test pressure((0.,1.),.-sprint,walk).finish==1.
    @test pressure(p,(0.,0.),walk).closest==1.5
    @test pressure(p,(1.5,0.),(0.,0.)).pressure==0.
    # Consecutive coarse sightings, same bearing. Own 0.5 step explains
    # part of the band change. No peer plan or real displacement is used.
    view(t,lo,hi)=D("capture_us"=>t,"peers"=>[D("ref"=>"B","angle"=>0.,
        "range_lower"=>lo,"range_upper"=>hi,"distance"=>(lo+hi)/2,"contact"=>hi<=1.25)])
    receipt=D("actor"=>"A","right"=>0.,"forward"=>.5,"yaw"=>0.,
        "before_us"=>0,"after_us"=>1_000_000)
    function arrival(setting)
        reset_gradient!()
        @test only(observed_peers!("A",view(0,2.,4.),nothing,setting)).velocity==(0.,0.)
        only(observed_peers!("A",view(1_000_000,0.,1.25),receipt,setting))
    end
    old=arrival(gradient_rules)
    fresh=arrival(rules)
    @test old.velocity==(0.,-.5)
    @test fresh.velocity==(0.,-1.25)
    @test peer_pressure(fresh,walk,rules)>peer_pressure(old,walk,rules)
    @test peer_pressure(fresh,walk,rules)>=peer_pressure(fresh,walk,gradient_rules)
    @test isempty(observed_peers!("A",nothing,nothing,rules))
    @test only(observed_peers!("A",view(1_000_000,0.,1.25),receipt,rules)).velocity==(0.,0.)
end

@testset "A moving observer sees a runner already approaching" begin
    a,b=LW.IDS[1:2]
    function sample(t,observer,other)
        body=LW.RDLBody.Body(10.,0.,100.,0.)
        scene=(positions=Dict(a=>observer,b=>other),bodies=Dict(a=>body,b=>body),obstacles=(),seconds=t)
        LW.social_sight(scene,a,0.,t*1_000_000;illumination=1.,peer_ids=(a,b))
    end
    # Same two quantized views for both estimates. The world input is used
    # only by the sensor, never by the movement rule.
    previous=sample(0,(0.,0.),(0.,3.))
    current=sample(1,(0.,.5),(0.,1.5))
    own=D("actor"=>a,"before_us"=>0,"after_us"=>1_000_000,"yaw"=>0.,
        "right"=>0.,"forward"=>.5)
    function advance(rules)
        reset_gradient!()
        observed_peers!(a,previous,nothing,rules)
        approaching=only(observed_peers!(a,current,own,rules))
        pressures=Dict()
        choices=gradient_choices([approaching],0.,rules.step,nothing,rules;
            observe_option=(o,_,v)->(pressures[o]=v.risk))
        (;estimated=hypot(approaching.velocity...),direct=pressures[(0.,1.)],
            straight=choices.straight.candidate,side=choices.left.candidate)
    end
    old=advance(gradient_rules)
    now=advance(APPROACH_RULES)
    @test old.estimated==.5 && now.estimated==1.25
    @test now.direct>old.direct
    @test now.straight[2]<1
    println((;old,now))
end

@testset "One outcome, one motion, no parent or side debit" begin
    rules=APPROACH_RULES
    memory=avoidance_memory()
    option=(0.,1.)
    key=avoidance_key("walk",option)
    step=(0.,rules.step)
    track(d)=(id="B",position=(0.,d),velocity=(0.,0.))
    begin_step(t,d)=begin_avoidance!(memory,t,"walk",option,[track(d)],step,rules)
    band(lo,hi)=D("peers"=>[D("ref"=>"B","range_lower"=>lo,"range_upper"=>hi)])
    function scores()
        out=Dict()
        gradient_choices([track(1.5)],0.,rules.step,nothing,rules;memory,action="walk",
            observe_option=(o,_,v)->(out[o]=v))
        out
    end
    baseline=scores()
    begin_step(1,1.5)
    @test isempty(memory.balances)
    @test avoidance_receipt!(memory,1,"walk","performed",true)
    @test avoidance_H(memory,key)≈.6
    @test !avoidance_receipt!(memory,1,"walk","performed",true)
    @test !avoidance_sight!(memory,2,band(0.,1.25))
    @test only(memory.events).expected==1.
    changed=scores()
    @test changed[option].expected<baseline[option].expected
    @test all(changed[o]==baseline[o] for o in keys(changed) if o!=option)
    @test avoidance_H(memory,avoidance_key("run",option))==0.
    begin_step(2,1.5)
    @test !avoidance_receipt!(memory,2,"walk","performed",false)
    @test avoidance_sight!(memory,3,band(0.,1.25))
    @test avoidance_H(memory,key)≈.6
    begin_step(3,3.)
    avoidance_receipt!(memory,3,"walk","performed",false)
    @test avoidance_sight!(memory,4,band(0.,1.25))
    @test avoidance_H(memory,key)≈.6+(.4/1.25-.4/2.5)
    before=avoidance_H(memory,key)
    begin_step(4,1.5)
    avoidance_receipt!(memory,4,"walk","performed",false)
    @test avoidance_sight!(memory,5,nothing)
    @test last(memory.events).status=="interrupted"
    begin_step(5,1.5)
    @test avoidance_receipt!(memory,5,"walk","blocked",true)
    @test avoidance_H(memory,key)==before
    begin_step(6,.625) # already predicted a touch
    @test avoidance_receipt!(memory,6,"walk","performed",true)
    @test avoidance_H(memory,key)≈before
    begin_step(7,.625)
    avoidance_receipt!(memory,7,"walk","performed",false)
    @test avoidance_sight!(memory,8,band(2.,4.))
    @test avoidance_H(memory,key)≈0 atol=1e-12
    begin_step(8,1.5)
    avoidance_receipt!(memory,8,"walk","performed",true)
    @test avoidance_H(memory,key)≈.6
    @test length(memory.events)==8
end

@testset "A single touch does not also debit the side habit" begin
    a,b=LW.IDS[1:2]
    for relative in (false,true)
        setting=configured_running_pass(BODY_ACTION,a,1;enabled=true,relative)
        state=merge(outing_state(20261007,false),(running=setting,))
        owner=state.people[a].side
        attempt=choose_side!(owner,OUTING_MODE,0)
        state.pending[a]=(;peer=b,attempt,turn=first(gradient_rules.angles),travel=.3,gradient=true)
        close_pass!(state,a,0,:touch,.3)
        @test owner.experience[attempt.side].executed==1
        @test owner.loop.methods[attempt.side].H==(relative ? 0. : attempt.expected)
        @test iszero(owner.loop.H) && owner.loop.trial===nothing
    end
end

@testset "Each actor responds to sight before learning from the step" begin
    report=JSON3.read(read(get(ARGS,1,joinpath(@__DIR__,"relative_motion.json"))))
    @test report.source_sha==SPACE_REFERENCE.source_sha
    @test length(report.runs)==18
    for scene in RUN_ENCOUNTERS, mode in ("baseline","speed_only","combined")
        group=filter(r->r.seed==scene.seed && r.mode==mode,report.runs)
        both=only(r for r in group if r.runner===nothing)
        original=first(both.history)
        for i in 1:2
            actor=original.people[i].actor
            sample=only(r for r in group if r.runner==actor)
            start=first(sample.history)
            @test first.(start.paths)==first.(original.paths)
            @test start.people[i].action=="run"
            @test start.people[i].travel>report.walk
            other=3-i
            # A change to the runner's private plan cannot be perceived yet.
            @test start.people[other].decision==original.people[other].decision
            @test start.people[other].speed==original.people[other].speed
        end
        for row in group
            @test [f.t for f in row.history]==collect(scene.t:scene.through)
            @test row.hits==[f.t for f in row.history if !isempty(f.hits)]
            @test row.closest>=report.diameter-1e-10
            @test row.closest==minimum(f->f.gap,row.history)
            for frame in row.history, person in frame.people
                observation=person.feedback
                observation===nothing && continue
                @test mode!="baseline" && observation.source==frame.t
                @test observation.key==[person.action,person.decision.turn,person.decision.pace]
                if observation.evidence=="touch"
                    @test observation.observed==report.diameter
                    @test observation.after≈observation.before+1-report.diameter/max(report.diameter,observation.expected)
                elseif observation.evidence=="sight"
                    @test observation.observed==clamp(observation.expected,observation.band...)
                else
                    @test observation.status=="interrupted" && observation.before==observation.after
                end
            end
        end
    end
end
