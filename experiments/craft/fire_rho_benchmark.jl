# Local benchmark, no change to LW clocks or actor logic. Optional --previous
# uses just the committed Hearth code at the pinned parent of this experiment.
using Printf
include("../../src/lw/LW.jl")

module PreviousFire
using ..LW: TreeResources, BranchWeather, TreePiece, wood_surface, take_tree_piece!, pick_fallen_branch!
if "--previous" in ARGS
    root = normpath(joinpath(@__DIR__,"..",".."))
    revision = "c81ca6acad8d8ab8711e48612683ae911ddd4f5e:src/lw/world/hearth.jl"
    Base.include_string(@__MODULE__,read(`git -C $root show $revision`,String),revision)
end
end

# Each element is an independent copy of the same experiment. Preparing the
# tree landscape, harvesting and replication are outside the timed region.
function fire_seed()
    trees = LW.tree_landscape_scene(20261005).tree_resources
    first_id = first(sort!(collect(keys(trees.trees))))
    piece = first(LW.tree_parts(trees,first_id,:branch,0))
    (;trees,piece)
end

function fire_batch(seed, case, copies)
    kind = case in (:torch,:torch_window) ? :torch : :hearth
    model = case == :previous ? PreviousFire : LW
    fire = case == :previous ? model.Hearth(0,0;ember_s=30) : LW.Hearth(0,0;kind,ember_s=30)
    @assert model.feed_branch!(fire,deepcopy(seed.trees),seed.piece,0)
    @assert fire.dry_wood == 367
    [deepcopy(fire) for _ in 1:copies]
end

# Give every clock the same absolute instants. The checksum forces the same
# output demand (current phase) without timing a renderer or a logging callback.
@inline fire_step!(fire,t,::Val{:previous}) = PreviousFire.advance_fire!(fire,t)
@inline fire_step!(fire,t,::Val{:far}) = LW.advance_fire!(fire,t;distant=true)
@inline fire_step!(fire,t,::Val{:high}) = LW.advance_fire!(fire,t;rho=:high)
@inline fire_step!(fire,t,::Val) = LW.advance_fire!(fire,t)

function run_fire_batch!(fires, times, mode::Val)
    score = 0
    for t in times, fire in fires
        phase = fire_step!(fire,t,mode)
        score += phase == :flame ? 3 : phase == :embers ? 2 : phase == :faint ? 1 : 0
    end
    score
end

# Output-only use. Include building the schedule, checking on every query
# and settling every fire at the final instant in the measured time.
function run_fire_batch!(fires, times, ::Union{Val{:torch_window},Val{:hearth_window},Val{:camp_window}})
    schedule = Vector{Tuple{Int,Int}}(undef,length(fires))
    limit = last(times)
    for i in eachindex(fires)
        signal = LW.fire_window(fires[i],limit)
        schedule[i] = (signal.end_s,signal.heat)
    end
    score = 0
    for t in times, i in eachindex(fires)
        deadline,heat = schedule[i]
        if t >= deadline
            LW.advance_fire!(fires[i],t)
            signal = LW.fire_window(fires[i],limit)
            heat = signal.heat
            schedule[i] = (signal.end_s,heat)
        end
        score += heat
    end
    score
end

function fire_sample!(fires, times, mode::Val)
    measured = @timed run_fire_batch!(fires,times,mode)
    expected = sum(t<367 ? 3 : t<458 ? 2 : t<487 ? 1 : 0 for t in times)
    @assert measured.value == length(fires)*expected
    @assert all(f->f.now_s == last(times) && f.hot_s == 487 && f.dry_wood == f.ember_s == 0 &&
                      f.burned == f.supplied == 367 && isempty(f.drying),fires)
    (;ns=measured.time*1e9/(length(fires)*length(times)), measured.bytes, measured.gctime)
end

function benchmark_fires()
    seed = fire_seed()
    modes = [:torch,:hearth,:far,:high,:torch_window,:hearth_window]
    "--previous" in ARGS && push!(modes,:previous)
    trials = 11
    println((;julia=VERSION, cpu=Sys.CPU_NAME, threads=Threads.nthreads(), trials))
    for mode in modes
        fire_sample!(fire_batch(seed,mode,2),1:600,Val(mode))
    end
    for step in (1,30,600)
        times = step:step:600
        # Reuse finite pools of independent fires to keep the working set
        # comparable. Reset outside measurement; keep fixture IO separate.
        copies = 2048
        pools = Dict(mode=>fire_batch(seed,mode,copies) for mode in modes)
        samples = Dict(mode=>NamedTuple[] for mode in modes)
        repeats = step == 1 ? 1 : step == 30 ? 8 : 64
        for trial in 0:trials
            order = circshift(modes,trial)
            isodd(trial) && reverse!(order)
            for mode in order
                batch = pools[mode]
                elapsed = 0.
                allocated = 0
                gc_s = 0.
                for _ in 1:repeats
                    reset_fires!(batch)
                    result = fire_sample!(batch,times,Val(mode))
                    elapsed += result.ns
                    allocated += result.bytes
                    gc_s += result.gctime
                end
                trial == 0 || push!(samples[mode],(;ns=elapsed/repeats,allocated,gc_s))
            end
        end
        println((;step,copies,repeats,updates=copies*length(times)*repeats))
        for mode in modes
            rows = samples[mode]
            ns = sort(getproperty.(rows,:ns))
            @printf("%-13s median %7.3f ns  range %7.3f - %7.3f  max bytes %d  gc_s %.6f\n",
                mode,ns[cld(trials,2)],first(ns),last(ns),maximum(r->r.allocated,rows),sum(r->r.gc_s,rows))
        end
    end
end

function reset_fires!(fires)
    for fire in fires
        fire.now_s = fire.hot_s = fire.burned = 0
        fire.ember_s = 30
        fire.dry_wood = fire.supplied
    end
end

# Smaller mixed group with staggered prior burn times. Resetting the nine
# clocks is included equally in this measurement. No two deadlines coincide
# for the same transition. The old model supplies only the combustion clock.
function run_mixed!(fires, mode::Val, repeats)
    total = 0
    for _ in 1:repeats
        for (i,fire) in enumerate(fires)
            age = 41*(i-1)
            fire.now_s = 0
            fire.hot_s = fire.burned = age
            fire.dry_wood = fire.supplied-age
            fire.ember_s = min(30+age,LW.HEARTH_RULES.ember_cap_s)
        end
        total += run_fire_batch!(fires,1:600,mode)
    end
    total
end

function mixed_sample!(fires, mode::Val, repeats)
    measured = @timed run_mixed!(fires,mode,repeats)
    expected = sum(3*(366-41*(i-1)) + 2*91 + 29 for i in eachindex(fires))
    @assert measured.value == expected*repeats
    @assert all(f->f.now_s==600 && f.burned==367 && f.hot_s==487 && f.ember_s==0, fires)
    (;us=measured.time*1e6/repeats,bytes=measured.bytes/repeats,measured.gctime)
end

function benchmark_camp()
    seed = fire_seed()
    modes = [:auto,:camp_window]
    "--previous" in ARGS && push!(modes,:previous)
    current = vcat(fire_batch(seed,:hearth,1),fire_batch(seed,:torch,8))
    old = :previous in modes ? fire_batch(seed,:previous,9) : nothing
    rows = Dict(mode=>NamedTuple[] for mode in modes)
    for trial in 0:11
        order = circshift(modes,trial)
        isodd(trial) && reverse!(order)
        for mode in order
            fires = mode == :previous ? old : current
            result = mixed_sample!(fires,Val(mode),512)
            trial == 0 || push!(rows[mode],result)
        end
    end
    println("8 torches + 1 hearth, 600 s, 1 s queries, 512 repetitions/batch")
    for mode in modes
        samples = rows[mode]
        us = sort(getproperty.(samples,:us))
        @printf("%-13s median %7.3f us  range %7.3f - %7.3f  max bytes %.1f  gc_s %.6f\n",
            mode,us[6],first(us),last(us),maximum(r->r.bytes,samples),sum(r->r.gctime,samples))
    end
end

benchmark_fires()
benchmark_camp()
