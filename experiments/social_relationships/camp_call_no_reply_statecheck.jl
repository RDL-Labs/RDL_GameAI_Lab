# Verify the only non-byte-identical checkpoint field without replaying actions.
using JSON3, Serialization, SHA
base=abspath(ARGS[1]);replay=abspath(ARGS[2])
include(joinpath(base,"source/integrations/lightweight_julia/native.jl"))
function state_hash(value)
    buffer=IOBuffer();serialize(buffer,value);bytes2hex(sha256(take!(buffer)))
end
rows=Any[]
for day in 1:10
    file="day-"*lpad(day,3,'0')*".jls"
    original=deserialize(joinpath(base,"checkpoints",file));copy_state=deserialize(joinpath(replay,"checkpoints",file))
    mismatches=sort([string(k) for k in keys(original.state) if state_hash(original.state[k])!=state_hash(copy_state.state[k])])
    @assert all(==("food"),mismatches)
    original_food=original.state[:food];replay_food=copy_state.state[:food]
    @assert isequal(original_food,replay_food)
    original_other=copy(original.state);delete!(original_other,:food)
    replay_other=copy(copy_state.state);delete!(replay_other,:food)
    original_other_hash=state_hash(original_other);replay_other_hash=state_hash(replay_other)
    @assert original_other_hash==replay_other_hash
    println("day=",day," food values equal; remaining state graph bytes equal")
    push!(rows,(day=day,food_equal=true,food_type=string(typeof(first(original_food))),
        original_other_hash,replay_other_hash,nonfood_serialized_equal=true,
        other_field_count=length(original_other),food_sites=length(original_food)))
end
write(joinpath(replay,"food_state_verification.json"),JSON3.write(rows))
