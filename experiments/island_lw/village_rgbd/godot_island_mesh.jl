# Build the standard camera mesh in a fresh run directory, before starting
# Godot. The archived prefix, island input and physical layout are read-only.
using JSON3, SHA
include("../../../src/world_features.jl")
include("island_solids.jl")

function village_island_mesh(source,geometry_path,template,destination)
    layout_sha=bytes2hex(open(sha256,geometry_path))
    template_sha=bytes2hex(open(sha256,template))
    @assert split(read(template*".geometry",String))==[layout_sha,template_sha]
    @assert !ispath(destination) && !ispath(destination*".geometry")
    scene=JSON3.read(read(source)).scene
    geometry=JSON3.read(read(geometry_path))
    missing=missing_field_solids(scene,geometry;dynamic_trunks=true)
    cp(template,destination)
    open(destination,"a") do io
        for site in missing
            field_solid!(io,site,WorldFeatures)
        end
    end
    mesh_sha=bytes2hex(open(sha256,destination))
    write(destination*".geometry",layout_sha*" "*mesh_sha*"\n")
    println((;island_solids_added=length(missing),mesh_sha))
end

if abspath(PROGRAM_FILE)==@__FILE__
    village_island_mesh(ARGS...)
end
