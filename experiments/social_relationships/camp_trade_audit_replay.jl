# Read-only behavioral replay: instrument a copy of the run's frozen source.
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
path=joinpath(root,"lw/configured_paths/camp_trade_calls.jl")
# Explicit experiment variant; preserve baseline checkpoint hash and frozen run.
if length(ARGS)>3
    ARGS[4] in ("recipient-material","observed-work") || error("unknown variant")
    cp(joinpath(@__DIR__,"../../src/lw/configured_paths/camp_trade_calls.jl"),path;force=true)
    if ARGS[4]=="observed-work"
        for file in ("lw/decision/item_social.jl","lw/configured_paths/camp_future_products.jl","lw/configured_paths/trade_work_wait.jl","lw/configured_paths/camp_trade_processing.jl","lw/simulation/day.jl","lw/perception/social_sight.jl","lw/decision/peer_work_wait.jl","lw/decision/incidental_items.jl","lw/configured_paths/trade_opportunity.jl")
            cp(joinpath(@__DIR__,"../../src",file),joinpath(root,file);force=true)
        end
        input["scene"]["observed_processing_wait"]=true
        write(joinpath(out,"input.json"),JSON3.write(input))
    end
end
code=replace(read(path,String),"\r\n"=>"\n")
code=replace(code,"push!(event[\"heard\"],peer)"=>"push!(CAMP_AUDIT,D(\"stage\"=>\"heard\",\"us\"=>now,\"caller\"=>caller,\"peer\"=>peer,\"kind\"=>event[\"kind\"],\"direction\"=>get(event,\"direction\",\"buy\"),\"sleeping\"=>sleeping(peer),\"busy\"=>busy(peer),\"caller_busy\"=>busy(caller),\"caller_sleeping\"=>sleeping(caller),\"stock\"=>copy(foods.personal[peer]),\"held\"=>copy(foods.inventory[peer])));\n            push!(event[\"heard\"],peer)")
# Capture inputs only when the existing listener actually considers a request.
needle="interest=configured_camp_trade_interest(event,states[peer]"
code=replace(code,needle=>"push!(CAMP_AUDIT,D(\"us\"=>now,\"caller\"=>caller,\"peer\"=>peer,\"kind\"=>event[\"kind\"],\"offered\"=>copy(event[\"offered\"]),\"stock\"=>copy(foods.personal[peer]),\"processing_inputs\"=>get(event,\"processing_inputs\",nothing),\"open_terms\"=>open_terms,\"processing_requests\"=>processing_requests));\n            "*needle)
code=replace(code,"if interest===nothing\n"=>"CAMP_AUDIT[end][\"interest\"]=interest\n            if interest===nothing\n")
# Frozen source may have CRLF: normalize first, then retry outcome insertion.
code=replace(code,"\r\n"=>"\n")
occursin("CAMP_AUDIT[end]",code) || (code=replace(code,"if interest===nothing\n"=>"CAMP_AUDIT[end][\"interest\"]=interest\n            if interest===nothing\n"))
code="const CAMP_AUDIT=Any[]\n"*code
write(path,code)
surplus_path=joinpath(root,"lw/configured_paths/camp_surplus_local.jl")
surplus=replace(read(surplus_path,String),"\r\n"=>"\n")
surplus=replace(surplus,"weight>0 || return nothing"=>"push!(CAMP_AUDIT,D(\"stage\"=>\"sell_weight\",\"us\"=>now,\"seller\"=>seller,\"buyer\"=>buyer,\"kind\"=>kind,\"weight\"=>weight,\"stock\"=>copy(stock)));\n    weight>0 || return nothing")
surplus=replace(surplus,"gradient[\"total\"]>0 || return nothing"=>"push!(CAMP_AUDIT,D(\"stage\"=>\"sell_gradient\",\"us\"=>now,\"seller\"=>seller,\"buyer\"=>buyer,\"gradient\"=>copy(gradient)));\n    gradient[\"total\"]>0 || return nothing")
write(surplus_path,surplus)
include(joinpath(out,"source/integrations/lightweight_julia/native.jl"))
saved=checkpoint_load(joinpath(base,"checkpoints/day-"*lpad(string(day-1),3,'0')*".jls"),replay_identity,old,day)
live_identity=deepcopy(input);delete!(live_identity["config"],"days")
serialize(joinpath(out,"resume.jls"),merge(saved,(code=checkpoint_code_hash(),identity=live_identity)))
timing=@timed native_main([joinpath(out,"run"),"--spec",joinpath(out,"input.json"),"--resume-from",joinpath(out,"resume.jls")])
write(joinpath(out,"audit.json"),JSON3.write(CAMP_AUDIT))
write(joinpath(out,"completed.json"),JSON3.write((day=day,seconds=timing.time,bytes=timing.bytes)))
