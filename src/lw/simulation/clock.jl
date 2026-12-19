# A tick is [world_us, world_us + 1 LW second). People join at a day
# boundary. Their first training day is relative to that entry, not year 1.
function lw_tick_time(clock,world_us,joined_us)
    day_us=clock.day_us
    now_us=world_us-joined_us
    participant_days,local_us=divrem(now_us,day_us)
    bounds=clock.phase_boundaries_us
    phase=local_us<bounds[1] ? "orientation" : local_us<bounds[2] ? "exploration" :
          local_us<bounds[3] ? "return" : "night"
    illumination=AmbientVision.illumination(local_us/1e6;day_seconds=day_us/1e6,night_start=bounds[3]/1e6)
    (;world_us,world_day=1+div(world_us,day_us),now_us,participant_days,local_us,
        opens_day=iszero(local_us),closes_day=local_us+1_000_000==day_us,
        first_day=iszero(participant_days),phase,illumination)
end
