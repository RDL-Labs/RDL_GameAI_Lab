using JSON3
include("../../src/ecology/lw_grazing/LWGrazing.jl")
const Deer=LWGrazing.DeerHerd
const H=LWGrazing.H
const SCENE=JSON3.read(read(joinpath(@__DIR__,"../fishing/inputs/shared-rod-20261207.json"))).scene
# Fixed world inputs only. A-C adults, D yearling, E/F young. No leader;
# only kin recognition and attention differ, not the body or speed.
const START=[(-10.,26.),(-7.,28.),(-5.,25.),(-1.,27.),(-7.,26.),(-4.,27.)]
const MOTHERS=[0,1,1,0,2,3]
const YOUNG=(5,6)
const SEEDS=20261215:20261219
const DAY=Int(LWGrazing.AmbientVision.RULE.day_seconds)
const PULSE=0:4
const WINDOW=30
disturbance(t)=t in PULSE ? (-16. + .3*t,26.) : nothing
family(seed;bonds=true,synchrony=true)=Deer.build(SCENE,START,MOTHERS;
    seed,habitat_seed=first(SEEDS),bonds,synchrony,young=YOUNG)
