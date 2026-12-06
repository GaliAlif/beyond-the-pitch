class_name TransferOfferData
extends RefCounted

## Authoritative permanent transfer offer & negotiation history record.

enum OfferStatus {
	PENDING,
	ACCEPTED,
	REJECTED,
	COUNTER_OFFER,
	WITHDRAWN,
	COMPLETED
}

var transfer_id: String = ""
var buying_club_id: String = ""
var selling_club_id: String = ""
var player_id: String = ""
var initial_offer: int = 0
var negotiated_fee: int = 0
var counter_fee: int = 0
var status: int = OfferStatus.PENDING
var round_count: int = 0
var created_season: int = 1
var created_week: int = 1
var last_response_reason: String = ""
var negotiation_history: Array[Dictionary] = []
var proposed_contract: Dictionary = {}
var completion_tx_id: String = ""


static func get_status_name(status_id: int) -> String:
	match status_id:
		OfferStatus.PENDING: return "PENDING"
		OfferStatus.ACCEPTED: return "ACCEPTED"
		OfferStatus.REJECTED: return "REJECTED"
		OfferStatus.COUNTER_OFFER: return "COUNTER_OFFER"
		OfferStatus.WITHDRAWN: return "WITHDRAWN"
		OfferStatus.COMPLETED: return "COMPLETED"
		_: return "PENDING"


func add_history_entry(actor: String, action: String, amount: int, note: String, season: int, week: int) -> void:
	negotiation_history.append({
		"round": round_count,
		"actor": actor,
		"action": action,
		"amount": amount,
		"note": note,
		"date": "S%d W%d" % [season, week]
	})


func is_open() -> bool:
	return (
		status == OfferStatus.PENDING
		or status == OfferStatus.COUNTER_OFFER
		or status == OfferStatus.ACCEPTED
	)


func validate() -> Dictionary:
	if transfer_id.strip_edges().is_empty():
		return {"ok": false, "error": "Transfer ID cannot be empty."}
	if buying_club_id.strip_edges().is_empty() or selling_club_id.strip_edges().is_empty():
		return {"ok": false, "error": "Buying and selling clubs must be specified."}
	if buying_club_id == selling_club_id:
		return {"ok": false, "error": "Buying club cannot equal selling club."}
	if player_id.strip_edges().is_empty():
		return {"ok": false, "error": "Transfer offer must target a valid player_id."}
	if initial_offer <= 0 or negotiated_fee < 0:
		return {"ok": false, "error": "Transfer fee must be positive."}
	return {"ok": true, "error": ""}


func to_dict() -> Dictionary:
	return {
		"transfer_id": transfer_id,
		"buying_club_id": buying_club_id,
		"selling_club_id": selling_club_id,
		"player_id": player_id,
		"initial_offer": initial_offer,
		"negotiated_fee": negotiated_fee,
		"counter_fee": counter_fee,
		"status": status,
		"round_count": round_count,
		"created_season": created_season,
		"created_week": created_week,
		"last_response_reason": last_response_reason,
		"negotiation_history": negotiation_history.duplicate(true),
		"proposed_contract": proposed_contract.duplicate(true),
		"completion_tx_id": completion_tx_id
	}


static func from_dict(data: Dictionary) -> TransferOfferData:
	var o := TransferOfferData.new()
	o.transfer_id = str(data.get("transfer_id", ""))
	o.buying_club_id = str(data.get("buying_club_id", ""))
	o.selling_club_id = str(data.get("selling_club_id", ""))
	o.player_id = str(data.get("player_id", ""))
	o.initial_offer = maxi(0, int(data.get("initial_offer", 0)))
	o.negotiated_fee = maxi(0, int(data.get("negotiated_fee", o.initial_offer)))
	o.counter_fee = maxi(0, int(data.get("counter_fee", 0)))
	o.status = clampi(int(data.get("status", OfferStatus.PENDING)), OfferStatus.PENDING, OfferStatus.COMPLETED)
	o.round_count = maxi(0, int(data.get("round_count", 0)))
	o.created_season = maxi(1, int(data.get("created_season", 1)))
	o.created_week = clampi(int(data.get("created_week", 1)), 1, ContractData.WEEKS_PER_SEASON)
	o.last_response_reason = str(data.get("last_response_reason", ""))
	o.completion_tx_id = str(data.get("completion_tx_id", ""))

	var hist_raw: Variant = data.get("negotiation_history", [])
	if hist_raw is Array:
		for h in hist_raw:
			if h is Dictionary:
				o.negotiation_history.append((h as Dictionary).duplicate(true))

	var pc_raw: Variant = data.get("proposed_contract", {})
	if pc_raw is Dictionary:
		o.proposed_contract = (pc_raw as Dictionary).duplicate(true)

	return o
