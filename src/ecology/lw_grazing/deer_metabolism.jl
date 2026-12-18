# Same module source as RDLBody, without a dependency on the human LW runner.
include("../../body/macronutrients.jl")

# Seasonal island experiment. Provisional E shares AFTER rumination, not grams
# of raw plant matter. Apply the yield multiplier exactly once at this boundary.
const DEER_NUTRITION=(yield_multiplier=1.03,fast=.35,amino=.15,fat=.50)
const DEER_HOURS_PER_TICK=24.0/ISLAND_YEAR.seconds
const DEER_MACRO=Macronutrients.MacroParameters()

# Keep the historical Herd/BreedingRun layouts readable. Checkpoints for this
# mode carry this additional state in stable animal ID order, including deaths.
struct DeerMetabolism
    bodies::Vector{Macronutrients.MacroBody}
    initial::Float64
end

# Project the RMS of the three human deficits onto the existing 0..100
# condition scale for grazing and conception. The rumen supplies satiety in
# feeding_pressure. This score is neither spendable nor a death threshold.
function deer_condition(body,params=DEER_MACRO)
    body.alive || return 0.
    demand=Macronutrients.body_signals(body,params).body_demand
    BODY.energy_limit*(1-sqrt(demand))
end

deer_metabolism(run)=initial_deer_metabolism(run.trial.island_run.herd)
function initial_deer_metabolism(herd)
    iszero(herd.tick) || throw(ArgumentError("restore deer metabolism with the original run"))
    bodies=[Macronutrients.MacroBody() for _ in herd.alive]
    herd.animals.energy.=deer_condition.(bodies)
    DeerMetabolism(bodies,sum(Macronutrients.nutrient_energy,bodies))
end

function feed_deer_body!(body,digested)
    cfg=DEER_NUTRITION
    incoming=digested*BODY.yield*cfg.yield_multiplier
    Macronutrients.feed!(body,(incoming*cfg.fast,incoming*cfg.amino,incoming*cfg.fat),DEER_MACRO)
end

function advance_deer_body!(body,cost,factor,resting)
    # The old quiet charge already includes tissue upkeep. Terrain can make a
    # single tick dearer than a sprint: saturate intensity, never the E debit.
    span=BODY.flee_cost-BODY.quiet_cost
    extra=cost-BODY.quiet_cost
    rate=factor/DEER_HOURS_PER_TICK
    params=Macronutrients.MacroParameters(basal_rate=BODY.quiet_cost*rate,
        tissue_maintenance_rate=0.,activity_rate=max(span,extra)*rate)
    Macronutrients.advance!(body,params,DEER_HOURS_PER_TICK;
        intensity=clamp(extra/span,0.,1.),sleeping=resting)
    # A concentrated ration may leave pending nutrients in the common gut.
    # advance! retains them until absorption and the energy ledger includes them.
    @assert iszero(body.rejected)
    body
end

# A full pregnancy supplies 63 E. Above the tissue floor, use the same
# proportions as the founder's mobile and structural reserves. No free adult
# tissue or fat on birth. Protein is drawn from amino acids then maternal
# tissue; remaining energy can also be paid from protein if fuels run out.
function deer_newborn_body(invested)
    floor_E=DEER_MACRO.tissue_minimum
    invested>floor_E || throw(ArgumentError("insufficient investment for a live fawn"))
    adult=Macronutrients.MacroBody()
    ratio=(invested-floor_E)/(Macronutrients.nutrient_energy(adult)-floor_E)
    Macronutrients.MacroBody(sugar=adult.sugar*ratio,fat=adult.fat*ratio,
        amino=adult.amino*ratio,tissue=floor_E+(adult.tissue-floor_E)*ratio)
end

function deer_gestation_transfer!(body)
    cfg=DEER_LIFE
    calf=deer_newborn_body(cfg.daily_cost*cfg.gestation_days)
    fuel=(calf.sugar+calf.fat)/cfg.gestation_days
    sugar=min(body.sugar,fuel)
    fat=min(body.fat,fuel-sugar)
    amino=min(body.amino,cfg.daily_cost-sugar-fat)
    tissue=min(max(0.,body.tissue-DEER_MACRO.tissue_minimum),
               max(0.,cfg.daily_cost-sugar-fat-amino))
    body.sugar-=sugar
    body.fat-=fat
    body.amino-=amino
    body.tissue-=tissue
    body.alive=body.tissue>DEER_MACRO.tissue_minimum
    sugar+fat+amino+tissue
end

function deer_body_balance(run,metabolism)
    herd=run.trial.island_run.herd
    bodies=metabolism.bodies
    @assert length(bodies)==length(herd.alive)
    @assert all(i->bodies[i].alive==herd.alive[i] &&
        herd.animals.energy[i]==deer_condition(bodies[i]),eachindex(bodies))
    absorbed=sum(b->b.ingested,bodies)
    @assert absorbed≈deer_ration_energy(herd.animals,deer_forage(metabolism))
    retained=sum(Macronutrients.nutrient_energy,bodies) # includes remains
    spent=sum(b->b.spent,bodies)
    losses=sum(b->b.excreted+b.conversion_loss,bodies)
    pending=sum(d->d.invested,run.life)
    @assert metabolism.initial+absorbed≈retained+spent+losses+pending+run.lost
    (;initial=metabolism.initial,absorbed,retained,spent,losses,pending,lost=run.lost)
end
