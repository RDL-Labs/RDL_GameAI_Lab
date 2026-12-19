module PlantTraits

# World inputs, shared as plain numbers. These are provisional material
# contrasts for LW, not measurements or a species' estimate of a meal.
# Cellulose and woody barrier are disjoint fractions of a dry unit. The
# remainder is easily available matter. N supply and resistance are indices.
function matter(;cellulose,woodiness,nitrogen,resistance)
    all(x->0<=x<=1,(cellulose,woodiness,nitrogen,resistance)) &&
        cellulose+woodiness<=1 || throw(ArgumentError("invalid plant composition"))
    (cellulose=Float64(cellulose),woodiness=Float64(woodiness),
     nitrogen=Float64(nitrogen),resistance=Float64(resistance))
end

# One row per plant part or growth stage, never one per map cell.
const FORAGE=(
    young  = matter(cellulose=.24,woodiness=.03,nitrogen=.90,resistance=.08),
    mature = matter(cellulose=.45,woodiness=.10,nitrogen=.60,resistance=.25),
    dry    = matter(cellulose=.50,woodiness=.20,nitrogen=.25,resistance=.42),
    sasa   = matter(cellulose=.46,woodiness=.11,nitrogen=.54,resistance=.30),
    twigs  = matter(cellulose=.42,woodiness=.21,nitrogen=.50,resistance=.46),
    bark   = matter(cellulose=.43,woodiness=.38,nitrogen=.20,resistance=.75),
    acorns = matter(cellulose=.10,woodiness=.04,nitrogen=.50,resistance=.25))
end
