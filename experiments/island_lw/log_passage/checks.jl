# Independent audit only, after the predictions. Use the eye-record pose and
# model envelope, never the estimated footprint, to check the two detours.
function audit_pose(sec)
    eye=JSON3.read(read(joinpath(@__DIR__,"../../../gui-p5/village/eyes-sample.json"),String))
    pose=only(s for s in eye.scenes if s.actor=="B" && s.trial=="return" && s.sec==sec)
    s,c=sincos(pose.yaw)
    x0=pose.origin[1]+pose.eye.right*c-pose.eye.forward*s
    z0=pose.origin[3]-pose.eye.right*s-pose.eye.forward*c
    (;x0,z0,s,c,spacing=eye.lens.step)
end

function clearance(points,radius;sec=5)
    (;x0,z0,s,c,spacing)=audit_pose(sec)
    # props.js logSeat(-1.1, 2.4, -.33); conservative box around bark & end caps.
    sn,cs=sincos(-.33)
    # The 0.05 visitor grid is coarser than the apparent lateral clearance.
    # Refine it 10x, still subtracting a full spacing to bound intervals too.
    # This changes only the independent geometry check, not the actor's paths.
    step=spacing/10
    seat=fire=Inf
    for (a,b) in zip(points,Iterators.drop(points,1))
        n=ceil(Int,hypot(b[1]-a[1],b[2]-a[2])/step)
        for t in range(0.,1.;length=n+1)
            right,ahead=a .+ t.*(b .- a)
            x=x0-right*c+ahead*s
            z=z0+right*s+ahead*c
            along=cs*(x+1.1)-sn*(z-2.4)
            across=sn*(x+1.1)+cs*(z-2.4)
            seat=min(seat,hypot(max(0.,abs(along)-.845),max(0.,abs(across)-.262))-radius)
            # ramble.js incorporates body clearance in its hearth barrier.
            fire=min(fire,hypot(x,z)-1.43)
        end
    end
    (seat=seat-step,hearth=fire-step)
end

function sensitivity(report)
    (;obstacle,radius,goal,body_height)=report
    # Change the estimate alone, allowing the hidden far edge to follow it.
    thickness=map((.8,1.,1.2)) do factor
        depth=obstacle.depth*factor
        altered=merge(obstacle,(;depth,far=obstacle.far+(depth-obstacle.depth)/2))
        r=compare_passage(altered,radius,"depth";goal)
        (;depth,r.cross,r.detour)
    end
    # Isolate the role of reach. Hold the footprint, viewpoint and load fixed.
    stature=map((.8,1.,1.2)) do factor
        h=body_height*factor
        r=compare_passage(obstacle,radius,"height";stature=h,goal)
        (;height=h,r.cross,r.detour)
    end
    audit=[(;o.key,clearance(o.points,radius)...) for o in report.rows[2].options[4:5]]
    (;thickness,stature,audit)
end

function verify(input,report,checks)
    (;obstacle,radius,goal,body_height,rows)=report
    low,base,high,control=rows
    @testset "B5: same target, height and effort" begin
        @test obstacle.front≈input.front
        @test obstacle.front≈2.646389257629764 atol=.01
        @test obstacle.left<0<obstacle.right
        @test 0<obstacle.near<obstacle.far<goal<input.reach
        @test 0<obstacle.height<body_height
        @test obstacle.columns>1
        @test observe_barrier([],radius,goal)===nothing
        @test observe_barrier([[1,1,0.,.5,3.]],radius,goal)===nothing
        @test observe_barrier([[1,1,2.,.5,3.],[1,2,2.,.4,2.9]],radius,goal)===nothing
        @test observe_barrier(reverse(collect(input.pixels)),radius,goal)==obstacle
        @test compare_passage(nothing,radius,"unknown")===nothing
        @test all(c->c.seat>0 && c.hearth>0,checks.audit)
        @test clearance(base.options[1].points,radius).seat<0
        @test issorted([r.detour for r in checks.stature];rev=true)
        @test issorted([r.detour for r in checks.thickness])
        @test low.detour<base.detour<high.detour
        @test base.detour>control.detour
        for r in rows
            @test r.ratio≈r.height/body_height
            @test sum(o.count for o in r.options)==TEST.repetitions
            @test sum(o.probability for o in r.options)≈1
            @test all(o->o.points[1]==(0.,0.) && o.points[end]==(0.,goal),r.options)
            # Group choice is invariant to the number of variants per group.
            best_over=maximum(o.score for o in r.options[1:3])
            best_walk=maximum(o.score for o in r.options[4:5])
            @test [r.cross,r.detour]≈relational_score_distribution([best_over,best_walk])
            for o in r.options
                @test abs(o.count/TEST.repetitions-o.probability)<.04
                @test 0<o.success<=1
                @test o.distance<=o.seconds<=TEST.horizon
                @test o.energy≈o.distance-o.span+o.multiplier*o.span
                @test o.score≈-(o.energy+TEST.seconds_price*o.seconds+o.progress_loss)
            end
        end
        for (i,mode) in enumerate(TEST.modes)
            a,b,c,d=map(r->r.options[i],rows)
            @test mode.energy[1]<=a.multiplier<b.multiplier<c.multiplier<=mode.energy[2]
            @test a.seconds<b.seconds<c.seconds
            @test a.success>b.success>c.success
            @test b.success==d.success && b.seconds==d.seconds
            @test d.energy==goal && d.multiplier==1.
            @test d.score-b.score≈b.energy-d.energy
        end
        for i in 4:5
            @test all(r->r.options[i].score==base.options[i].score,rows)
        end
        mirror=merge(obstacle,(left=-obstacle.right,right=-obstacle.left))
        flipped=compare_passage(mirror,radius,"mirror")
        @test flipped.cross≈base.cross
        @test flipped.options[4].probability≈base.options[5].probability
        @test flipped.options[5].probability≈base.options[4].probability
    end
end
