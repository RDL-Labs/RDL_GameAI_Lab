# 暫定固定。局所試験からだけ明示include。既定OFF、通常の移動・交渉には介入しない。
# 既存の既知名簿と、確認が必要な場面を教材として渡す。試験ログにidentifyとbinsを残す。
# 注視時刻の指定は旧対照。自主注視の局所試験では粗視から始め、下の用事を使う。
# 既知の外見教材は将来、実際に出会って覚えた特徴に置き換える。
const PEER_TRACKING_PROBE = (bearing_margin=30., range_speed=3.)
configured_peer_tracking_rho(identify) = identify ? "fine" : "coarse"

function configured_peer_tracking_memory(observer, roster)
    taught = configured_peer_identity_memory(observer, roster)
    # Keys are personal labels in this fixture; not world IDs. Names are unique here.
    Dict{String,NTuple{5,Float64}}(taught["names"][key] => Tuple(features)
                                  for (key, features) in taught["features"])
end

# 暫定固定。局所でのみ、渡す品の相手と取り違え損失をひとつの用事として与える。
# 注視費は表情の確認費を解像度1段あたりの仮値として借りる。相手の現在位置や
# 注視時刻・注視先は与えない。結果は peer_attention_result.json。通常LWでは無効。
# 将来は本人が交渉中の相手、失敗時の損失見込み、現在の余裕から与える。
const PEER_CONTACT_PROBE = (target="ハル", loss=1., cost=FACIAL_COMMUNICATION_REPAIR_RULES.inspection_cost)
function configured_peer_contact(memory; target=PEER_CONTACT_PROBE.target,
                                 loss=PEER_CONTACT_PROBE.loss, cost=PEER_CONTACT_PROBE.cost)
    PeerFocus(memory,target;loss,cost)
end

# 暫定固定。表情を確かめる用事の強さと注視費は人物確認と同じ尺度で仮置き。
# 無効時は追加の注視なし。通常LWでは読み込まない。局所試験でのみ既存の9種類を
# 近くで実演する。将来は日々の会話から用事と見本を得る。記録はpeer_face_result.json。
const PEER_FACE_PROBE = (levels=(0.,.5,1.),loss=PEER_CONTACT_PROBE.loss,cost=PEER_CONTACT_PROBE.cost)
function configured_peer_face_task(rho;active=true)
    initial = rho === :coarse ? 1 : rho === :medium ? 2 : rho === :fine ? 3 :
              throw(ArgumentError("unknown peer attention level"))
    (;levels=PEER_FACE_PROBE.levels,initial,loss=active ? PEER_FACE_PROBE.loss : 0.,
      cost=PEER_FACE_PROBE.cost)
end
