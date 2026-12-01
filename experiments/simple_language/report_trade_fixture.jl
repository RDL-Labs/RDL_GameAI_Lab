# Local-only authored scene; the caller loads LW, ObservedVocabulary and
# VoiceListener. Nothing here runs a test suite or connects to the life loop.
# 暫定固定: three stationary, awake people, named identity examples, three
# vocabulary demonstrations and complementary taste experiences isolate the
# report/hearing/trade bridge. These are inputs, not learned social behavior.
# Processing proficiency is disabled here so forecasts use the tasted quality 2;
# replace this control with actual education/skill histories in a life test.
const REPORT_FIXTURE_RULES=(stock_units=8,teaching_samples=3,contact_seconds=60,
    body_energy=90.,fruit_preferred=1.,fruit_other=.2,fish_preferred=1.,
    fish_other=.2,raw_fish_liking=-.8,work_radius=2.,far_distance=40.)

function report_fixture(seed=1;scenario="baseline")
    scenario in ("baseline","satisfied","sold_out","far","unknown","no_payment") ||
        throw(ArgumentError("unknown report fixture scenario: $scenario"))
    length(LW.IDS)==3 || error("report fixture requires the three-person roster")
    a,b,c=LW.IDS
    w=LW.world(true)
    empty!(w.obstacles)
    for actor in LW.IDS
        w.inventory[actor]=0
        w.hearing[actor]=true
        w.bodies[actor]=LW.RDLBody.Body(10.,0.,REPORT_FIXTURE_RULES.body_energy,0.)
    end
    w.positions[a]=(0.,0.)
    w.positions[b]=(.8,0.)
    w.positions[c]=(0.,scenario=="far" ? REPORT_FIXTURE_RULES.far_distance : .8)
    headings=Dict(a=>0.,b=>270.,c=>180.)

    food_counts=Dict(actor=>zeros(Int,length(LW.RDLBody.FOOD_KIND_IDS)) for actor in LW.IDS)
    food_counts[a][5]=scenario=="sold_out" ? 0 : REPORT_FIXTURE_RULES.stock_units
    food_counts[b][1]=REPORT_FIXTURE_RULES.stock_units
    food_counts[c][1]=scenario=="no_payment" ? 0 : REPORT_FIXTURE_RULES.stock_units
    scenario=="satisfied" && (food_counts[c][5]=REPORT_FIXTURE_RULES.stock_units)
    stores=Dict(actor=>sum(food_counts[actor]) for actor in LW.IDS)
    spec=(typed_food=true,game_proficiency=false,portable_items=Any[],
        configured_negotiation=true,
        initial_personal_food_counts=Dict(Symbol(actor)=>food_counts[actor] for actor in LW.IDS))
    foods=LW.food_resources(spec,w,Any[],Int[],0,stores)
    s=LW.portable_items(spec,w)
    states=Dict(actor=>LW.incidental_item_state(actor,seed) for actor in LW.IDS)
    maps=Dict(actor=>LW.D("trade_use_outlook"=>true) for actor in LW.IDS)
    for actor in LW.IDS
        fruit_liking=actor==a ? REPORT_FIXTURE_RULES.fruit_preferred : REPORT_FIXTURE_RULES.fruit_other
        fish_liking=actor==a ? REPORT_FIXTURE_RULES.fish_other : REPORT_FIXTURE_RULES.fish_preferred
        for (kind,liking) in ((1,fruit_liking),(5,REPORT_FIXTURE_RULES.raw_fish_liking),(7,fish_liking))
            LW.food_remember_taste!(maps[actor],kind,2,liking,0)
        end
    end
    facilities=[(x=0.,z=0.,work_radius=REPORT_FIXTURE_RULES.work_radius,processing_kinds=[5])]
    kitchen(actor)=(;actor,foods,facilities,position=w.positions[actor],processing=true)

    relations=Dict(actor=>LW.social_relations_state(actor;relational=true) for actor in LW.IDS)
    # Authored owner-local experience, not symmetric/global friendship.
    contact_observation=LW.D("self_id"=>a,"others"=>[LW.D("ref"=>b)])
    for elapsed_seconds in 0:REPORT_FIXTURE_RULES.contact_seconds
        LW.social_relations_observe!(relations[a],contact_observation,elapsed_seconds*1_000_000)
    end
    LW.social_relation_event!(relations[a],b,"aid_received","report-fixture:prior-aid",
        REPORT_FIXTURE_RULES.contact_seconds*1_000_000;outcome="given")

    roster=Dict(a=>LW.D("name"=>"アキ","features"=>[.1,.2,.3,.4,.1]),
        b=>LW.D("name"=>"ハル","features"=>[.8,.7,.6,.9,.8]),
        c=>LW.D("name"=>"ソラ","features"=>[.6,.8,.9,.6,.7]))
    voices=Dict{String,VoiceListener}()
    for actor in LW.IDS
        vocabulary=ObservedVocabulary()
        if !(scenario=="unknown" && actor==c)
            for (word,appearance) in (("魚",LW.RDLBody.FOOD_APPEARANCE[5]),
                    ("得た","report:acquired"),("欲しい","request-intent"))
                for example in 1:REPORT_FIXTURE_RULES.teaching_samples
                    learn_observed_words!(vocabulary,(id="report-fixture:$actor:$word:$example",
                        text=word,motion=nothing,appearances=[appearance]))
                end
            end
        end
        voices[actor]=VoiceListener(actor;seed,vocabulary)
        voices[actor].yaw=headings[actor]
    end
    LW.item_audit!(s,w)
    LW.food_audit!(foods,w,Int[],0,stores)
    (;w,foods,s,stores,states,maps,relations,roster,headings,kitchen,voices)
end
