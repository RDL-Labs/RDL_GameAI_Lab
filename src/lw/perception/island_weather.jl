# Daytime sky at the observer's district position. The local probe supplies
# the opportunity to look up. Read the current clouds without moving them
# or drawing another sky. The original edge-only model keeps no daily sky.
const SKY_SIGHT = (cloud_fraction=.5,) # Provisional: half the full cloud shadow or more.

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
    sunlight = island.island_sunlight(day)
    precipitation,light = island.local_sky(vegetation.clouds,(;sunlight),vegetation.map,k)
    # Normalise against today's clear sky so a clear winter day is not
    # mistaken for overcast summer. Do not expose mm, heat or evaporation.
    cloudy = light <= sunlight*(1-island.ISLAND_WATER.cloud_loss*SKY_SIGHT.cloud_fraction)
    cue = precipitation > 0 ? :precipitation : cloudy ? :cloudy : :sunny
    (;actor,day,cue)
end
