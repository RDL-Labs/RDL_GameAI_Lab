# 暫定固定: scene.camp_trade_surplus=false。通常LWでは明示ON時のみ接続。
# 自己の保存見込みと交換条件の仮説を合成し、通常の買い/売り/見送り選択へ渡す。
# 一斉通知/先着買い手は会話アダプタ。将来は注意・参加費用・MB選択へ。
# 全在庫は公開しない。未経験の対価は既存の1個単位による希望条件の仮説。
# 相手の所持・受諾の証拠ではない。将来は経験からの条件探索へ広げる。
include("../decision/sale_outlook.jl")
configured_surplus_candidates(map,body,gut,stock;state=nothing,relation=nothing,kitchen=nothing,items=nothing)=
    sale_offer_candidates(map,body,gut,stock;state,relation,kitchen,items,quantity=CAMP_TRADE_CALL_RULES.offered_quantity)
function configured_surplus_reply!(seller,buyer,row,states,maps,world,foods,now;gut=nothing,announced=false,call_event=nothing)
    # Local delivery assumes both awake, available and in audible camp range.
    # It consults each owner's own state only; buyer sees the announced row.
    seller==buyer && return nothing
    seller_channel=configured_camp_trade_state!(states[seller])
    (seller_channel["meeting"]!==nothing || (!announced && seller_channel["outgoing"]!==nothing)) && return nothing
    configured_camp_trade_state!(states[buyer])["meeting"]!==nothing && return nothing
    kind=row["kind"]
    foods.personal[seller][kind]>=row["quantity"] || return nothing
    kind in trade_request_recall(maps[buyer]) || return nothing
    body=world.bodies[buyer];stock=foods.personal[buyer]
    weight=food_trade_weight(body,gut,kind;map=maps[buyer])
    weight>0 || return nothing
    after=copy(stock);after[kind]+=row["quantity"]
    valuation=trade_valuation_context(body,gut,get(maps[buyer],"food_security",nothing),D(),nothing)
    gradient=trade_compound_gradient(stock,after,weight*(log1p(after[kind])-log1p(stock[kind])),valuation)
    gradient["total"]>0 || return nothing
    configured_trade_opportunity_cancel!(states[buyer],now)
    configured_camp_trade_state!(states[buyer])["outgoing"]=nothing
    # Buyer proposes terms through the existing private-stock negotiation.
    expiry=now+CAMP_TRADE_CALL_RULES.lifetime_us
    call_event===nothing && (call_event="camp-sell:$seller:$now")
    configured_camp_trade_state!(states[buyer])["meeting"]=D("peer"=>seller,"initiator"=>true,"kind"=>kind,
        "announced"=>Dict(kind=>row["quantity"]),"expires_us"=>expiry,"created_us"=>now,"evaluated"=>false,"call_event"=>call_event,"call_owner"=>seller)
    configured_camp_trade_state!(states[seller])["meeting"]=D("peer"=>buyer,"initiator"=>false,"kind"=>nothing,
        "announced"=>Dict{Int,Int}(),"expires_us"=>expiry,"created_us"=>now,"evaluated"=>false,"call_event"=>call_event,"call_owner"=>seller)
    !announced && configured_camp_trade_record!(states[seller],"sell_call",now;kind,quantity=row["quantity"],gradient=row["gradient"])
    configured_camp_trade_record!(states[buyer],"sell_reply",now;peer=seller,kind,gradient)
    gradient
end
