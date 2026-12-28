# Daytime sky at the observer's district position. The local probe supplies
# the opportunity to look up. Read the current clouds without moving them
# or drawing another sky. The original edge-only model keeps no daily sky.
const SKY_SIGHT = (cloud_fraction=.5,) # Provisional: at least half the local sky covered.

function island_weather_view(surface,land,world,actor;sky_visible=false)
    day = surface.day
    vegetation = surface.vegetation
    day == vegetation.day || throw(ArgumentError("sky and surface day mismatch"))
    unknown = (;actor,day,cue=nothing)
    sky_visible && vegetation.clouds !== nothing || return unknown
    land.island_n == vegetation.map.n || throw(ArgumentError("sky district scale"))
    position = world.positions[actor]
    district_cell(land,position) == 0 && return unknown
    k = island_cell_from_district(land,position)
    island = LWGrazing.DeerHerd
    clouds = island.local_clouds(vegetation.clouds,vegetation.map,k)
    cloudy = clouds.cover >= SKY_SIGHT.cloud_fraction
    cue = clouds.precipitation > 0 ? :precipitation : cloudy ? :cloudy : :sunny
    (;actor,day,cue)
end
