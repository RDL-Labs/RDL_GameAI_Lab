# Post-hoc only. Compare both visual proposals with the same rendered
# objects. Pose history and obstacle envelopes never enter the replay.
using Test
include("replay.jl")
include("checks.jl")

function audit_detours(frame)
    start=audit_pose(5)
    (;sec,radius)=frame
    pose=audit_pose(sec)
    dx,dz=pose.x0-start.x0,pose.z0-start.z0
    @assert hypot(start.s-pose.s,start.c-pose.c)<1e-6
    @assert abs(dx*start.c-dz*start.s)<1e-6
    remaining=TEST.goal-(dx*start.s+dz*start.c)
    barrier=observe_barrier(frame.pixels,radius,TEST.goal)
    function routes(goal)
        map(("left","right")) do side
            route=around_estimate(side,barrier,radius,goal;at_us=sec*1_000_000)
            (;side,goal,route.points,clearance(route.points,radius;sec)...)
        end
    end
    (;sec,barrier,relative=routes(TEST.goal),same_endpoint=routes(remaining))
end

dir=isempty(ARGS) ? normpath(joinpath(@__DIR__,"../../../outputs/log-b5")) : ARGS[1]
audit=[audit_detours(f) for f in return_frames(joinpath(dir,"return.json")) if f.sec in (5,7)]
early,late=audit
@testset "B5/B7 route geometry after replay" begin
    @test early.sec==5 && late.sec==7
    @test all(r->r.seat>0 && r.hearth>0,early.relative)
    @test late.same_endpoint[1].seat<0<late.same_endpoint[2].seat
    @test all(r->r.hearth>0,late.same_endpoint)
    @test all(r->r.hearth<0,late.relative)
end
write(joinpath(dir,"replay-clearance.json"),JSON3.write(audit)*"\n")
for row in audit
    println(row.sec," s, width ",row.barrier.right-row.barrier.left,
        ", seat clearance to B5 endpoint ",map(r->r.seat,row.same_endpoint),
        ", hearth clearance to relative endpoint ",map(r->r.hearth,row.relative))
end
