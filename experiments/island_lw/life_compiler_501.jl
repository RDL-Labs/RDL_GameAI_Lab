# One process per Julia compiler configuration. Same single-core field probe
# and evidence as the map-size experiment. The baseline directory must be trusted.
const COMPILER_PROBE_START=time_ns()
using LinearAlgebra
include("life_district_field_cost.jl")

function compiler_probe(dir,cpu,output,baseline)
    ispath(output) && error("choose a new output directory")
    classes=field_cpu_classes()
    @assert classes[cpu]==maximum(values(classes))
    @assert Threads.nthreads()==1 && Threads.ngcthreads()==1
    BLAS.set_num_threads(1)
    files=(joinpath(dir,"joined-500.jls"),joinpath(dir,"input.json"))
    digest(path)=bytes2hex(open(sha256,path))
    hashes=map(digest,files)
    prev=JSON3.read(read(joinpath(@__DIR__,"life_district_field_501.json"),String))
    @assert hashes==(prev.hashes[1],prev.hashes[3])
    input=JSON3.read(read(last(files),String))
    cfg=(;julia=string(VERSION),processor=Sys.CPU_NAME,cpu,day=501,hashes,threads=Threads.nthreads(),
        gc=Threads.ngcthreads(),blas=BLAS.get_num_threads(),warm=prev.warm,measure=prev.measure)
    settings=(opt_level=Int(Base.JLOptions().opt_level),inline=Bool(Base.JLOptions().can_inline))
    reference=if baseline===nothing
        nothing
    else
        prior=deserialize(joinpath(baseline,"reference.jls"))
        @assert prior.cfg==cfg
        prior.evidence
    end
    mkpath(output)
    println(cfg," ",settings)
    flush(stdout)
    warmup=@elapsed on_test_cpu(cpu) do
        field_sample(first(files),input,60,120)
    end
    ready_s=(time_ns()-COMPILER_PROBE_START)/1e9
    println("Warmup complete ",warmup," s")
    flush(stdout)
    rows=NamedTuple[]
    for repeat in 1:2
        sample=on_test_cpu(cpu) do
            field_sample(first(files),input,cfg.warm,cfg.measure)
        end
        @test sample.report.cpu==cpu
        if reference===nothing
            reference=sample.evidence
        else
            for key in keys(reference)
                @test isequal(sample.evidence[key],reference[key])
            end
        end
        println("Run ",repeat," ",sample.report.field)
        flush(stdout)
        push!(rows,sample.report)
    end
    @assert hashes==map(digest,files)
    if baseline===nothing
        serialize(joinpath(output,"reference.jls"),(;cfg,evidence=reference))
    end
    (;cfg,settings,compared_to_baseline=baseline!==nothing,ready_s,warmup_s=warmup,
        matched=keys(reference),events=length(reference.events),rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS) in (3,4) || error("life_compiler_501.jl FIRST5_DIR CPU NEW_OUTPUT [BASELINE_DIR]")
    let result
        @testset "501 single-core compiler comparison" begin
            result=compiler_probe(ARGS[1],parse(Int,ARGS[2]),ARGS[3],length(ARGS)==4 ? ARGS[4] : nothing)
        end
        life_write(joinpath(ARGS[3],"report.json"),result)
    end
end
