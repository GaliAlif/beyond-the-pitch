class_name ContractData
extends RefCounted

## Authoritative footballer contract model with strict validation, remaining-duration
## arithmetic, lifecycle states, and deterministic JSON serialization.

enum ContractStatus {
	ACTIVE,
	EXPIRING,
	EXPIRED,
	NEGOTIATING,
	TERMINATED
}

const WEEKS_PER_SEASON: int = 20
const EXPIRING_THRESHOLD_WEEKS: int = 12

var contract_id: String = ""
var player_id: String = ""
var club_id: String = ""
var start_season: int = 1
var start_week: int = 1
var expiration_season: int = 2
var expiration_week: int = 1
var duration_seasons: int = 1
var weekly_wage: int = 150
var squad_role: int = TransferPlayerListing.SquadRole.ROTATION
var release_clause: int = 0
var signing_bonus: int = 0
var status: int = ContractStatus.ACTIVE


static func get_status_name(status_id: int) -> String:
	match status_id:
		ContractStatus.ACTIVE: return "ACTIVE"
		ContractStatus.EXPIRING: return "EXPIRING"
		ContractStatus.EXPIRED: return "EXPIRED"
		ContractStatus.NEGOTIATING: return "NEGOTIATING"
		ContractStatus.TERMINATED: return "TERMINATED"
		_: return "ACTIVE"


static func to_absolute_week(season: int, week: int) -> int:
	return (maxi(1, season) - 1) * WEEKS_PER_SEASON + clampi(week, 1, WEEKS_PER_SEASON)


static func add_seasons_to_date(season: int, week: int, seasons_to_add: int) -> Vector2i:
	var s: int = maxi(1, season) + maxi(1, seasons_to_add)
	var w: int = clampi(week, 1, WEEKS_PER_SEASON)
	return Vector2i(s, w)


static func add_weeks_to_date(season: int, week: int, weeks_to_add: int) -> Vector2i:
	var total: int = to_absolute_week(season, week) + maxi(1, weeks_to_add)
	var zero_idx: int = total - 1
	var out_s: int = int(zero_idx / WEEKS_PER_SEASON) + 1
	var out_w: int = (zero_idx % WEEKS_PER_SEASON) + 1
	return Vector2i(out_s, out_w)


func get_start_abs_week() -> int:
	return to_absolute_week(start_season, start_week)


func get_expiration_abs_week() -> int:
	return to_absolute_week(expiration_season, expiration_week)


func get_remaining_weeks(current_season: int, current_week: int) -> int:
	if status == ContractStatus.TERMINATED:
		return 0
	return maxi(0, get_expiration_abs_week() - to_absolute_week(current_season, current_week))


func get_start_date_label() -> String:
	return "S%d W%d" % [start_season, start_week]


func get_expiration_date_label() -> String:
	return "S%d W%d" % [expiration_season, expiration_week]


func is_active_commitment() -> bool:
	return (
		status == ContractStatus.ACTIVE
		or status == ContractStatus.EXPIRING
		or status == ContractStatus.NEGOTIATING
	)


func validate() -> Dictionary:
	if contract_id.strip_edges().is_empty():
		return {"ok": false, "error": "Contract ID cannot be empty."}
	if player_id.strip_edges().is_empty():
		return {"ok": false, "error": "Contract player_id cannot be empty."}
	if club_id.strip_edges().is_empty():
		return {"ok": false, "error": "Contract club_id cannot be empty."}
	if weekly_wage < 0:
		return {"ok": false, "error": "Weekly wage cannot be negative."}
	if weekly_wage == 0 and is_active_commitment():
		return {"ok": false, "error": "Active contract weekly wage must be positive."}
	if release_clause < 0:
		return {"ok": false, "error": "Release clause cannot be negative."}
	if signing_bonus < 0:
		return {"ok": false, "error": "Signing bonus cannot be negative."}
	if duration_seasons < 1 or duration_seasons > 5:
		return {"ok": false, "error": "Contract duration must be between 1 and 5 seasons."}
	if start_season < 1 or start_week < 1 or start_week > WEEKS_PER_SEASON:
		return {"ok": false, "error": "Contract start date is invalid."}
	if expiration_season < 1 or expiration_week < 1 or expiration_week > WEEKS_PER_SEASON:
		return {"ok": false, "error": "Contract expiration date is invalid."}
	if get_expiration_abs_week() <= get_start_abs_week():
		return {"ok": false, "error": "Contract expiration date must be after start date."}
	return {"ok": true, "error": ""}


func to_dict() -> Dictionary:
	return {
		"contract_id": contract_id,
		"player_id": player_id,
		"club_id": club_id,
		"start_season": start_season,
		"start_week": start_week,
		"expiration_season": expiration_season,
		"expiration_week": expiration_week,
		"duration_seasons": duration_seasons,
		"weekly_wage": weekly_wage,
		"squad_role": squad_role,
		"release_clause": release_clause,
		"signing_bonus": signing_bonus,
		"status": status
	}


static func from_dict(data: Dictionary) -> ContractData:
	var c := ContractData.new()
	c.contract_id = str(data.get("contract_id", ""))
	c.player_id = str(data.get("player_id", ""))
	c.club_id = str(data.get("club_id", ""))
	c.start_season = maxi(1, int(data.get("start_season", 1)))
	c.start_week = clampi(int(data.get("start_week", 1)), 1, WEEKS_PER_SEASON)
	c.duration_seasons = clampi(int(data.get("duration_seasons", 1)), 1, 5)
	c.expiration_season = maxi(1, int(data.get("expiration_season", c.start_season + c.duration_seasons)))
	c.expiration_week = clampi(int(data.get("expiration_week", c.start_week)), 1, WEEKS_PER_SEASON)
	c.weekly_wage = maxi(0, int(data.get("weekly_wage", 150)))
	c.squad_role = clampi(int(data.get("squad_role", TransferPlayerListing.SquadRole.ROTATION)), TransferPlayerListing.SquadRole.KEY_PLAYER, TransferPlayerListing.SquadRole.YOUTH_PROSPECT)
	c.release_clause = maxi(0, int(data.get("release_clause", 0)))
	c.signing_bonus = maxi(0, int(data.get("signing_bonus", 0)))
	c.status = clampi(int(data.get("status", ContractStatus.ACTIVE)), ContractStatus.ACTIVE, ContractStatus.TERMINATED)
	return c
