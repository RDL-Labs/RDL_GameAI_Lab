using Test, Base64
include("passage.jl")
include("checks.jl")
function main(input_dir,output)
    input=JSON3.read(read(joinpath(input_dir,"b5.json"),String))
    report=run_passage(input)
    println("observation ",report.obstacle)
    for row in report.rows
        println(row.label,"  over ",round(row.cross*100;digits=2),"%, detour ",round(row.detour*100;digits=2),"%")
        for o in row.options
            println(o.key,"   ",round.([o.distance,o.energy,o.seconds,o.success,o.score,o.probability];digits=4)," n=",o.count)
        end
    end
    checks=sensitivity(report)
    println("sensitivity ",checks)
    verify(input,report,checks)
    mkpath(output)
    json=JSON3.write((;report...,checks))
    write(joinpath(output,"result.json"),json*"\n")
    html=replace(read(joinpath(@__DIR__,"plot.html.in"),String),
        "__B5_PNG__"=>"data:image/png;base64,"*base64encode(read(joinpath(input_dir,"b5.png"))),
        "__RESULT_JSON__"=>json)
    write(joinpath(output,"index.html"),html)
    println(joinpath(output,"index.html"))
end
main(length(ARGS)>=1 ? ARGS[1] : (@__DIR__),
     length(ARGS)>=2 ? ARGS[2] : normpath(joinpath(@__DIR__,"../../../outputs/log-b5")))
