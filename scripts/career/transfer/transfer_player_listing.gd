class_name TransferPlayerListing
extends RefCounted

## Single authoritative player record for the Transfer Market, Contracts, Negotiations,
## and Squad Management. Wraps the project's canonical PlayerData resource directly
## (zero competing player attribute schemas).

enum Availability {
	AVAILABLE,
	LISTED,
	NOT_FOR_SALE,
	UNAVAILABLE
}

enum SquadRole {
	KEY_PLAYER,
	IMPORTANT_PLAYER,
	REGULAR_STARTER,
	ROTATION,
	BACKUP,
	YOUTH_PROSPECT
}

var player_id: String = ""
var club_id: String = ""
var player_data: PlayerData = null
var market_value: int = 1000
var transfer_listed: bool = false
var availability: int = Availability.AVAILABLE
var squad_role: int = SquadRole.ROTATION
var is_youth: bool = false
var is_career_pro: bool = false
var is_available: bool = true
var shirt_number: int = 10


static func get_role_name(role_id: int) -> String:
	match role_id:
		SquadRole.KEY_PLAYER: return "KEY_PLAYER"
		SquadRole.IMPORTANT_PLAYER: return "IMPORTANT_PLAYER"
		SquadRole.REGULAR_STARTER: return "REGULAR_STARTER"
		SquadRole.ROTATION: return "ROTATION"
		SquadRole.BACKUP: return "BACKUP"
		SquadRole.YOUTH_PROSPECT: return "YOUTH_PROSPECT"
		_: return "ROTATION"


static func get_role_label(role_id: int) -> String:
	match role_id:
		SquadRole.KEY_PLAYER: return "Key Player"
		SquadRole.IMPORTANT_PLAYER: return "Important Player"
		SquadRole.REGULAR_STARTER: return "Regular Starter"
		SquadRole.ROTATION: return "Rotation"
		SquadRole.BACKUP: return "Backup"
		SquadRole.YOUTH_PROSPECT: return "Youth Prospect"
		_: return "Rotation"


static func parse_role_name(role_str: String) -> int:
	match role_str.strip_edges().to_upper():
		"KEY_PLAYER", "KEY PLAYER", "CLUB STAR", "KEY STARTER":
			return SquadRole.KEY_PLAYER
		"IMPORTANT_PLAYER", "IMPORTANT PLAYER":
			return SquadRole.IMPORTANT_PLAYER
		"REGULAR_STARTER", "REGULAR STARTER", "FIRST TEAM REGULAR":
			return SquadRole.REGULAR_STARTER
		"ROTATION":
			return SquadRole.ROTATION
		"BACKUP":
			return SquadRole.BACKUP
		"YOUTH_PROSPECT", "YOUTH PROSPECT":
			return SquadRole.YOUTH_PROSPECT
		_:
			return SquadRole.ROTATION


static func get_availability_label(avail_id: int) -> String:
	match avail_id:
		Availability.AVAILABLE: return "Available"
		Availability.LISTED: return "Transfer Listed"
		Availability.NOT_FOR_SALE: return "Not For Sale"
		Availability.UNAVAILABLE: return "Unavailable"
		_: return "Available"


static func get_position_group(pos: String) -> String:
	match pos:
		"GK":
			return "GK"
		"CB", "LB", "RB":
			return "DEF"
		"CDM", "CM", "CAM":
			return "MID"
		_:
			return "FWD"


static func compute_market_value(pd: PlayerData) -> int:
	if pd == null:
		return 1000
	var ovr: int = pd.calculate_overall()
	var pot: int = clampi(pd.potential, ovr, 99)
	var age: int = clampi(pd.age, 15, 40)

	# Smooth deterministic curve aligned with Tier 1-3 club budgets ($1.2k - $45k)
	var ovr_delta: float = maxf(0.0, float(ovr - 45))
	var base_val: float = 1100.0 + pow(ovr_delta, 1.85) * 42.0

	# Potential upside matters most for young players
	var upside: float = float(maxi(0, pot - ovr))
	var youth_weight: float = clampf(1.35 - float(maxi(0, age - 18)) * 0.08, 0.15, 1.35)
	var pot_bonus: float = upside * 145.0 * youth_weight

	# Age curve: peak value 20-26, gradual veteran discount after 28
	var age_mult: float = 1.0
	if age <= 20:
		age_mult = 1.06
	elif age <= 26:
		age_mult = 1.10
	elif age >= 29:
		age_mult = clampf(1.0 - float(age - 28) * 0.075, 0.35, 1.0)

	# Slight positional market demand modifier
	var pos_mult: float = 1.0
	if pd.position in ["ST", "LW", "RW", "CAM"]:
		pos_mult = 1.08
	elif pd.position == "GK":
		pos_mult = 0.92

	var raw_val: int = int(round((base_val + pot_bonus) * age_mult * pos_mult))
	return maxi(500, int(round(float(raw_val) / 50.0)) * 50)


static func compute_fair_weekly_wage(pd: PlayerData, role_id: int = SquadRole.ROTATION) -> int:
	if pd == null:
		return 120
	var ovr: int = pd.calculate_overall()
	var base: float = 85.0 + pow(maxf(0.0, float(ovr - 45)), 1.52) * 5.2
	var role_mult: float = 1.0
	match role_id:
		SquadRole.KEY_PLAYER: role_mult = 1.32
		SquadRole.IMPORTANT_PLAYER: role_mult = 1.18
		SquadRole.REGULAR_STARTER: role_mult = 1.05
		SquadRole.ROTATION: role_mult = 0.94
		SquadRole.BACKUP: role_mult = 0.84
		SquadRole.YOUTH_PROSPECT: role_mult = 0.72
	var wage: int = int(round((base * role_mult) / 10.0)) * 10
	return maxi(60, wage)


func get_overall() -> int:
	return player_data.calculate_overall() if player_data != null else 50


func get_age() -> int:
	return player_data.age if player_data != null else 18


func get_potential() -> int:
	return player_data.potential if player_data != null else 75


func get_position() -> String:
	return player_data.position if player_data != null else "CM"


func get_name() -> String:
	return player_data.player_name if player_data != null else "Unknown"


func refresh_market_value() -> void:
	market_value = compute_market_value(player_data)


func validate() -> Dictionary:
	if player_id.strip_edges().is_empty():
		return {"ok": false, "error": "Player listing has empty player_id."}
	if player_data == null:
		return {"ok": false, "error": "Player listing '%s' missing PlayerData." % player_id}
	if market_value < 0:
		return {"ok": false, "error": "Player listing '%s' has negative market_value." % player_id}
	return {"ok": true, "error": ""}


func to_dict() -> Dictionary:
	return {
		"player_id": player_id,
		"club_id": club_id,
		"market_value": market_value,
		"transfer_listed": transfer_listed,
		"availability": availability,
		"squad_role": squad_role,
		"is_youth": is_youth,
		"is_career_pro": is_career_pro,
		"is_available": is_available,
		"shirt_number": shirt_number,
		"player_data": {} if (is_career_pro or player_data == null) else player_data.to_dict()
	}


static func from_dict(data: Dictionary, career_pro_ref: PlayerData = null) -> TransferPlayerListing:
	var item := TransferPlayerListing.new()
	item.player_id = str(data.get("player_id", ""))
	item.club_id = str(data.get("club_id", ""))
	item.is_career_pro = bool(data.get("is_career_pro", false))
	item.transfer_listed = bool(data.get("transfer_listed", false))
	item.availability = clampi(int(data.get("availability", Availability.AVAILABLE)), Availability.AVAILABLE, Availability.UNAVAILABLE)
	item.squad_role = clampi(int(data.get("squad_role", SquadRole.ROTATION)), SquadRole.KEY_PLAYER, SquadRole.YOUTH_PROSPECT)
	item.is_youth = bool(data.get("is_youth", false))
	item.is_available = bool(data.get("is_available", true))
	item.shirt_number = maxi(1, int(data.get("shirt_number", 10)))

	if item.is_career_pro and career_pro_ref != null:
		item.player_data = career_pro_ref
	else:
		var pd_raw: Variant = data.get("player_data", {})
		if pd_raw is Dictionary and not (pd_raw as Dictionary).is_empty():
			item.player_data = PlayerData.from_dict(pd_raw as Dictionary)
		else:
			item.player_data = PlayerData.create_new("Squad Player", 20, "Indonesia", "CM", "Right")

	var saved_val: int = int(data.get("market_value", -1))
	item.market_value = saved_val if saved_val >= 0 else compute_market_value(item.player_data)
	return item
