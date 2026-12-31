using Test
include("acorn_day.jl")

@testset "Lesson belongs to the observer, never to the village inventory" begin
    maps=Dict(a=>LW.mb_map_state(a) for a in LW.IDS)
    acorn_reset!()
    acorn_prepare!(maps)
    for a in LW.IDS
        @test maps[a]["actor"]==a
        state=LW.processing_observation_state!(maps[a],GATHER)
        @test state["last_us"]===state["trace"]===nothing
        @test isempty(state["records"]) && !haskey(maps[a],"tree_encounters")
        relation=grove_relation(maps[a])
        @test relation["teachers"]==Dict("instructor"=>1)
        @test relation["self_successes"]==1
    end
    LW.processing_self_success!(grove_relation(maps[first(LW.IDS)]),1.)
    @test grove_relation(maps[last(LW.IDS)])["self_successes"]==1
    @test acorn_report().actors[first(LW.IDS)]["practice_picks"]==1
end

@testset "Hypotheses steer search but cannot authorize a pickup" begin
    a=first(LW.IDS)
    blank=LW.mb_map_state(a)
    maps=Dict(id=>LW.mb_map_state(id) for id in LW.IDS)
    acorn_reset!()
    acorn_prepare!(maps)
    eye=ACORN_EYES[a]
    # Real two-panel projection, with no fruit on the tree.
    tree=grove_tree((2.,4.))
    heading=0.
    images=ntuple(i->grove_photo(GROVE_MESH,tree.bare,(0.,0.),i==1 ? -45. : 45.).image,2)
    obs=GroveEye.decode(images)
    push!(obs.clusters,GroveEye.Cluster(2,0.,1.,1,1.))
    acorn_capture!(a,images,obs,(0.,0.),heading)
    ids=(a,"npc_b","npc_c","npc_d")
    gaze=acorn_gaze(ids,Dict(a=>true))
    @test gaze[1]==(yaw=heading,down=GroveEye.PANEL.down,width=size(images[1].depth,2),foot=nothing)
    @test all(isnothing,gaze[2:end])
    @test all(isnothing,acorn_gaze(ids,Dict()))
    @test !any(c->c.kind==2,obs.clusters)
    @test isempty(eye["reading"].fruits) && !isempty(eye["reading"].stems)
    @test acorn_interest!(eye,blank,heading)===nothing && eye["walk"]===nothing
    @test acorn_interest!(eye,maps[a],heading)===nothing && eye["walk"]!==nothing
    steps=[LW.D("action"=>"walk","direction"=>j-1,"priority"=>1.) for j in eachindex(LW.ANGLES)]
    acorn_directions!(a,steps)
    @test length(steps)==length(LW.ANGLES)
    @test LW.ANGLES[argmax(c["priority"] for c in steps)]>0
    @test all(c->!haskey(c,"food_ref"),steps)
    @test acorn_track!(eye["trees"],grove_turn(only(eye["reading"].stems).point,-40.),40.)==1
    @test length(eye["trees"])==1
end

@testset "Head-on stem at B's first failed reach survives the seam" begin
    a=first(LW.IDS)
    tree=grove_tree((0.,1.358);stock=1)
    parts=vcat(tree.bare,tree.crop)
    images=ntuple(i->grove_photo(GROVE_MESH,parts,(0.,0.),i==1 ? -45. : 45.).image,2)
    obs=GroveEye.decode(images)
    acorn_capture!(a,images,obs,(0.,0.),0.)
    reading=ACORN_EYES[a]["reading"]
    @test length(reading.stems)==1 && !isempty(reading.fruits)
    @test grove_norm(only(reading.stems).point)>GROVE_REACH
    tracks=GroveEye.Tracks()
    frame=GroveEye.edibles!(tracks,obs,(0.,0.),0.)
    cue=only(acorn_visible!(frame,tracks,reading,0.).visible)
    @test cue["distance"]>GROVE_REACH
    @test grove_norm(tracks.seen[cue["ref"]])<GROVE_REACH
    @test LW.configured_near_food(false,cue,Dict())===nothing
end

@testset "Local aim and support are distinct, exposures share odometry only once" begin
    tracks=GroveEye.Tracks()
    # Keep a regular edible visible when adding two images of the same nut.
    frame=GroveEye.edibles!(tracks,(clusters=[GroveEye.Cluster(1,.5,2.,5,2.)],),(0.,0.),90.)
    fresh=(point=(0.,.32),pixels=20)
    stem=(point=(0.,1.1),)
    @test acorn_visible!(frame,tracks,(stems=[stem],fruits=[]),90.)===frame
    merged=acorn_visible!(frame,tracks,(stems=[stem],fruits=[fresh,fresh]),90.)
    @test length(merged.visible)==2
    nut,berry=merged.visible
    @test nut["ref"]!=berry["ref"] && nut["distance"]==1.1
    @test tracks.seen[nut["ref"]]==(.32,0.)
    @test tracks.seen[berry["ref"]]==(2.,-.5)
    empty=GroveEye.edibles!(tracks,(clusters=GroveEye.Cluster[],),(.5,0.),90.)
    @test isempty(empty.visible) && isempty(tracks.seen)
    @test tracks.points[1]==(1,1.5,-.5)
    acorn_reset!()
    @test isempty(ACORN_STATS) && isempty(ACORN_EYES)
end
