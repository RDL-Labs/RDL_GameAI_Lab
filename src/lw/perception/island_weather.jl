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

# Optional upward observation. Use the same local sky and roof as the
# branch trials. An obscured disk gives no cue, even in diffuse daylight.
# Never supply a compass heading, clock reading or cause of non-detection.
function island_sun_view(surface,land,world,actor,clock,world_us;sky_visible=false,roofs=())
    sun = sun_state(clock,world_us)
    sun.day==surface.day || throw(ArgumentError("sun and surface day mismatch"))
    unknown = (;actor,day=sun.day,cue=nothing)
    sky_visible && sun.position!=:below_horizon || return unknown
    sky = island_weather_view(surface,land,world,actor;sky_visible)
    sky.cue==:sunny || return unknown
    under_roof(roofs,world.positions[actor]) && return unknown
    cue = sun.position==:high ? :high_sun : :low_sun
    (;actor,day=sun.day,cue)
end
