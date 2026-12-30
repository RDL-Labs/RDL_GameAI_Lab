# 暫定固定。局所試験からだけ明示include。既定OFF、通常の移動・交渉には介入しない。
# 既存の既知名簿と、確認が必要な場面を教材として渡す。試験ログにidentifyとbinsを残す。
# 将来は実際に出会って覚えた特徴と、取引等で確認する見込みからの注視に置き換える。
const PEER_TRACKING_PROBE = (bearing_margin=30., range_speed=3.)
configured_peer_tracking_rho(identify) = identify ? "fine" : "coarse"

function configured_peer_tracking_memory(observer, roster)
    taught = configured_peer_identity_memory(observer, roster)
    # Keys are personal labels in this fixture; not world IDs. Names are unique here.
    Dict{String,NTuple{5,Float64}}(taught["names"][key] => Tuple(features)
                                  for (key, features) in taught["features"])
end
