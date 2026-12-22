# Same summer world and clock, no people or deer taking actions. Windows
# diagnostics only. The affinity applies to this Julia thread until return.
include("life_summer_ecology.jl")
include("life_district_only.jl")

function on_test_cpu(f,logical_cpu)
    @assert Sys.iswindows() && Threads.nthreads()==1 && 0<=logical_cpu<8sizeof(UInt)
    thread=ccall((:GetCurrentThread,"kernel32"),stdcall,Ptr{Cvoid},())
    set_mask(mask)=ccall((:SetThreadAffinityMask,"kernel32"),stdcall,UInt,(Ptr{Cvoid},UInt),thread,mask)
    saved=set_mask(UInt(1)<<logical_cpu)
    iszero(saved) && error("cannot select test CPU")
    try
        @assert test_cpu()==logical_cpu
        f()
    finally
        iszero(set_mask(saved)) && error("failed to restore benchmark thread affinity")
    end
end

test_cpu()=Int(ccall((:GetCurrentProcessorNumber,"kernel32"),stdcall,UInt32,()))

function district_world_cost(full,district,cpus)
    header=(firstday=496,)
    rows=NamedTuple[]
    for (i,cpu) in pairs(cpus)
        on_test_cpu(cpu) do
            order=iseven(i) ? (district,full) : (full,district)
            for source in order
                measure_ecology(source,header,false,1)
            end
            for source in order
                GC.gc()
                trial=measure_ecology(source,header,false,10)
                @test [r.day for r in trial.rows]==collect(496:505)
                @test all(r->r.alive==r.deer_seconds==0,trial.rows)
                row=(;cpu,label=source==full ? "island" : "district",elapsed_s=trial.elapsed_s,
                    gc_s=sum(r.gc_s for r in trial.rows),bytes=sum(r.bytes for r in trial.rows))
                @test test_cpu()==cpu
                push!(rows,row)
                println(row)
                flush(stdout)
            end
        end
    end
    (;firstday=496,days=10,rows)
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_district_world_cost.jl FULL_495 DISTRICT_495 CPU_IDS_CSV NEW_REPORT")
    ispath(ARGS[4]) && error("choose a new report file")
    let report
        @testset "District world clock, no human decisions" begin
            report=district_world_cost(ARGS[1],ARGS[2],parse.(Int,split(ARGS[3],',')))
        end
        life_write(ARGS[4],report)
    end
end
