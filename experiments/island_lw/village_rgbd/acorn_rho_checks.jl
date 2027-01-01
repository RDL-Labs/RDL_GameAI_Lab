# Standalone CPU checks. The same taught relation and plots are used at
# both resolutions. Only a voluntary look_down changes the pupil's lens.
include("acorn_checks.jl")

function nut_checks()
    (;scale,standard,detail)=NUT_TRIAL
    println((;NUT_TRIAL,down=GROVE_OPTICS.down,hfov=GroveEye.PANEL.hfov,
        fixed=(:demonstration,:lesson_poses,:test_placement),plots=GROVE_PLOTS))
    # Recreate just the tree and A's pose in the previous 245th second.
    # Compare the centre travel strip before any decision. No other props.
    position=(-18.1281138869856,-1.0194814257865275)
    heading=-126.68601181535801
    function strip(size_factor)
        GroveEye.ACORN_SCALE[]=size_factor
        tree=grove_tree((-19.,-1.);stock=1)
        balls=vcat(tree.bare,tree.crop)
        panel=GroveEye.PANEL
        images=map((-panel.yaw,panel.yaw)) do turn
            GroveCam.capture(GROVE_MESH,position,heading+turn,balls;
                width=standard,panel.down,panel.hfov,eye=GroveEye.EYE,far=panel.far)
        end
        (;height=GroveEye.decode(images).low[3],tree)
    end
    old=strip(1.)
    tiny=strip(scale)
    @test old.height>GroveEye.STEP_OVER && tiny.height==0
    @test old.tree.bare==tiny.tree.bare
    @test length(old.tree.crop)==length(tiny.tree.crop)==12
    for (before,after) in zip(old.tree.crop,tiny.tree.crop)
        @test (before.x,before.z,before.color)==(after.x,after.z,after.color)
        @test after.y≈scale*before.y && after.radius≈scale*before.radius
    end
    println((;old_low=old.height,tiny_low=tiny.height))
    GROVE_LESSON_WIDTH[]=detail
    memory=LW.mb_map_state(PUPIL)
    lesson=grove_lesson!(memory,configured_acorn_lesson(;enabled=true))
    @test lesson.teacher_count==1 && last(lesson.frames).held
    practice=grove_run!(memory,lesson.scene)
    @test practice.picked==1 && practice.stock==[0,0]
    @testset "Central projection and peripheral evidence" begin
        balls=grove_balls(grove_plot(2.,5.))
        photo(foveated)=grove_photo(GROVE_MESH,balls,(1.6,4.),22.;focus=true,foveated)
        full=photo(false)
        narrow=photo(true)
        rows,cols=size(full.image.depth)
        center(arr)=arr[rows÷4+1:3rows÷4,cols÷4+1:3cols÷4]
        @test narrow.image.rgb==center(full.image.rgb)
        @test narrow.image.depth≈center(full.image.depth)
        @test size(narrow.periphery.image.depth)==(standard÷2,standard)
        # Occluded center, clear periphery. One inspection, no negative H.
        blind=grove_foveated_photo(GROVE_OPTICS.down) do width,hfov
            dims=(width÷2,width)
            (;rgb=fill(GroveCam.GROUND_COLOR,dims),
                depth=fill(width==standard ? .6f0 : 0f0,dims))
        end
        @test count(>(0),blind.periphery.image.depth)==3standard^2÷8
        obs=grove_read(blind)
        @test obs.floor_pixels==0 && isempty(obs.fruits)
        state=LW.D("inspection"=>LW.forecast_difference_state(),"look_expected"=>.6)
        @test !grove_inspect!(state,lesson.indicated,obs,1)
        @test state["inspection"]["H"]==0
        # A peripheral patch survives, a second coarse copy in the center does not.
        blind.periphery.image.rgb[32:33,15:17].=0xd38230
        blind.periphery.image.rgb[32:33,60:62].=0xd38230
        found=grove_read(blind)
        @test found.outer_fruits==1 && only(found.fruits).pixels==6
    end
    central_picks=0
    for (absx,z) in GROVE_PLOTS, side in (-1,1)
        x=side*absx
        GROVE_LESSON_WIDTH[]=standard
        low=grove_probe(memory,x,z)
        GROVE_LESSON_WIDTH[]=detail
        high=grove_probe(memory,x,z)
        depleted=grove_probe(memory,x,z;stock=0)
        central=grove_run!(deepcopy(memory),grove_plot(x,z);foveated=true)
        central_empty=grove_run!(deepcopy(memory),grove_plot(x,z;stock=0);foveated=true)
        firstlook(run)=findfirst(row->row.focused,run.trace)
        step=firstlook(low.run)
        @test step!==nothing && step==firstlook(high.run)
        @test low.run.trace[1:step-1]==high.run.trace[1:step-1]
        @test low.run.trace[step].position==high.run.trace[step].position
        @test low.run.trace[step].heading==high.run.trace[step].heading
        @test low.first_nuts==high.first_nuts==0
        @test !low.match && low.remaining==1
        @test high.match && high.remaining==0 && high.inventory==[ACORN_PRESET]
        @test isempty(depleted.inventory) && !("pickup" in depleted.actions)
        @test firstlook(central)==step
        @test central.trace[1:step-1]==high.run.trace[1:step-1]
        @test central.trace[step].position==high.run.trace[step].position
        @test central.trace[step].heading==high.run.trace[step].heading
        @test isempty(central_empty.inventory) && all(t->t.act!="pickup",central_empty.trace)
        @test central.picked===nothing ? central.stock[1]==1 :
            central.stock[1]==0 && central.inventory==[ACORN_PRESET] && central.trace[step].nuts>0
        central_picks+=central.picked!==nothing
        println((;x,z,step,standard=low.actions,detail=high.actions,
            visible=high.run.trace[step].nuts,empty=depleted.actions[end],
            center_visible=central.trace[step].nuts,center_action=last(central.trace).act))
    end
    println((;GROVE_FOVEA,central_picks))
end

@testset "Acorn size, sight and independent pickup" begin
    try
        nut_checks()
    finally
        GroveEye.ACORN_SCALE[]=1.
        GROVE_LESSON_WIDTH[]=last(GroveEye.WIDTHS)
    end
end
