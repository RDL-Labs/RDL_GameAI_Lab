# Capture a trusted, uninterrupted summer night in the original implementation.
# Use a temporary four-person source tree. The checkpoint is for this probe only.
using Test
include("life_probe_copy.jl")
const light_samples=Tuple{Float64,Float64,Float64,Float64,Int,Int}[]
const night_warm=180
const night_measure=900
const night_start=Ref(0)
const night_file=Ref("")
struct NightEnd <: Exception end

function capture_night(sec,state,focus_positions,life)
    @assert !life.deer_enabled && life.picked[]==life.unavailable[]==0
    @assert isempty(life.pending) && isempty(life.receipts)
    @assert life.run.trial.island_run.herd.tick*1_000_000==life.joined_us+sec*1_000_000
    serialize(night_file[],(;sec,state,focus_positions))
    println("Saved pre-night state at ",sec)
    flush(stdout)
end

function night_capture_source(root,old)
    code=replace(read(old,String),"\r\n"=>"\n")
    for (anchor,hook) in (
        "for emitter in field.emitters"=>"rays=0; visits=0",
        "for occluder in field.occluders"=>"rays+=1",
        "occluder.object_index==emitter.object_index"=>"visits+=1",
        "    brightest\nend"=>"push!(Main.light_samples,(x,z,ambient,brightest,rays,visits))")
        @assert count(anchor,code)==1
        code=replace(code,anchor=>hook*"\n"*anchor)
    end
    write(joinpath(root,"src/lw/perception/local_lighting.jl"),code)
    instrument_life_copy(root,"tick_time=lw_tick_time(clock,world_offset+",
        "sec==Main.night_start[] && Main.capture_night(sec,@lw_capture(),focus_positions,island_life)")
end

function capture_496(source,dir,out,old)
    ispath(out) && error("use a new directory")
    input_path=joinpath(dir,"input.json")
    ref=JSON3.read(read(joinpath(@__DIR__,"life_scan_496_497_506.json"),String))
    @assert bytes2hex(open(sha256,source))==ref.source_sha
    @assert bytes2hex(open(sha256,input_path))==ref.input_sha
    clock=JSON3.read(read(input_path,String)).clock
    night_start[]=clock.phase_boundaries_us[3]÷1_000_000
    mkpath(out)
    night_file[]=joinpath(out,"night.jls")
    trace=Any[]
    function record(stamp,w,previous,receipts,activity,cargo)
        sec=stamp.local_us÷1_000_000+1
        sec%3600==0 && (println("Day ",stamp.world_day," second ",sec);flush(stdout))
        sec<=night_start[] && return
        @assert stamp.illumination==0. && isempty(receipts)
        push!(trace,Tuple((w.positions[a],get(previous,a,nothing)) for a in LW.IDS))
        if length(trace)==night_warm+night_measure
            bodies=map(a->LW.bodydict(w.bodies[a]),LW.IDS)
            serialize(joinpath(out,"reference.jls"),(;trace,bodies,activity,cargo,inventory=w.inventory,
                samples=light_samples,ref.input_sha,ref.source_sha,old_sha=bytes2hex(open(sha256,old))))
            throw(NightEnd())
        end
    end
    saved=deserialize(source)
    @assert saved.run.elapsed==495 && saved.version==VERSION
    @test_throws NightEnd summer_entry(saved,ref.source_sha,out,nothing,record;deer_enabled=false)
    @test length(trace)==night_warm+night_measure && !isempty(light_samples)
    println("Recorded ",length(light_samples)," illumination queries")
end

if abspath(PROGRAM_FILE)==@__FILE__
    length(ARGS)==4 || error("life_lighting_496.jl EVE_JLS NO_DEER_DIR NEW_DIR BEFORE_LIGHTING_JL")
    load_life_probe(Pair{String,String}[];before_load="night_capture_source(trial_root,ARGS[4])\n")
    include("life_summer.jl")
    @testset "Capture night 496" capture_496(ARGS...)
end
