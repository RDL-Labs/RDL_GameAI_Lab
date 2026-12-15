# Optional broad phase for static LW circles. Bucket width (LW units) only
# changes work per query. It does not set a sight range or a collision margin.
const OBSTACLE_BUCKET_WIDTH = 8.
const ObstacleBuckets = Dict{Tuple{Int,Int},Vector{RDLMigrationProbe.Circle}}
mutable struct ObstacleGrid
    buckets::ObstacleBuckets
    max_radius::Float64
    source::Vector{RDLMigrationProbe.Circle}
    indexed_count::Int
end
ObstacleGrid()=ObstacleGrid(ObstacleBuckets(),0.,RDLMigrationProbe.Circle[],0)
obstacle_bucket(x)=floor(Int,x/OBSTACLE_BUCKET_WIDTH)

# Rebuild explicitly after in-place edits to geometry. Whole-list replacement
# and count changes (e.g. local occlusion probes) are also detected on use.
function index_obstacles!(grid,objects)
    empty!(grid.buckets)
    grid.max_radius=0.
    for o in objects
        key=(obstacle_bucket(o.x),obstacle_bucket(o.z))
        push!(get!(Vector{RDLMigrationProbe.Circle},grid.buckets,key),o)
        grid.max_radius=max(grid.max_radius,o.radius)
    end
    grid.source=objects
    grid.indexed_count=length(objects)
    grid
end

segment_clear(objects,p,q,margin,::Nothing)=
    !any(o->RDLMigrationProbe.segment_hit(p,q,o,margin),objects)

function segment_clear(objects,p,q,margin,grid::ObstacleGrid)
    if grid.source!==objects || length(objects)!=grid.indexed_count
        index_obstacles!(grid,objects)
    end
    # The observer-centred disk encloses the entire segment. Keep overlapping
    # rims, including tangent hits, then use the original exact geometry test.
    radius=hypot(q[1]-p[1],q[2]-p[2])+margin
    radius+=16eps(max(1.,abs(p[1]),abs(p[2]),radius,grid.max_radius))
    bound=radius+grid.max_radius
    for ix in obstacle_bucket(p[1]-bound):obstacle_bucket(p[1]+bound),
        iz in obstacle_bucket(p[2]-bound):obstacle_bucket(p[2]+bound)
        entries=get(grid.buckets,(ix,iz),nothing)
        entries===nothing && continue
        for o in entries
            (o.x-p[1])^2+(o.z-p[2])^2 <= (radius+o.radius)^2 || continue
            RDLMigrationProbe.segment_hit(p,q,o,margin) && return false
        end
    end
    true
end
