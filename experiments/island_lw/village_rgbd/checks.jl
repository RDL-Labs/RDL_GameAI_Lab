using Test
include("camera_checks.jl")
include("vision.jl")
const eye=VillageEyes

function exposures(mesh,balls;pos=(0.,0.),yaw=0.,width=128)
    p=eye.PANEL
    ntuple(i->C.capture(mesh,pos,yaw+(i==1 ? -p.yaw : p.yaw),balls;
        width,hfov=p.hfov,down=p.down,eye=eye.EYE,far=p.far),2)
end

@testset "Village images, isolation, loss of sight and local tracks" begin
    bare,wall=map((false,true)) do solid
        mktemp() do path,io
            if solid
                write(io,htol.(reinterpret(UInt32,Float32[-4,0,2,4,0,2,4,4,2,0x844427,
                    -4,0,2,4,4,2,-4,4,2,0x844427])))
            end
            flush(io)
            C.load_mesh(path)
        end
    end
    plant=eye.plant_parts((x=.25,z=4.,appearance="red_berry_cluster"))
    ripe=vcat(plant.bare,plant.crop)
    food_frame=exposures(bare,ripe)
    @test all(keys(i)==(:rgb,:depth) for i in food_frame)
    @test exposures(wall,ripe)==exposures(wall,plant.bare)
    @test exposures(bare,ripe;yaw=180.)==exposures(bare,();yaw=180.)
    @test isempty(eye.decode(exposures(bare,plant.bare)).clusters)
    @test isempty(eye.decode(exposures(wall,ripe)).clusters)
    @test isempty(eye.decode(map(i->(;rgb=fill(0x00844427,size(i.rgb)),depth=i.depth),food_frame)).clusters)
    blind=eye.decode(map(i->(;rgb=i.rgb,depth=zero(i.depth)),food_frame))
    @test isempty(blind.clusters)
    @test all(r->r["status"]=="unknown",eye.lateral(blind,"test";fine=true)["samples"])
    tracks=eye.Tracks()
    reading=eye.edibles!(tracks,eye.decode(food_frame),(0.,0.),0.)
    @test length(reading.visible)==1
    first_crop=only(reading.visible)
    @test first_crop["appearance"]=="red_berry_cluster"
    @test abs(first_crop["distance"]-4)<.55
    @test first_crop["ref"]==0
    next_frame=eye.decode(exposures(bare,ripe;pos=(0.,.5),yaw=23.))
    @test only(eye.edibles!(tracks,next_frame,(0.,.5),23.).visible)["ref"]==0
    @test isempty(eye.edibles!(tracks,eye.decode(exposures(wall,ripe)),(0.,0.),0.).visible)
    @test isempty(tracks.seen)
    flame=[C.Ball(0,.55,4,.2,0xff7819)]
    @test eye.camp(eye.decode(exposures(wall,flame)))===nothing
    @test 3.7<eye.camp(eye.decode(exposures(bare,flame)))["distance"]<4.1
    opaque=eye.decode(exposures(wall,ripe))
    @test 1.9<opaque.rays[37]<2.1
    @test length(eye.lateral(opaque,"test";fine=true)["samples"])==73
    @test length(eye.ground(opaque,"npc_a",0)["cells"])==15
    @test !isempty(eye.features(opaque,"test",false)["features"])
    # The actor picks an apparent target. Only the world knows the actual
    # site order. Reordering the same plants cannot change a visual track.
    eye.TRACKS["npc_a"]=tracks
    sites=[(x=3.,z=5.),(x=.25,z=4.)]
    @test eye.reach("npc_a",(0.,0.),0,sites)==0
    eye.edibles!(tracks,eye.decode(food_frame),(0.,0.),0.)
    @test eye.reach("npc_a",(0.,0.),0,sites)==2
    @test eye.reach("npc_a",(0.,0.),0,reverse(sites))==1
    # A visible shell edge is not its support point. The second pose was
    # still just outside the unchanged physical pickup radius.
    for width in eye.WIDTHS, (appearance,x,z) in (
        ("ridged_shell",.05576,1.35886), ("ridged_shell",-.41711,1.19933),
        ("red_berry_cluster",-.98220,-.83292), ("red_berry_cluster",-1.44415,-.30664),
        ("ridged_shell",0.,.85), ("red_berry_cluster",0.,.85))
        target=eye.plant_parts((;appearance,x,z))
        yaw=atand(x,z)
        observation=eye.decode(exposures(bare,vcat(target.bare,target.crop);yaw,width))
        guess=only(eye.edibles!(eye.Tracks(),observation,(0.,0.),yaw).visible)
        @test (guess["distance"]<=1.25)==(hypot(x,z)<=1.25)
        @test abs(guess["distance"]-hypot(x,z))<.35
    end
end

@testset "A threshold and a lintel are visible without blocking the opening" begin
    function doorway(bottom,top)
        mktemp() do path,io
            function panel(x1,x2,y1,y2)
                write(io,htol.(reinterpret(UInt32,Float32[
                    x1,y1,.45,x2,y1,.45,x2,y2,.45,0x613829,
                    x1,y1,.45,x2,y2,.45,x1,y2,.45,0x613829])))
            end
            panel(-1,-.2275,0.,1.)
            panel(.2275,1.,0.,1.)
            panel(-.2275,.2275,0.,bottom)
            panel(-.2275,.2275,top,1.)
            flush(io)
            C.load_mesh(path)
        end
    end
    for width in eye.WIDTHS
        open=eye.decode(exposures(doorway(.15,.7175),();width))
        @test open.clearance[3]>1
        @test open.rays[37]>1
        @test open.clearance[2]<1 && open.clearance[4]<1
        @test eye.decode(exposures(doorway(.36,.7175),();width)).clearance[3]<1
        @test eye.decode(exposures(doorway(.15,.63),();width)).clearance[3]<1
    end
end
