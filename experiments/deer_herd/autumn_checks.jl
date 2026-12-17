using Test
include("breeding.jl")

@testset "Seasonal appetite and finite mast" begin
    cfg=Deer.DEER_AUTUMN
    @test cfg.fast+cfg.amino+cfg.fat≈1.
    supply=Deer.AutumnForage(intake=[Deer.AcornIntake()])
    patch=supply.patches[1]=Deer.AcornPatch(annual=cfg.crop)
    body=Deer.Macronutrients.MacroBody()
    initial=Deer.Macronutrients.nutrient_energy(body)
    model=Deer.AutumnMetabolism([body],initial,supply)
    for day in 1:361
        Deer.prepare_forage_day!(supply,day)
        if day in (1,136,316,361)
            @test supply.appetite.fat_reference==Deer.DEER_MACRO.fat_reference
        elseif day==180
            @test patch.remaining==0.
            @test Deer.DEER_MACRO.fat_reference<supply.appetite.fat_reference<cfg.fat_reference
        elseif day==181
            Deer.prepare_forage_day!(supply,day)
            @test patch.remaining==cfg.crop/length(cfg.fall_days)
        elseif day==226
            @test supply.appetite.fat_reference==cfg.fat_reference
            normal=Deer.deer_condition(body)
            choice=Deer.feeding_condition(model,1,normal)
            @test Deer.feeding_pressure(choice,1.).drive>Deer.feeding_pressure(normal,1.).drive
            @test Deer.Macronutrients.nutrient_energy(body)==initial
        elseif day==270
            @test patch.remaining≈cfg.crop
        elseif day==271
            @test patch.remaining≈cfg.crop*cfg.winter_keep
        end
    end
    @test Deer.acorn_balance(supply).remaining==0
    @test_throws ArgumentError Deer.prepare_forage_day!(supply,363)
end

@testset "Early summer appetite changes the mature male feeding decision only" begin
    life=[Deer.DeerLife(female=true),Deer.DeerLife(female=false),
          Deer.DeerLife(female=false,born=0)]
    appetite(day,alive=trues(length(life)))=Deer.early_stag_appetite((;life,elapsed=day-1),alive)
    target(day)=appetite(day).params.fat_reference
    @test all(d->target(d)==Deer.autumn_appetite(d).fat_reference,1:91)
    @test all(d->target(d)>target(d-1),92:181)
    @test all(d->target(d)==Deer.DEER_AUTUMN.fat_reference,181:226)
    @test all(d->target(d)==Deer.autumn_appetite(d).fat_reference,226:360)
    @test all(d->target(d)==target(d+360),1:360)
    @test appetite(360).mature_stags==[false,true,false]
    @test appetite(361).mature_stags==[false,true,true]
    @test appetite(361,[true,true,false]).mature_stags==[false,true,false]
    @test appetite(361,[true,false,true]).mature_stags==[false,false,true]
    bodies=[Deer.Macronutrients.MacroBody() for _ in life]
    initial=sum(Deer.Macronutrients.nutrient_energy,bodies)
    model=Deer.AutumnMetabolism(bodies,initial,Deer.AutumnForage())
    early=appetite(136)
    @test early.params.fat_reference≈250.
    for i in eachindex(life)
        normal=Deer.deer_condition(bodies[i])
        baseline=Deer.feeding_condition(model,i,normal)
        choice=Deer.feeding_condition(model,i,normal,early)
        @test baseline==normal
        @test i==2 ? choice<baseline : choice==baseline
    end
    @test sum(Deer.Macronutrients.nutrient_energy,bodies)==initial
end

@testset "Two neighbours, one last mixed mouthful, proportional chewing and delayed credit" begin
    run=breeding_state(:family;growth=true)
    herd=run.trial.island_run.herd
    w=herd.world
    a=herd.animals
    model=Deer.autumn_metabolism(run)
    supply=model.forage
    @test !isempty(supply.patches)
    @test all(k->w.walkable[k],keys(supply.patches))
    @test any(k->w.material[k]==H.GRASSLAND,keys(supply.patches))
    @test any(k->w.material[k]==H.FOREST,keys(supply.patches))
    # Synthetic shortage in one occupied cell. No added world food in the long run.
    k=a.current_cell[1]
    portion=Deer.BODY.bite
    patch=supply.patches[k]=Deer.AcornPatch(remaining=portion/2)
    supply.fallen=patch.remaining
    w.grass[k]=portion/2
    food=Deer.deer_food(w.grass[k],supply,k)
    @test food.quality>1 && food.amount≈portion
    a.current_cell[2]=k
    push!(herd.active,k)
    herd.demand[k]=2portion
    Deer.allocate_forage!(herd,supply)
    @test herd.ratio[k]==.5
    @test patch.remaining==w.grass[k]==0
    for i in 1:2
        Deer.execute!(herd,i,(state=H.GRAZE,heading=0.,request=portion,calling=false),
            nothing,run.trial.migration,nothing,model)
        @test a.gut[i]==portion/2 && supply.intake[i].gut==portion/4
        @test model.bodies[i].ingested==0
        @test only(run.trial.migration.memory[i].current).food≈portion/2*food.quality
        Deer.execute!(herd,i,(state=Deer.RUMINATE,heading=0.,request=0.,calling=false),
            nothing,nothing,nothing,model)
        @test supply.intake[i].rumen.fine==portion/4
        Deer.digest!(a,i,herd.rumens[i],model)
        @test supply.intake[i].digested≈a.digested[i]/2
        @test model.bodies[i].ingested≈a.digested[i]*3.09*food.quality
    end
    @test Deer.acorn_balance(supply).eaten≈portion/2
    @test Deer.deer_body_balance(run,model).absorbed>0
    Deer.allocate_forage!(herd,supply)
    @test iszero(herd.ratio[k]) && iszero(patch.fraction)
    # The new child has an empty tracer as well as an empty rumen.
    run.life[1].sire=4
    run.life[1].invested=Deer.DEER_LIFE.gestation_days*Deer.DEER_LIFE.daily_cost
    Deer.add_fawn!(run,1,model)
    @test length(supply.intake)==length(a.gut)==5
    @test supply.intake[end].consumed==0
end

@testset "Resume in autumn with stock, intake, place memory and RNG ($comparison)" for comparison in (:early_stag_forage,:autumn_forage)
    mktempdir() do root
        out=joinpath(root,"first")
        # Exercise the actual first 181 days and the first seasonal drop.
        early_stag=comparison==:early_stag_forage
        run_breeding(out;days=181,comparison,checkpoint=true)
        saved=deserialize(joinpath(out,"state.jls"))
        @test saved.metabolism.forage.fallen>0
        @test isfile(breeding_archive(out,180))
        @test_throws ErrorException restore_breeding(out,root,:family,:seasonal_macro,182)
        other=early_stag ? :autumn_forage : :early_stag_forage
        @test_throws ErrorException restore_breeding(out,root,:family,other,182)
        dest=mkpath(joinpath(root,"again"))
        run,_,_,model=restore_breeding(out,dest,:family,comparison,182;resume_day=180)
        frame=IOBuffer()
        row=breeding_day!(run,frame;seasonal=true,metabolism=model,early_stag)
        @test hasproperty(row,:stag_fat_reference)==early_stag
        if early_stag
            @test row.mature_stags==[4]
            @test row.stag_fat_reference==300. && row.fat_reference≈250.
        end
        @test row.acorn_consumed==getfield.(saved.metabolism.forage.intake,:consumed)
        @test row.acorn_digested==getfield.(saved.metabolism.forage.intake,:digested)
        @test breeding_balance(run,model)==breeding_balance(saved.run,saved.metabolism)
        @test run.trial.island_run.herd.rng==saved.run.trial.island_run.herd.rng
        @test run.rng==saved.run.rng && run.calendar_rng==saved.run.calendar_rng
        @test JSON3.write(run.trial.migration.memory)==JSON3.write(saved.run.trial.migration.memory)
        @test JSON3.write(model.bodies)==JSON3.write(saved.metabolism.bodies)
        seek_offset=filesize(joinpath(dest,"family.bin"))
        open(joinpath(out,"family.bin")) do io
            seek(io,seek_offset)
            @test read(io)==take!(frame)
        end
    end
end
