# Derived geometry only. Each bin contains every candidate that could be
# touched from ANY point in the bin. The original ray/segment and light
# tests still decide. Do not store the bins in a checkpoint or an MB.
struct DistrictWindow
    physical::Vector{RDLMigrationProbe.Circle}
    high::Vector{RDLMigrationProbe.Circle}
    lateral::Vector{RDLMigrationProbe.Circle}
    shapes::Vector{Tuple{Int,RDLMigrationProbe.Circle}}
end
DistrictWindow()=DistrictWindow(RDLMigrationProbe.Circle[],RDLMigrationProbe.Circle[],
    RDLMigrationProbe.Circle[],Tuple{Int,RDLMigrationProbe.Circle}[])

function district_window(index,p)
    bucket=LWGrazing.H.obstacle_bucket
    get(index.bins,(bucket(p[1]),bucket(p[2])),index.empty)
end

function district_cover!(record,bins,land,circle,reach)
    bucket=LWGrazing.H.obstacle_bucket
    width=LWGrazing.H.OBSTACLE_BUCKET_WIDTH
    # Pad tangencies like landmark_shape_candidates, including ray rounding.
    radius=(reach+circle.radius)*(1+sqrt(eps(Float64)))
    west,east,south,north=land.extent
    for z in bucket(max(south,circle.z-radius)):bucket(min(north,circle.z+radius)),
        x in bucket(max(west,circle.x-radius)):bucket(min(east,circle.x+radius))
        dx=max(x*width-circle.x,0.,circle.x-(x+1)*width)
        dz=max(z*width-circle.z,0.,circle.z-(z+1)*width)
        dx*dx+dz*dz<=radius^2 || continue
        record(get!(DistrictWindow,bins,(x,z)))
    end
end

function prepare_district_windows(land,obstacles,physical,visual)
    bins=Dict{Tuple{Int,Int},DistrictWindow}()
    # High circles come first, followed by low (walk and ground only).
    # The ten walk/run probes fit inside the ground sampling footprint.
    for (i,circle) in enumerate(physical)
        district_cover!(bins,land,circle,maximum(GROUND_SAMPLE_DISTANCES)+HUMAN_COLLISION_RADIUS) do window
            push!(window.physical,circle)
        end
        i>length(obstacles) && continue
        tall=obstacles[i].height>=LATERAL_OBSERVATION_RULE.minimum_height
        district_cover!(bins,land,circle,max(FOOD_VISUAL_RANGE,LATERAL_OBSERVATION_RULE.daylight_range)) do window
            push!(window.high,circle)
            tall && push!(window.lateral,circle)
        end
    end
    # Stable original indices keep the exact order of equal-distance hits.
    # Retain all emitters and long-distance occluders separately. Only
    # geometry is indexed: foliage and fruit are read from the current view.
    emitters=Int[]
    occluders=Tuple{Int,RDLMigrationProbe.Circle}[]
    for (i,o) in enumerate(visual)
        intensity=Float64(get(o,:light_source,0.))
        check(isfinite(intensity) && intensity>=0,"light_source_intensity")
        intensity>0 && push!(emitters,i)
        o.height>=LANDMARK_SHAPE_MIN_HEIGHT || continue
        circle=RDLMigrationProbe.Circle(o.x,o.z,o.radius)
        push!(occluders,(i,circle))
        district_cover!(bins,land,circle,LANDMARK_SHAPE_RANGE) do window
            push!(window.shapes,(i,circle))
        end
    end
    (;bins,empty=DistrictWindow(),lights=(;emitters,occluders))
end
