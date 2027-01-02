# Extrude the collision footprint for island objects absent from the static
# village mesh. Eight sides approximate a circle. Tree crowns use the same
# lower clearance as the raised mesh, well above the resident's head.
const FIELD_FACETS=8
const FIELD_BRANCH_BASE=.75
function field_solid!(io,site,features)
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
    if site.kind==features.TREE
        ring!(0.,h,r,r,0x955631)
        # Conical foliage at the upper part of the observed trunk.
        base=max(FIELD_BRANCH_BASE,h/2)
        ring!(base,h,2r,0.,0x447f44)
        ring!(base,base,2r,0.,0x296c57)
    else
        @assert site.kind==features.ROCK
        ring!(0.,h,r,r,0x73758b)
        ring!(h,h,r,0.,0xa0a2af)
    end
end

# Only fill gaps. The village substitutes its own geometry at shared sites.
# Food trees outside the village have a dynamic trunk in the RGB-D pass.
function missing_field_solids(scene,geometry;dynamic_trunks=false)
    covered=Set((part.x,part.z) for part in geometry.obstacles if part.kind in ("tree","rock"))
    if dynamic_trunks
        for food in scene.food
            food.appearance in ("red_round_fruit","brown_capped_ovoid") && push!(covered,(food.x,food.z))
        end
    end
    [site for site in scene.obstacles if site.world_id!=0 && get(site,:solid,true) &&
        (site.x,site.z) ∉ covered]
end
