using Test, Serialization
module TimeForecastChecks
include("../../src/lw/learning/time_forecast.jl")
include("../../src/lw/learning/time_forecast.jl") # Component entrypoints may repeat includes.
end
const TF=TimeForecastChecks

@testset "duration forecast has a tolerance band, not a terminal state" begin
    forecast=TF.time_forecast(12.)
    @test forecast==Dict("nominal_seconds"=>12.,"center_seconds"=>12.,
        "margin_seconds"=>6.,"lower_seconds"=>6.,"upper_seconds"=>18.)
    for elapsed in (0.,12.,15.,18.)
        @test TF.time_forecast_residual(forecast,elapsed)==0.
    end
    @test TF.time_forecast_residual(forecast,19.2)≈.1
    @test TF.time_forecast_residual(forecast,sum(fill(1.,20)))==TF.time_forecast_residual(forecast,20.)
    @test TF.time_forecast(0.)["upper_seconds"]==5.
    @test TF.time_forecast(12.;upper=30.)["upper_seconds"]==30.
    @test TF.time_forecast(12.;upper=10.)["upper_seconds"]==18.
    @test all(value->value isa Float64,values(forecast))
end

@testset "completed experience updates the next forecast and spread" begin
    model=TF.time_forecast_model();forecast=TF.time_forecast(12.;model)
    frozen=deepcopy(forecast)
    @test TF.time_forecast_learn!(model,forecast,18.;completed=true)
    @test forecast==frozen
    @test model["center_ratio"]≈1.1
    @test model["spread_ratio"]≈.5
    @test model["completed"]==1 && model["censored"]==0
    @test TF.time_forecast(12.;model)["center_seconds"]≈13.2
    for _ in 1:20
        next_forecast=TF.time_forecast(12.;model)
        TF.time_forecast_learn!(model,next_forecast,12.;completed=true)
    end
    @test model["center_ratio"]<1.01
    @test TF.time_forecast(12.;model)["margin_seconds"]==TF.TIME_FORECAST_RULES.minimum_margin_seconds
end

@testset "unfinished duration is a lower bound, not an arrival" begin
    model=TF.time_forecast_model();forecast=TF.time_forecast(12.;model)
    frozen=deepcopy(forecast)
    @test TF.time_forecast_learn!(model,forecast,60.;completed=false)
    @test model["center_ratio"]==1. && model["spread_ratio"]==.5
    @test model["completed"]==0 && model["censored"]==1
    next_forecast=TF.time_forecast(12.;model)
    @test next_forecast["center_seconds"]==12.
    @test next_forecast["upper_seconds"]==60.
    @test next_forecast["lower_seconds"]==6.
    @test forecast==frozen
    # A subsequent success can retire a one-off incomplete bound.
    TF.time_forecast_learn!(model,next_forecast,18.;completed=true)
    @test model["lower_bound_ratio"]==0. && model["censored"]==1
    @test TF.time_forecast(12.;model)["upper_seconds"]<60.
    io=IOBuffer();serialize(io,(model=model,forecast=forecast));seekstart(io)
    restored=deserialize(io)
    @test restored.model==model && restored.forecast==forecast
    @test TF.time_forecast(12.;model=restored.model)==TF.time_forecast(12.;model)
end

@testset "invalid forecast evidence is rejected before mutation" begin
    for value in (true,-1.,NaN,Inf,"12")
        @test_throws ArgumentError TF.time_forecast(value)
        @test_throws ArgumentError TF.time_forecast_residual(TF.time_forecast(12.),value)
    end
    model=TF.time_forecast_model();forecast=TF.time_forecast(12.);before=deepcopy(model)
    @test_throws ArgumentError TF.time_forecast_learn!(model,forecast,12.;completed=1)
    @test_throws ArgumentError TF.time_forecast_learn!(model,forecast,NaN;completed=true)
    @test model==before
    bad_model=deepcopy(model);bad_model["center_ratio"]=Inf
    @test_throws ArgumentError TF.time_forecast(12.;model=bad_model)
    @test_throws ArgumentError TF.time_forecast(floatmax(Float64))
end
