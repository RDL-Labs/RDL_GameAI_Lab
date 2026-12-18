# World-only, finite deposits. Generate once for a new materials trial.
const CLAY_BANK = (sections=3, inset=2.5, clearance=1.5, attempts=80, stock=6:12)

mutable struct ClaySite
    location::Symbol
    position::NTuple{2,Float64}
    remaining::Int
end

function clay_sites(scene)
    land = scene.landscape
    is_island_district(land) && return district_clay_sites(scene)
    xmin,xmax,zmin,zmax = land.extent
    rng = Random.Xoshiro(UInt64(land.seed) ⊻ 0xc1a7cd9c17134e51)
    obstacles = Iterators.flatten((scene.obstacles, get(scene,:low_obstacles,())))
    sites = ClaySite[]
    width = (zmax-zmin)/CLAY_BANK.sections
    gap = CLAY_BANK.clearance
    for section in 1:CLAY_BANK.sections, side in (-1,1)
        for _ in 1:CLAY_BANK.attempts
            z = zmin + (section-1)*width + gap + rand(rng)*(width-2gap)
            x = river_x(land.phase,z) + side*CLAY_BANK.inset
            xmin+gap <= x <= xmax-gap || continue
            landscape_material(land,(x,z)) == "bank" || continue
            any(o->hypot(o.x-x,o.z-z)<o.radius+gap,obstacles) && continue
            any(f->hypot(f.x-x,f.z-z)<gap,scene.food) && continue
            id = Symbol(side<0 ? "clay_w" : "clay_e", section)
            push!(sites,ClaySite(id,(x,z),rand(rng,CLAY_BANK.stock)))
            break
        end
    end
    sites
end

# BasketTransport.site is the existing local trial's arrival receipt.
function dig_clay!(world::Materials.World, site::ClaySite)
    world.transport.site == site.location || return :out_of_reach
    site.remaining > 0 || return :depleted
    push!(world.pieces, Materials.Piece(:clay,:lump,0,0,0,0))
    push!(world.transport.piece_sites, site.location)
    site.remaining -= 1
    length(world.pieces)
end
