using Test, JSON3
include("tree_plot.jl")
include("stride_field.jl")

@testset "World shape, crop independence and footprint" begin
    for appearance in (TREE_PLOT.oak,"red_round_fruit")
        sites=[merge(tree_site(i),(;appearance,x=Float64(i))) for i in 1:TREE_PLOT.count]
        plants=GroveEye.plant_parts.(sites)
        plain=GroveEye.plant_parts((;appearance,x=0.,z=0.))
        @test length(plain.bare)==9
        @test length(unique(first(p.bare).radius for p in plants))>1
        overlay=geometry_with_stems((obstacles=Any[],),sites)
        @test length(overlay.obstacles)==length(sites)
        for (site,plant,obstacle) in zip(sites,plants,overlay.obstacles)
            @test length(plant.bare)==length(plain.bare)
            @test plant==GroveEye.plant_parts(merge(site,(stock=0,)))
            @test obstacle.radius==first(plant.bare).radius
            @test length(plant.crop)==length(plain.crop)
            if appearance==TREE_PLOT.oak
                @test plant.crop==GroveEye.plant_parts((;site.x,site.z,appearance)).crop
            else
                leaves=filter(b->b.color==GroveEye.LEAF_COLOR,plant.bare)
                for fruit in plant.crop
                    offset(b)=hypot(fruit.x-b.x,fruit.y-b.y,fruit.z-b.z)-b.radius
                    @test abs(minimum(offset,leaves))<1e-5 && fruit.y>1
                end
            end
            @test all(b->b.y-b.radius>last(GROVE_OPTICS.trunk_band) ||
                (b.x==site.x && b.z==site.z && b.radius==obstacle.radius),plant.bare)
            for (i,j) in ((1,2),(2,3),(3,4),(4,5),(5,6),(5,8),(6,7),(8,9))
                a,b=plant.bare[i],plant.bare[j]
                @test hypot(a.x-b.x,a.y-b.y,a.z-b.z)<=a.radius+b.radius
            end
        end
        mesh_site=merge(first(sites),(target_trunk=(radius=.235,),))
        @test first(GroveEye.plant_parts(mesh_site).bare).radius==.235f0
    end
end

function tree_trial(plants,width,distance;memory_width=width)
    gallery=[tree_signature(tree_photo(p.bare,memory_width,distance,0.)) for p in plants]
    reports=map(Iterators.product(eachindex(plants),TREE_PLOT.bearings)) do (index,bearing)
        photo=tree_photo(plants[index].bare,width,distance+TREE_PLOT.backstep,bearing)
        observed=tree_signature(photo)
        result=tree_match(observed,gallery)
        # Only the audit sees the ground truth index.
        outcome=result.status==:distinct ? (result.nearest==index ? :correct : :wrong) : result.status
        (;index,bearing,outcome,result.nearest,result.margin)
    end
    counts=Dict(k=>count(r->r.outcome==k,reports) for k in (:correct,:wrong,:ambiguous,:insufficient))
    nearest_correct=count(r->r.nearest==r.index,reports)
    stats=(;width,memory_width,distance,tests=length(reports),counts,nearest_correct)
    println(JSON3.write(stats))
    (;stats,details=vec(reports))
end

function tree_experiment()
    plants=tree_set()
    low,high=GroveEye.WIDTHS
    sample=tree_photo(first(plants).bare,high,TREE_PLOT.distance,0.)
    @testset "No world label, no missing part inferred" begin
        profile=tree_signature(sample)
        @test profile!==nothing
        other=tree_signature(tree_photo(last(plants).bare,high,TREE_PLOT.distance,0.))
        @test tree_match(profile,[profile,other]).nearest==1
        @test tree_match(profile,[other,profile]).nearest==2
        @test tree_match(profile,[profile,profile]).status==:ambiguous
        @test tree_match(profile,[profile,profile]).nearest===nothing
        @test tree_match(profile,[profile,nothing]).status==:insufficient
        @test tree_match(nothing,[profile,profile]).status==:insufficient
        @test tree_signature(tree_photo(GroveCam.Ball[],high,4.,0.))===nothing
        @test tree_signature(tree_photo(first(plants).bare[1:4],high,4.,0.))===nothing
        @test length(grove_read(sample;field=true).stems)==1
    end
    near_low=tree_trial(plants,low,TREE_PLOT.distance)
    near_high=tree_trial(plants,high,TREE_PLOT.distance)
    same_memory=tree_trial(plants,low,TREE_PLOT.distance;memory_width=high)
    far_low=tree_trial(plants,low,TREE_PLOT.distant)
    far_high=tree_trial(plants,high,TREE_PLOT.distant)
    holdout=tree_set(TREE_PLOT.check_seed)
    check_low=tree_trial(holdout,low,TREE_PLOT.distance)
    check_high=tree_trial(holdout,high,TREE_PLOT.distance)
    @testset "Discrimination across changes of viewpoint" begin
        @test near_high.stats.nearest_correct>near_low.stats.nearest_correct
        @test near_high.stats.counts[:correct]>near_low.stats.counts[:correct]
        @test sum(values(near_high.stats.counts))==2length(plants)
    end
    if !isempty(ARGS)
        dir=only(ARGS)
        ispath(dir) && error("choose a fresh output directory")
        mkpath(dir)
        trials=(;near_low,near_high,same_memory,far_low,far_high,check_low,check_high)
        changes=map(((near_low,near_high),(check_low,check_high))) do (coarse,fine)
            pairs=collect(zip(coarse.details,fine.details))
            (;resolved=count(((a,b),)->a.outcome==:ambiguous && b.outcome==:correct,pairs),
              corrected=count(((a,b),)->a.outcome==:wrong && b.outcome==:correct,pairs),
              lost=count(((a,b),)->a.outcome==:correct && b.outcome!=:correct,pairs))
        end
        JSON3.write(joinpath(dir,"summary.json"),(;plot=TREE_PLOT,
            results=map(r->r.stats,trials),changes))
        JSON3.write(joinpath(dir,"details.json"),trials)
        # Retain the measured frames, not the geometry, for the figure.
        views=[begin
            photo=tree_photo(plants[i].bare,width,TREE_PLOT.distance+
                (iszero(angle) ? 0. : TREE_PLOT.backstep),angle)
            (;i,width,angle,features=tree_signature(photo),rgb=vec(photo.image.rgb))
        end for i in eachindex(plants) for angle in (0.,TREE_PLOT.bearings...) for width in (low,high)]
        JSON3.write(joinpath(dir,"views.json"),views)
    end
end
tree_experiment()
