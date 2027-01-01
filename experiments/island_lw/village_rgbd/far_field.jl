# Local four-house world. Keep the old square, its resource indices and all
# village meshes, but open a wider part of the same island around the hearth.
# World parameters in LW, used only in this experiment. 192 adds 32 per side.
const FIELD_SIDE=192
const FIELD_MIN_FOOD=VillageEyes.PANEL.far # radial centre distance, not a visibility guarantee
const FIELD_SECONDS=1200
field_radius(point,home)=hypot((point.-home)...)

function wide_district(scene)
    old=scene.landscape
    deer=LW.LWGrazing.DeerHerd
    island=deer.island_map(;seed=old.seed)
    anchor=Tuple(old.origin).+Tuple(scene.home)
    land=LW.district_plot(island,old.seed,anchor,FIELD_SIDE,old.first_day)
    @assert land.n>old.n && land.origin==old.origin
    @assert all(i->land.surface[LW.district_cell(land,LW.district_center(old,i))]==old.surface[i],
                eachindex(old.surface))
    outside(site)=LW.district_cell(old,(site.x,site.z))==0
    generated=LW.district_obstacles(land,deer.island_scene(island,old.seed))
    obstacles=Any[scene.obstacles...]
    append!(obstacles,filter(outside,generated))
    @assert allunique(o.world_id for o in obstacles)
    # Only add outer resources. district_food! annotates its own generated
    # trees with temporary site indices, so do not install that array.
    outer=LW.district_food!(land,generated)
    LW.district_shellfish!(outer,land,generated)
    food=Any[scene.food...]
    production=Any[old.production...]
    for site in outer
        outside(site) && site.appearance in VillageEyes.APP || continue
        LW.district_free(land,obstacles,food,site.x,site.z,LW.ISLAND_DISTRICT.site_gap,
                         LW.ISLAND_DISTRICT.clearance) || continue
        push!(food,site)
        index=LW.island_cell_from_district(land,(site.x,site.z))
        push!(production,LW.district_production(island,index,site,length(food)))
    end
    @assert length(food)>length(scene.food)
    landscape=merge(NamedTuple(old),land,(;production))
    wide=merge(NamedTuple(scene),(;landscape,obstacles,food))
    LW.validate_district(wide,false,1,0)
    wide
end

function depleted_nearby(scene,old;outer_only=false)
    remove(site)=outer_only ? LW.district_cell(old,(site.x,site.z))!=0 :
        field_radius((site.x,site.z),Tuple(scene.home))<FIELD_MIN_FOOD
    masked=map(scene.food) do site
        remove(site) ? merge(NamedTuple(site),(stock=0,)) : site
    end
    @assert any(site->site.stock>0,masked)
    @assert all(zip(scene.food,masked)) do (prior,site)
        prior.x==site.x && prior.z==site.z && prior.appearance==site.appearance &&
            site.stock==(remove(site) ? 0 : prior.stock)
    end
    merge(scene,(food=masked,))
end

# Extrude the collision footprint for island objects absent from the static
# village mesh. Eight sides approximate a circle. Tree crowns use the same
# lower clearance as the raised mesh, well above the resident's head.
const FIELD_FACETS=8
const FIELD_BRANCH_BASE=.75
function field_solid!(io,site)
    function ring!(y0,y1,r0,r1,rgb)
        point(i,height,radius)=(site.x+radius*cospi(2i/FIELD_FACETS),height,site.z+radius*sinpi(2i/FIELD_FACETS))
        for i in 1:FIELD_FACETS
            a,b=point(i-1,y0,r0),point(i,y0,r0)
            c,d=point(i,y1,r1),point(i-1,y1,r1)
            write(io,Float32[a...,b...,c...,rgb])
            r1>0 && write(io,Float32[a...,c...,d...,rgb])
        end
    end
    r,h=site.radius,site.height
    if site.kind==LW.WorldFeatures.TREE
        ring!(0.,h,r,r,0x955631)
        # Conical foliage at the upper part of the observed trunk.
        base=max(FIELD_BRANCH_BASE,h/2)
        ring!(base,h,2r,0.,0x447f44)
        ring!(base,base,2r,0.,0x296c57)
    else
        @assert site.kind==LW.WorldFeatures.ROCK
        ring!(0.,h,r,r,0x73758b)
        ring!(h,h,r,0.,0xa0a2af)
    end
end

function field_mesh(scene,old,geometry,original_mesh,dest)
    covered=Set((part.x,part.z) for part in geometry.obstacles if part.kind in ("tree","rock"))
    missing=[o for o in scene.obstacles if o.world_id!=0 && (o.x,o.z) ∉ covered]
    @assert !ispath(dest)
    cp(original_mesh,dest)
    open(dest,"a") do io
        for site in missing
            field_solid!(io,site)
        end
    end
    @assert filesize(dest)>filesize(original_mesh)
    (;mesh=RGBDCamera.load_mesh(dest),added=length(missing),
        old_missing=count(o->LW.district_cell(old,(o.x,o.z))!=0,missing))
end
