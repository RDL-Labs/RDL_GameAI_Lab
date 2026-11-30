using Test, Serialization

# Pure accounting contracts: no world, actor policy, RNG, or simulation startup.
module OutcomeForecastChecks
include("../../src/lw/decision/outcome_forecast.jl")
end
const OFC=OutcomeForecastChecks

function forecast_fixture(branches;owner="observer",observed_us=100,horizon_seconds=60.,
        unit=:subjective_loss,costs=NamedTuple())
    OFC.OutcomeForecast(owner,observed_us,horizon_seconds,unit,branches;costs)
end

@testset "hold and action share explicit future loss accounting" begin
    hold=forecast_fixture((OFC.OutcomeBranch(:retain,1.;losses=(shortage=4.,spoilage=2.)),))
    action=forecast_fixture((
        OFC.OutcomeBranch(:delivered,.75;gains=(relationship=2.,),losses=(shortage=1.,)),
        OFC.OutcomeBranch(:undelivered,.25;losses=(shortage=4.,spoilage=2.)),
    );costs=(energy=.4,time=.6))
    @test OFC.outcome_value(hold)==(gain=0.,loss=6.,cost=0.,net=-6.)
    @test OFC.outcome_value(action)==(gain=1.5,loss=2.25,cost=1.,net=-1.75)
    compared=OFC.compare_outcomes(action,hold)
    @test compared.gain_difference==1.5
    @test compared.avoided_loss==3.75
    @test compared.additional_cost==1.
    @test compared.advantage==4.25
    @test OFC.compare_outcomes(hold,action).advantage==-4.25
    @test OFC.compare_outcomes(hold,hold).advantage==0.

    # An equal forecast loss in both alternatives changes their absolute value,
    # but cannot create a preference or count as an action benefit.
    shifted_hold=forecast_fixture((OFC.OutcomeBranch(:retain,1.;losses=(shortage=4.,spoilage=2.,common=5.)),))
    shifted_action=forecast_fixture((
        OFC.OutcomeBranch(:delivered,.75;gains=(relationship=2.,),losses=(shortage=1.,common=5.)),
        OFC.OutcomeBranch(:undelivered,.25;losses=(shortage=4.,spoilage=2.,common=5.)),
    );costs=(energy=.4,time=.6))
    @test OFC.outcome_value(shifted_hold).net==OFC.outcome_value(hold).net-5.
    @test OFC.outcome_value(shifted_action).net==OFC.outcome_value(action).net-5.
    @test OFC.compare_outcomes(shifted_action,shifted_hold).advantage==compared.advantage
end

@testset "attempt cost survives uncertainty and unsuccessful outcomes" begin
    for probability in (0.,.2,.8,1.)
        forecast=forecast_fixture((
            OFC.OutcomeBranch(:success,probability;gains=(relief=10.,),losses=(owned_resource=2.,)),
            OFC.OutcomeBranch(:failure,1-probability;losses=(unresolved=3.,)),
        );costs=(attempt=1.5,))
        expected=OFC.outcome_value(forecast)
        @test expected.gain≈10probability
        @test expected.loss≈2probability+3(1-probability)
        @test expected.cost==1.5
        @test expected.net≈11probability-4.5
        @test Tuple(branch.probability for branch in forecast.branches)==(probability,1-probability)
    end
    failure=forecast_fixture((OFC.OutcomeBranch(:failure,1.;losses=(damage=4.,)),);costs=(attempt=2.,))
    idle=forecast_fixture((OFC.OutcomeBranch(:hold,1.),))
    @test OFC.outcome_value(failure).net==-6.
    @test OFC.compare_outcomes(failure,idle).advantage==-6.
    @test OFC.outcome_value(idle)==(gain=0.,loss=0.,cost=0.,net=0.)

    # Hold may itself consume time or energy; only the cost difference counts.
    costly_hold=forecast_fixture((OFC.OutcomeBranch(:hold,1.),);costs=(maintenance=1.,))
    @test OFC.compare_outcomes(failure,costly_hold).additional_cost==1.
    @test OFC.compare_outcomes(failure,costly_hold).advantage==-5.
end

@testset "comparison rejects different observation and valuation frames" begin
    branches=(OFC.OutcomeBranch(:retain,1.;losses=(shortage=2.,)),)
    reference=forecast_fixture(branches)
    for other in (
        forecast_fixture(branches;owner="other observer"),
        forecast_fixture(branches;observed_us=101),
        forecast_fixture(branches;horizon_seconds=61.),
        forecast_fixture(branches;unit=:energy),
    )
        @test_throws ArgumentError OFC.compare_outcomes(reference,other)
        @test_throws ArgumentError OFC.compare_outcomes(other,reference)
    end
    @test OFC.outcome_value(forecast_fixture(branches;observed_us=0,horizon_seconds=0.)).loss==2.
end

@testset "unknown and invalid values do not become zero or normalized certainty" begin
    valid=OFC.OutcomeBranch(:retained,1.)
    for invalid in (nothing,missing,true,-.1,1.1,NaN,Inf,-Inf)
        @test_throws ArgumentError OFC.OutcomeBranch(:invalid,invalid)
    end
    for invalid in (nothing,missing,true,-1.,NaN,Inf,-Inf)
        @test_throws ArgumentError OFC.OutcomeBranch(:invalid,1.;gains=(value=invalid,))
        @test_throws ArgumentError OFC.OutcomeBranch(:invalid,1.;losses=(value=invalid,))
        @test_throws ArgumentError forecast_fixture((valid,);costs=(value=invalid,))
    end
    @test_throws MethodError OFC.OutcomeBranch("not a symbol",1.)
    @test_throws MethodError OFC.OutcomeBranch(nothing,1.)
    @test_throws ArgumentError forecast_fixture(())
    @test_throws ArgumentError forecast_fixture((nothing,))
    @test_throws ArgumentError forecast_fixture((valid,nothing))
    @test_throws ArgumentError forecast_fixture((
        OFC.OutcomeBranch(:duplicate,.5),OFC.OutcomeBranch(:duplicate,.5),))
    for probabilities in ((.4,.4),(.6,.6),(0.,0.),(.75,0.))
        @test_throws ArgumentError forecast_fixture((
            OFC.OutcomeBranch(:first,probabilities[1]),
            OFC.OutcomeBranch(:second,probabilities[2]),))
    end
    # The documented floating-point tolerance accepts representation drift,
    # but preserves the supplied probabilities rather than renormalizing them.
    near_one=(.5,.5+4e-13)
    retained=forecast_fixture((
        OFC.OutcomeBranch(:first,near_one[1]),OFC.OutcomeBranch(:second,near_one[2]),))
    @test Tuple(branch.probability for branch in retained.branches)==near_one
    @test sum(branch.probability for branch in retained.branches)!=1.
    for invalid in ("",nothing,missing,1)
        @test_throws ArgumentError forecast_fixture((valid,);owner=invalid)
    end
    for invalid in (nothing,missing,true,-1,1.5,BigInt(typemax(Int))+1)
        @test_throws ArgumentError forecast_fixture((valid,);observed_us=invalid)
    end
    for invalid in (nothing,missing,true,-1.,NaN,Inf,-Inf)
        @test_throws ArgumentError forecast_fixture((valid,);horizon_seconds=invalid)
    end
    @test_throws MethodError forecast_fixture((valid,);unit="unknown scale")
    @test_throws ArgumentError forecast_fixture((
        OFC.OutcomeBranch(:overflow,1.;losses=(first=floatmax(Float64),second=floatmax(Float64))),))
    @test_throws ArgumentError forecast_fixture((valid,);
        costs=(first=floatmax(Float64),second=floatmax(Float64)))
    huge_gain=forecast_fixture((OFC.OutcomeBranch(:gain,1.;gains=(value=1e308,)),))
    huge_loss=forecast_fixture((OFC.OutcomeBranch(:loss,1.;losses=(value=1e308,)),))
    @test_throws ArgumentError OFC.compare_outcomes(huge_gain,huge_loss)
end

@testset "frozen forecasts and independent snapshots survive serialization" begin
    original=forecast_fixture((
        OFC.OutcomeBranch(:success,.25;gains=(relief=8,),losses=(stock=2,)),
        OFC.OutcomeBranch(:failure,.75;losses=(unresolved=4,)),
    );costs=(attempt=1,))
    frozen=OFC.outcome_snapshot(original)
    @test isimmutable(original) && all(isimmutable,original.branches)
    @test original.costs.attempt isa Float64
    @test original.branches[1].gains.relief isa Float64
    @test_throws ErrorException setfield!(original,:horizon_seconds,120.)
    @test_throws ErrorException setfield!(original.branches[1],:probability,.75)
    snapshot=OFC.outcome_snapshot(original)
    empty!(snapshot.branches)
    @test OFC.outcome_snapshot(original)==frozen
    buffer=IOBuffer();serialize(buffer,original);seekstart(buffer)
    restored=deserialize(buffer)
    @test OFC.outcome_snapshot(restored)==frozen
    @test OFC.outcome_value(restored)==OFC.outcome_value(original)
    @test OFC.compare_outcomes(restored,original).advantage==0.
    empty!(OFC.outcome_snapshot(restored).branches)
    @test OFC.outcome_snapshot(restored)==frozen
end
