# World capability, not an owner's recognition or a fishing preference.
# scene.fishing_rod_item_id selects one persistent portable object as the required
# tool. An unset requirement (nothing) preserves older rod-free scenes. The scene supplies the object;
# setup/restore never creates a replacement or changes its ownership.
# Recognition, fetching and returning remain separate decision/configured paths.
function fishing_tool_validate(items,required_rod=nothing)
    required_rod===nothing && return nothing
    check(item_integer(required_rod) && 1<=required_rod<=typemax(Int),"fishing_rod_item_id")
    check(items!==nothing && get(items,"items",nothing) isa AbstractDict,"fishing_rod_requires_items")
    rod=get(items["items"],required_rod,nothing)
    check(rod!==nothing,"fishing_rod_item_missing")
    check(rod["location"]!=ITEM_CONSUMED,"fishing_rod_item_consumed")
    nothing
end

function fishing_tool_available(items,actor,required_rod=nothing)
    required_rod===nothing && return true
    item_integer(required_rod) && 1<=required_rod<=typemax(Int) || return false
    items===nothing && return false
    rod=get(items["items"],required_rod,nothing)
    rod!==nothing && rod["location"]==ITEM_HELD && rod["owner"]==actor
end
