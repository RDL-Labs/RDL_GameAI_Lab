include("../../lw/world/plant_traits.jl")

# Provisional deer response to material, normalized to ordinary mature grass.
# Even at the lowest N index some fermentation continues. The soluble
# remainder is still accessible. A woody barrier also shields cellulose.
const DEER_DIGESTION=(microbe_floor=.50,)
function plant_recovery(properties)
    # A trial can override individual entries with plain named tuples.
    plant=PlantTraits.matter(;properties...)
    microbes=island_mix(DEER_DIGESTION.microbe_floor,1.,plant.nitrogen)
    soluble=1-(plant.cellulose+plant.woodiness)
    accessible=plant.cellulose*(1-plant.woodiness)
    efficiency=soluble+accessible*microbes
    # Resistance delays processing without charging a second intake cost.
    rate=microbes/(1+plant.cellulose+plant.woodiness+plant.resistance)
    (;efficiency,rate)
end

# Keep the reference fixed when experimenting with a different local crop.
const MATURE_RECOVERY=plant_recovery(PlantTraits.FORAGE.mature)
function plant_digestion(plant)
    recovery=plant_recovery(plant)
    (yield=recovery.efficiency/MATURE_RECOVERY.efficiency,
     fermentation=recovery.rate/MATURE_RECOVERY.rate)
end

# Construct once per run. The stomach tracks intake in the order used by
# island_portions. Acorns retain their own nutrient split and rumen tracer.
function plant_diet(traits::NamedTuple)
    leaves=(traits.young,traits.mature,traits.dry,traits.sasa,traits.twigs,traits.bark)
    (leaves=map(plant_digestion,leaves),acorns=plant_digestion(traits.acorns))
end
