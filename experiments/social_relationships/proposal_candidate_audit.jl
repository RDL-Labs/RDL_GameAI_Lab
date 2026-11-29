# Diagnostic only: replay frozen code, without changing decisions or RNG calls.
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
path=joinpath(root,"lw/decision/item_social.jl")
code=replace(read(path,String),"\r\n"=>"\n")
header="""
const PROPOSAL_AUDIT=Any[]
function proposal_audit!(state,now,stage;kwargs...)
    state["actor"]=="npc_d" || return
    meeting=get(get(state,"camp_trade",D()),"meeting",nothing)
    meeting===nothing && return
    row=D("us"=>now,"stage"=>stage,"meeting"=>deepcopy(meeting)); for (k,v) in kwargs;row[string(k)]=deepcopy(v);end;push!(PROPOSAL_AUDIT,row)
end
"""
needle="mind[\"next_us\"]=now+64_000_000"
code=replace(code,needle=>"proposal_audit!(state,now,\"evaluation\";stock,view,requested_food,trial_active=mind[\"offer\"].trial!==nothing)\n    "*needle)
start=findfirst("    function candidate(",code).start
stop=findnext("    if response\n",code,start).start
part=code[start:prevind(code,stop)]
lines=split(part,'\n')
for i in eachindex(lines)
    occursin(r"\breturn\b",lines[i]) || continue
    label=strip(lines[i])
    trace="proposal_audit!(state,now,\"candidate_rejected\";rule="*repr(label)*",other,give,want,gf,wf); return"
    lines[i]=replace(lines[i],r"\breturn\b"=>"begin "*trace*" end")
end
code=code[1:prevind(code,start)]*join(lines,'\n')*code[stop:end]
code=replace(code,"isempty(candidates) && return nothing"=>"isempty(candidates) && begin proposal_audit!(state,now,\"empty_candidates\"); return nothing end")
write(path,header*code)
include(joinpath(out,"source/integrations/lightweight_julia/native.jl"))
checkpoint=joinpath(base,"checkpoints/day-"*lpad(string(day-1),3,'0')*".jls")
saved=checkpoint_load(checkpoint,replay_identity,old,day)
serialize(joinpath(out,"resume.jls"),merge(saved,(code=checkpoint_code_hash(),)))
timing=@timed native_main([joinpath(out,"run"),"--spec",joinpath(out,"input.json"),"--resume-from",joinpath(out,"resume.jls")])
write(joinpath(out,"audit.json"),JSON3.write(PROPOSAL_AUDIT))
write(joinpath(out,"completed.json"),JSON3.write((day,seconds=timing.time,checkpoint_sha256=bytes2hex(sha256(read(checkpoint))),state_changes="none")))


