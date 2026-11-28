using JSON3, Serialization, SHA
base=abspath(ARGS[1]);out=abspath(ARGS[2]);day=parse(Int,ARGS[3])
ispath(out) && error("fresh output required")
mkpath(out);cp(joinpath(base,"source"),joinpath(out,"source"))
input=JSON3.read(read(joinpath(base,"input.json"),String),Dict{String,Any})
input["config"]["days"]=day
write(joinpath(out,"input.json"),JSON3.write(input))
replay_identity=deepcopy(input);delete!(replay_identity["config"],"days")
root=joinpath(out,"source/src")
files=sort([joinpath(d,f) for(d,_,fs)in walkdir(root) for f in fs if endswith(f,".jl")])
old=bytes2hex(sha256(join([relpath(f,root)*":"*bytes2hex(sha256(read(f))) for f in files],"\n")))
for path in ("lw/simulation/day.jl","lw/configured_paths/trade_work_wait.jl")
    cp(joinpath(@__DIR__,"../../src",path),joinpath(root,path);force=true)
end
include(joinpath(out,"source/integrations/lightweight_julia/native.jl"))
saved=checkpoint_load(joinpath(base,"checkpoints/day-"*lpad(string(day-1),3,'0')*".jls"),replay_identity,old,day)
serialize(joinpath(out,"resume.jls"),merge(saved,(code=checkpoint_code_hash(),)))
timing=@timed native_main([joinpath(out,"run"),"--spec",joinpath(out,"input.json"),"--resume-from",joinpath(out,"resume.jls")])
write(joinpath(out,"completed.json"),JSON3.write((day=day,seconds=timing.time,bytes=timing.bytes)))

