# Offline only. Use the actual peer displacement as a sensitivity check,
# never as input to the inhabitants or a claim of advance knowledge.
include("trace_mutual.jl")

function from_view(v,yaw)
    sn,cs=sincosd(yaw)
    x,z=v
    (x*cs-z*sn,x*sn+z*cs)
end

function mutual_scores(self,other,prev_self,prev_other,rules)
    d=self.decision
    tr=only(d.tracks)
    rel=Tuple(other.position).-Tuple(self.position)
    actual=from_view(rel,d.yaw)
    velocity=from_view(Tuple(other.delta),d.yaw)
    field=(clearance=d.clearance,range=d.range)
    track=(position=Tuple(tr.position),velocity=Tuple(tr.velocity))
    sight=only(d.sight)
    @assert sight.id==other.decision.actor && d.selected.t==mutual.event.start
    @assert length(d.options)==length(d.alternatives)==19
    costs=map(d.options,d.alternatives) do c,alt
        step=Tuple(c.step)
        center=hypot((track.position.-step)...)
        surface=max(0.,center-rules.diameter/2)
        body=LW.rho_boundary_repulsion(surface,field.clearance,field.range)
        motion=peer_pressure(track,step,rules)
        @assert max(motion,body)==c.risk && c.score==c.progress-(c.risk+c.extra)
        gap=passage_gap(rel,rel.+Tuple(other.delta).-Tuple(alt.delta))
        selected=(c.turn,c.pace)==(d.selected.turn,d.selected.pace)
        if selected
            @assert c.risk==d.selected.remaining && alt.clear
            @assert hypot((Tuple(alt.delta).-Tuple(self.delta))...)<1e-12
        end
        (;c.turn,c.pace,c.progress,motion,body,c.risk,c.extra,c.score,selected,
          alt.clear,gap_with_recorded_peer=gap)
    end
    chosen=only(c for c in costs if c.selected)
    @assert chosen.score==maximum(c->c.score,costs)
    @assert all(c->c.clear,costs)
    step=Tuple(only(c for c in d.options if (c.turn,c.pace)==(chosen.turn,chosen.pace)).step)
    function rescore(position,v)
        variants=map(d.options,costs) do c,test
            risk=peer_cost((;position,velocity=v),Tuple(c.step),rules,field)
            (;c.turn,c.pace,risk,score=c.progress-(risk+c.extra),test.gap_with_recorded_peer)
        end
        best=argmax(c->c.score,variants)
        (;best,original_choice=only(c for c in variants if (c.turn,c.pace)==(chosen.turn,chosen.pace)))
    end
    previous=if any(p->p.id==tr.id,prev_self.decision.sight)
        old=only(prev_self.decision.tracks)
        own=from_view(Tuple(prev_self.delta),prev_self.decision.yaw)
        turn=d.yaw-prev_self.decision.yaw
        stationary=from_view(Tuple(old.position).-own,turn)
        # Reconstruct the estimator from the logged observation and self movement.
        p=D("ref"=>sight.id,"angle"=>sight.angle,"distance"=>sight.distance,
            "range_lower"=>first(sight.band),"range_upper"=>last(sight.band),"contact"=>tr.near)
        receipt=D("right"=>own[1],"forward"=>own[2],"yaw"=>turn)
        estimate=peer_estimate(p,Tuple(old.position),receipt,rules)
        @assert hypot((estimate.velocity.-track.velocity)...)<1e-12
        @assert hypot((estimate.position.-track.position)...)<1e-12
        recorded=from_view(Tuple(prev_other.delta),d.yaw)
        (;stationary_distance=hypot(stationary...),stationary_bearing=atand(stationary...),
            recorded,rescored=rescore(track.position,recorded))
    else
        @assert track.velocity==(0.,0.)
        nothing
    end
    variants=(position=rescore(actual,track.velocity),velocity=rescore(track.position,velocity),
        both=rescore(actual,velocity))
    predicted_finish=track.position.+track.velocity.-step
    (;d.actor,d.action,d.method,d.intent,d.rho,d.range,d.clearance,sight,d.prior_side,d.best,d.lottery,
        estimated_distance=hypot(track.position...),bearing=atand(actual...),estimated_velocity=track.velocity,
        actual_velocity=velocity,estimated_end=hypot(predicted_finish...),
        estimated_min=passage_gap(track.position,predicted_finish),
        min_if_peer_stops=passage_gap(rel,rel.-Tuple(self.delta)),previous,costs,variants)
end

function analyze_mutual()
    r=JSON3.read(read(joinpath(gradient_dir,"mutual_raw.json")))
    @assert r.seed==mutual.seed && r.diameter==gradient_rules.diameter
    hit=only(h for h in r.history if h.t==r.event.start)
    a,b=hit.actors
    pa,pb=only(h for h in r.history if h.t==r.event.start-1).actors
    rows=(mutual_scores(a,b,pa,pb,gradient_rules),mutual_scores(b,a,pb,pa,gradient_rules))
    history=map(r.history) do h
        actors=map((1,2)) do i
            self,other=h.actors[i],h.actors[3-i]
            d=self.decision
            relative=from_view(Tuple(other.position).-Tuple(self.position),d.yaw)
            tr=get(d,:tracks,nothing)
            estimated=tr===nothing ? nothing : hypot(only(tr).position...)
            (;self.position,self.delta,d.actor,d.yaw,d.action,d.method,d.intent,
                bearing=atand(relative...),d.sight,estimated,selected=get(d,:selected,nothing))
        end
        (;h.t,h.before,h.closest,h.after,actors)
    end
    for row in rows
        @assert only(c for c in row.costs if c.selected).gap_with_recorded_peer≈hit.closest
        println((;row.actor,row.estimated_distance,row.estimated_min,row.min_if_peer_stops,row.previous))
    end
    data=(;r.seed,r.source_sha,r.checked,r.diameter,r.event,history,rows)
    write(joinpath(gradient_dir,"mutual.json"),JSON3.write(data)*"\n")
end

analyze_mutual()
