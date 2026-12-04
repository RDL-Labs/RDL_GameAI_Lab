# Local authored classroom only. No normal LW include, run or clock is changed.
# The teacher's words, gestures, joint attention and daily timetable are fixed
# teaching inputs. Learners start without names and retain their own observed MBs.
const SVT_FIXTURE_RULES=(day_us=86_400_000_000,frame_us=1_000_000,
    camp_name="ひだまり",far_distance=100.,illumination=1.)

svt_field(value,key)=value isa NamedTuple ? getproperty(value,Symbol(key)) : value[String(key)]
svt_memory(state)=state["symbol_mb_language"]["memory"]
svt_roundtrip(value)=begin stream=IOBuffer();serialize(stream,value);seekstart(stream);deserialize(stream) end
svt_bytes(value)=begin stream=IOBuffer();serialize(stream,value);take!(stream) end

function social_training_fixture(;days=5,seed=73,camp_name=SVT_FIXTURE_RULES.camp_name,
        no_camp=String[],enabled=true,terms=LW.SOCIAL_VOCABULARY_TRAINING_TERMS)
    length(LW.IDS)>=3 || error("social training fixture requires three learners")
    learners=collect(LW.IDS[1:3]);teacher="social_training_teacher"
    ids=vcat(learners,[teacher])
    world=LW.world(true);empty!(world.obstacles)
    for actor in keys(world.positions)
        world.positions[actor]=(SVT_FIXTURE_RULES.far_distance,SVT_FIXTURE_RULES.far_distance)
    end
    world.positions[teacher]=(0.,.8)
    world.bodies[teacher]=deepcopy(world.bodies[first(learners)])
    for (index,actor) in enumerate(learners)
        world.positions[actor]=((index-2)*.35,0.)
    end
    landmarks=LW.prepare_landmark_objects([
        (x=-2.,z=5.,radius=.7,height=4.,color="orange"),
        (x=2.,z=6.,radius=.8,height=5.,color="cyan"),
        (x=0.,z=8.,radius=.6,height=7.,color="amber")])
    states=Dict(actor=>LW.incidental_item_state(actor,seed+index) for (index,actor) in enumerate(learners))
    maps=Dict(actor=>LW.mb_map_state(actor) for actor in learners)
    yaw=Dict(actor=>0. for actor in learners)
    for (index,actor) in enumerate(learners)
        state=states[actor]
        LW.configured_alphabet_setup!(state,true;symbol_mb=true,seed=seed+index)
        LW.configured_social_training_setup!(state,enabled;days)
        own_map=maps[actor];own_map["place_mb"]=LW.mb_place_state()
        if !(actor in no_camp)
            observed=LW.landmark_fan(landmarks,world.positions[actor],yaw[actor],"ob:0:$actor";
                all_colors=true,illumination=SVT_FIXTURE_RULES.illumination)
            LW.mb_observe!(own_map,observed,0)
            LW.mb_place_collect!(own_map["place_mb"],own_map,0)
        end
    end
    schedule=LW.configured_social_training_schedule(;days,camp_name,terms)
    (;world,states,maps,teacher,learners,ids,yaw,landmarks,schedule,days,no_camp=Set(no_camp),
        records=Any[],daily=Any[])
end

function social_training_frame(fixture,row,index)
    day=Int(svt_field(row,"day"));concept=String(svt_field(row,"concept"))
    now=Int(svt_field(row,"us"))
    event=(id="social-course:$day:$index",speaker=fixture.teacher,
        text=String(svt_field(row,"text")),us=now)
    # This gesture is a public performance cue. The concept remains audit-only.
    demo=(motion=svt_field(row,"motion"),speaker=event.speaker,us=event.us)
    (;day,concept,now,event,demo)
end

function social_training_refresh!(fixture,actor,now)
    observed=LW.landmark_fan(fixture.landmarks,fixture.world.positions[actor],fixture.yaw[actor],
        "ob:$now:$actor";all_colors=true,illumination=SVT_FIXTURE_RULES.illumination)
    LW.mb_observe!(fixture.maps[actor],observed,now)
    actor in fixture.no_camp || LW.mb_place_collect!(fixture.maps[actor]["place_mb"],fixture.maps[actor],now)
    nothing
end

function social_training_run!(fixture;attending=(actor,day)->true,
        first_day=1,last_day=fixture.days,sleep=true)
    for day in first_day:last_day
        daily_frames=0;daily_learned=Dict(actor=>0 for actor in fixture.learners)
        for (index,row) in enumerate(fixture.schedule)
            Int(svt_field(row,"day"))==day || continue
            frame=social_training_frame(fixture,row,index);daily_frames+=1
            for actor in fixture.learners
                frame.concept=="camp" && social_training_refresh!(fixture,actor,frame.now)
                observed=LW.configured_social_training_observe!(fixture.states[actor],fixture.maps[actor],
                    fixture.world,fixture.yaw[actor],frame.event,frame.demo;
                    attending=attending(actor,day),illumination=SVT_FIXTURE_RULES.illumination,
                    peer_ids=fixture.ids)
                daily_learned[actor]+=observed.learned
                push!(fixture.records,(actor=actor,day=day,concept_for_audit=frame.concept,
                    event=frame.event,observed=observed))
            end
        end
        if sleep
            for actor in fixture.learners
                LW.symbol_sleep_forget!(svt_memory(fixture.states[actor]),day)
            end
        end
        push!(fixture.daily,(day=day,frames=daily_frames,learned=daily_learned,
            words=Dict(actor=>sort!(collect(keys(svt_memory(fixture.states[actor])["words"])))
                for actor in fixture.learners)))
    end
    fixture
end
