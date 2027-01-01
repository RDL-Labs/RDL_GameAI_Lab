# Optional replay timing. One GPU batch uses four saved observers; the
# CPU measurement times just the new reader + 24-way comparison.
using JSON3, Statistics
module LW
const IDS=("npc_a","npc_b","npc_c","npc_d")
end
include("tree_plot.jl")
include("gpu.jl")
const V=VillageEyes
const C=RGBDCamera
const path=only(ARGS)
function frameset()
    frames=JSON3.read(read(joinpath(path,"far.json"))).trial
    result=NamedTuple[]
    ids=LW.IDS
    for index in 1:11:min(1093,length(frames))
        f=frames[index]
        any(isnothing,f.gaze) && continue
        positions=Dict(a=>Tuple(Float64.(f.positions[i])) for (i,a) in enumerate(ids))
        yaw=Dict(a=>Float64(f.gaze[i].yaw) for (i,a) in enumerate(ids))
        widths=Dict(a=>Int(f.gaze[i].width) for (i,a) in enumerate(ids))
        push!(result,(;positions,yaw,widths))
    end
    result
end
function batch(backend,frames,plants,stock)
    hits=0
    for frame in frames
        (;positions,yaw,widths)=frame
        V.prepare!(backend,LW.IDS,positions,yaw,widths)
        for (i,a) in enumerate(LW.IDS)
            balls=V.visible_parts(plants,stock,positions,a)
            images=ntuple(2) do j
                V.panel_image(backend,backend.mesh,2i-2+j,positions[a],yaw[a]+(j==1 ? -V.PANEL.yaw : V.PANEL.yaw),widths[a],balls)
            end
            obs=V.decode(images)
            hits+=count(isfinite,obs.rays)
        end
    end
    hits
end
function read_batch(pictures,memories)
    count(p->tree_match(tree_signature(p),memories).status==:distinct,pictures)
end

function reader_time(width)
    trees=tree_set()
    distance=TREE_PLOT.distance
    memories=[tree_signature(tree_photo(p.bare,width,distance,0.)) for p in trees]
    pictures=[tree_photo(p.bare,width,distance+TREE_PLOT.backstep,a)
        for p in trees for a in TREE_PLOT.bearings]
    read_batch(pictures,memories)
    samples=map(1:6) do _
        GC.gc()
        measured=@timed sum(read_batch(pictures,memories) for _ in 1:100)
        n=100length(pictures)
        (;us=1e6*measured.time/n,bytes=measured.bytes/n)
    end
    println((width=width,median_us=median(s.us for s in samples),bytes=samples[1].bytes))
end

function bench()
    world=JSON3.read(read(joinpath(path,"world.json")))
    sites=world.sites
    stock=[s.far for s in sites]
    base=V.plant_parts.(sites)
    varied=[V.plant_parts(merge(NamedTuple(s),(tree_seed=UInt64(TREE_PLOT.start_seed+i-1),)))
        for (i,s) in enumerate(sites)]
    sets=[base,varied]
    frames=frameset()
    @assert length(frames)>=6
    backend=VillageGPU.Renderer(C.load_mesh(joinpath(path,"mesh.bin")))
    println((device=backend.device,frames=length(frames),bare=[sum(length(p.bare) for p in ps) for ps in sets]))
    try
        times=zeros(2,6)
        for ps in sets
            batch(backend,frames[1:6],ps,stock)
        end
        for (it,order) in enumerate(((1,2),(2,1),(1,2),(2,1),(1,2),(2,1)))
            for i in order
                GC.gc()
                t=@timed batch(backend,frames,sets[i],stock)
                times[i,it]=1e3*t.time/(4length(frames))
            end
            println((it,times[:,it]))
            flush(stdout)
        end
        m=median(times;dims=2)
        println((median_ms=vec(m),change_pct=100*(m[2]/m[1]-1)))
    finally
        close(backend)
    end
end
foreach(reader_time,V.WIDTHS)
bench()
