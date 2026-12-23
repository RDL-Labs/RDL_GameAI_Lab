# Run from a trusted, frozen pre-sighting source tree. Instrument a disposable
# four-actor copy only. Never modify the original run or its input.
length(ARGS)==2 || error("life_food_sighting_capture.jl ORIGINAL_LIFE_DIR NEW_OUTPUT")
const base_dir=abspath(ARGS[1])
const output=abspath(ARGS[2])
ispath(output) && error("output must be new")
mkpath(output)
include(joinpath(pwd(),"experiments/island_lw/life_probe_copy.jl"))
const probe_start=8*17280*1_000_000
const d_seen=Ref(false)
function capture(map,visible,loop,now;kwargs...)
    sec=(now-probe_start)÷1_000_000
    any_shell=any(v->get(v,"appearance","")=="ridged_shell", visible)
    if any_shell
        open(joinpath(output,"sightings.jsonl"),"a") do io
            println(io,JSON3.write((;sec,visible,current=map["current"]===nothing ? nothing : map["current"].key)))
        end
    end
    if sec in (0,6494,6825,7018,7064,7195,7388,7516,8410) || (any_shell && !d_seen[])
        serialize(joinpath(output,"d-$sec.jls"),(;map,visible,loop,now,kwargs=NamedTuple(kwargs)))
        println("Captured ",sec," shell=",any_shell)
        flush(stdout)
    end
    d_seen[] |= any_shell
end
load_life_probe(("food_targets=acquisition_targets!(mb_maps[a],food_targets,loops[a][\"food\"],now;" =>
    """if a=="npc_d" && now>=Main.probe_start
        Main.capture(mb_maps[a],food_targets,loops[a]["food"],now;home=home,
            anxiety=food_anxiety(get(mb_maps[a],"food_security",nothing)),committed_ref=committed,
            body=w.bodies[a],gut=guts===nothing ? nothing : guts[a],
            own_stock=foods===nothing ? nothing : shared_stores ? foods.shared : foods.personal[a],
            held=foods===nothing ? () : foods.inventory[a],fishing_available=!tool_blocked)
    end""",))
include(joinpath(pwd(),"experiments/island_lw/life_berries.jl"))
function replay()
    joined=deserialize(joinpath(base_dir,"joined-435.jls"))
    input=JSON3.read(read(joinpath(base_dir,"input.json"),String))
    @assert joined.scene_sha==bytes2hex(open(sha256,joinpath(base_dir,"input.json")))
    println("Replay 436-443: original human 4 + deer; passive recording only. ", VERSION)
    flush(stdout)
    for day in 436:443
        function record(stage,us)
            println(day," ",stage," ",us÷1_000_000-(day-1)*DAY)
            flush(stdout)
        end
        started=time()
        next=LW.island_life_continue!(joined,input;ecology=Deer,progress=record)
        joined=merge(next,(scene_sha=joined.scene_sha,))
        prior=JSON3.read(read(joinpath(base_dir,"day-$day.json"),String))
        for a in LW.IDS
            @assert Tuple(prior.people[a].end_position)==joined.state[:w].positions[a] (day,a,prior.people[a].end_position,joined.state[:w].positions[a])
            @assert prior.people[a].body.energy==LW.body_energy(joined.state[:w].bodies[a])
        end
        println(day," validated positions and energy in ",time()-started,"s")
        flush(stdout)
        if day==442
            serialize(joinpath(output,"joined-442.jls"),joined)
        end
    end
    old=deserialize(joinpath(base_dir,"joined-444.jls"))
    compare=filter(e->e["us"]<9*DAY*1_000_000,old.state[:events])
    @assert isequal(compare,joined.state[:events])
    @assert isequal(old.state[:daily][9]["physical"],joined.state[:daily][9]["physical"])
    @assert isequal(old.state[:daily][9]["home_activity"],joined.state[:daily][9]["home_activity"])
    @assert d_seen[]
    life_write(joinpath(output,"completed.json"),(;events=length(compare),day=443,physical=true,home=true))
end
replay()
