# Read a trusted pre-entry save once. All candidate camps see the same dawn.
# This diagnostic is outside the actor loop and grants no knowledge to an MB.
include("life_summer.jl")

function camp_supply(scene)
    land=scene.landscape
    home=Tuple(scene.home)
    shore=Inf
    for k in eachindex(land.surface)
        land.surface[k]==H.OCEAN || continue
        dx,dz=abs.(LW.district_center(land,k).-home)
        shore=min(shore,hypot(max(0.,dx-land.cell/2),max(0.,dz-land.cell/2)))
    end
    trees=findall(f->f.food_kind==LW.RDLBody.FRUIT_FOOD,scene.food)
    beds=findall(f->f.food_kind==LW.RDLBody.RAW_SHELLFISH,scene.food)
    fruit=sum(j->scene.food[j].stock,trees;init=0)
    shellfish=sum(j->scene.food[j].stock,beds;init=0)
    acorns=sum(f->f.food_kind==LW.RDLBody.RAW_ACORN ? f.stock : 0,scene.food;init=0)
    nearest=minimum((hypot(f.x-home[1],f.z-home[2]) for f in scene.food if f.stock>0);init=Inf)
    # Ceiling only: include production blocked by full trees or shellfish beds.
    growth(sites)=sum((land.production[j][mod1(day,length(land.production[j]))]
        for j in sites for day in land.first_day+1:land.first_day+29);init=0)
    (;anchor=Int.(Tuple(land.origin).+home),day=land.first_day,
        shore_lw=isfinite(shore) ? shore : nothing,
        nearest_food_lw=isfinite(nearest) ? round(nearest;digits=2) : nothing,
        fruit_trees=length(trees),fruit,acorns,shellfish_beds=length(beds),shellfish,
        scheduled_fruit_next_29_days=growth(trees),scheduled_shellfish_next_29_days=growth(beds))
end

function camp_preview(source,names)
    saved=deserialize(source)
    @assert saved.version==VERSION && saved.layout==:zones && saved.whole_herd
    (;run,model,acorn_decay)=saved
    windows=[LW.island_observation_window(run.trial.island_run,model.forage;
        anchor=summer_anchor(name)) for name in names]
    ground=Deer.ground_forage(model.forage)
    Deer.prepare_forage_day!(ground,run.elapsed+1;acorn_decay)
    map(windows) do window
        (;scene,cells)=LW.island_life_scene(window,ground,Deer,LIFE_STARTS,LIFE_COURSE)
        LW.validate_district(scene,false,1,0)
        LW.personal_houses(scene,LW.IDS)
        (;scene,cells,supply=camp_supply(scene))
    end
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)>=2 || error("life_camp_preview.jl EVE_JLS CAMP [CAMP ...]")
    for site in camp_preview(ARGS[1],ARGS[2:end])
        println(JSON3.write(site.supply))
    end
end
