class_name TransferMarketRepository
extends RefCounted

## Single authoritative deterministic database for clubs, players (wrapping PlayerData),
## contracts, active transfer offers, transfer/contract histories, and idempotent financial
## transaction IDs. Never regenerates random players on market open; persists cleanly
## inside SaveManager's SAVE_VERSION = 1 "club_management" block.

const CAREER_PRO_ID: String = "career_pro_01"

const SQUAD_TEMPLATE: Array[Dictionary] = [
	{"slot": "gk1", "pos": "GK", "role": TransferPlayerListing.SquadRole.IMPORTANT_PLAYER, "shirt": 1, "youth": false},
	{"slot": "rb1", "pos": "RB", "role": TransferPlayerListing.SquadRole.REGULAR_STARTER, "shirt": 2, "youth": false},
	{"slot": "lb1", "pos": "LB", "role": TransferPlayerListing.SquadRole.REGULAR_STARTER, "shirt": 3, "youth": false},
	{"slot": "cb1", "pos": "CB", "role": TransferPlayerListing.SquadRole.KEY_PLAYER, "shirt": 4, "youth": false},
	{"slot": "cb2", "pos": "CB", "role": TransferPlayerListing.SquadRole.REGULAR_STARTER, "shirt": 5, "youth": false},
	{"slot": "cdm1", "pos": "CDM", "role": TransferPlayerListing.SquadRole.IMPORTANT_PLAYER, "shirt": 6, "youth": false},
	{"slot": "rw1", "pos": "RW", "role": TransferPlayerListing.SquadRole.REGULAR_STARTER, "shirt": 7, "youth": false},
	{"slot": "cm1", "pos": "CM", "role": TransferPlayerListing.SquadRole.KEY_PLAYER, "shirt": 8, "youth": false},
	{"slot": "st1", "pos": "ST", "role": TransferPlayerListing.SquadRole.KEY_PLAYER, "shirt": 9, "youth": false},
	{"slot": "cam1", "pos": "CAM", "role": TransferPlayerListing.SquadRole.IMPORTANT_PLAYER, "shirt": 10, "youth": false},
	{"slot": "lw1", "pos": "LW", "role": TransferPlayerListing.SquadRole.REGULAR_STARTER, "shirt": 11, "youth": false},
	{"slot": "gk2", "pos": "GK", "role": TransferPlayerListing.SquadRole.BACKUP, "shirt": 12, "youth": false},
	{"slot": "cb3", "pos": "CB", "role": TransferPlayerListing.SquadRole.ROTATION, "shirt": 14, "youth": false},
	{"slot": "cm2", "pos": "CM", "role": TransferPlayerListing.SquadRole.ROTATION, "shirt": 16, "youth": false},
	{"slot": "lw2", "pos": "LW", "role": TransferPlayerListing.SquadRole.YOUTH_PROSPECT, "shirt": 19, "youth": true},
	{"slot": "st2", "pos": "ST", "role": TransferPlayerListing.SquadRole.YOUTH_PROSPECT, "shirt": 21, "youth": true}
]

const FIRST_NAMES_BY_COUNTRY: Dictionary = {
	"Indonesia": ["Hendra", "Rama", "Bayu", "Bagas", "Dedi", "Ilham", "Fajar", "Rizky", "Naufal", "Andi", "Satria", "Yoga", "Teguh", "Reza", "Galih", "Eko", "Arif", "Dimas", "Wahyu", "Taufik"],
	"Malaysia": ["Aiman", "Syafiq", "Hakim", "Danish", "Faizal", "Irfan", "Zaki", "Farhan", "Amir", "Hafiz", "Nizam", "Khairul", "Rizal", "Azim", "Syahmi", "Luqman"],
	"Thailand": ["Chanathip", "Supachok", "Teerasil", "Sarach", "Theerathon", "Peeradol", "Kritsada", "Ekanit", "Suphanat", "Nattapol", "Pansa", "Worachit", "Sasalak", "Bordin", "Weerathep", "Adisak"],
	"Japan": ["Haruto", "Ren", "Sota", "Yuto", "Riku", "Kaito", "Daiki", "Takumi", "Kenji", "Shota", "Yuki", "Tsubasa", "Kenta", "Naoki", "Ryota", "Sora"]
}

const LAST_NAMES_BY_COUNTRY: Dictionary = {
	"Indonesia": ["Gunawan", "Wijaya", "Santoso", "Pratama", "Setiawan", "Saputra", "Nugroho", "Mahendra", "Hidayat", "Kurniawan", "Ramadhan", "Permana", "Wibowo", "Maulana", "Prakoso", "Prasetyo"],
	"Malaysia": ["Razak", "Hassan", "Ismail", "Rashid", "Aziz", "Rahman", "Zainal", "Yusof", "Halim", "Mansor", "Kamal", "Salleh", "Bakar", "Hamid", "Karim", "Latif"],
	"Thailand": ["Songkrasin", "Sarachat", "Dangda", "Yooyen", "Bunmathan", "Chamratsamee", "Kaman", "Panya", "Mueanta", "Hemviboon", "Kanitsribampen", "Haiprakhon", "Phala", "Pomphan", "Kraisorn", "Thongsong"],
	"Japan": ["Sato", "Suzuki", "Takahashi", "Tanaka", "Watanabe", "Ito", "Yamamoto", "Nakamura", "Kobayashi", "Kato", "Yoshida", "Yamada", "Sasaki", "Yamaguchi", "Matsumoto", "Inoue"]
}

var is_initialized: bool = false
var version_counter: int = 0
var next_contract_seq: int = 1
var next_offer_seq: int = 1
var next_tx_seq: int = 1

var clubs_by_id: Dictionary = {}              # club_id -> Dictionary (identity, rating, tier, reputation, transfer_budget, wage_budget, financial_health)
var players_by_id: Dictionary = {}            # player_id -> TransferPlayerListing
var contracts_by_id: Dictionary = {}          # contract_id -> ContractData
var active_contract_by_player: Dictionary = {}# player_id -> contract_id
var offers_by_id: Dictionary = {}             # transfer_id -> TransferOfferData
var transfer_history: Array[Dictionary] = []
var contract_history: Array[Dictionary] = []
var processed_tx_ids: Dictionary = {}         # tx_id -> Dictionary (timestamp/meta for idempotency)


func mark_dirty() -> void:
	version_counter += 1


func clear() -> void:
	is_initialized = false
	version_counter += 1
	next_contract_seq = 1
	next_offer_seq = 1
	next_tx_seq = 1
	clubs_by_id.clear()
	players_by_id.clear()
	contracts_by_id.clear()
	active_contract_by_player.clear()
	offers_by_id.clear()
	transfer_history.clear()
	contract_history.clear()
	processed_tx_ids.clear()


func allocate_contract_id() -> String:
	var cid: String = "ctr_%04d" % next_contract_seq
	next_contract_seq += 1
	return cid


func allocate_offer_id() -> String:
	var oid: String = "trf_%04d" % next_offer_seq
	next_offer_seq += 1
	return oid


func allocate_tx_id(prefix: String = "tx") -> String:
	var tid: String = "%s_%05d" % [prefix, next_tx_seq]
	next_tx_seq += 1
	return tid


func initialize_deterministic(clubs_list: Array[Dictionary], career_pro: PlayerData, current_season: int = 1, current_week: int = 1) -> void:
	clear()

	var source_clubs: Array[Dictionary] = clubs_list
	if source_clubs.is_empty():
		source_clubs = [{
			"id": "garuda_youth_fc", "name": "Garuda Youth FC", "short_name": "GYF",
			"league": "Nusantara Youth League", "country": "Indonesia", "tier": 1,
			"rating": 58, "weekly_wage": 150, "is_starter": true
		}]

	var pro_club_id: String = career_pro.current_club_id if career_pro != null else str(source_clubs[0].get("id", "garuda_youth_fc"))
	var pro_pos: String = career_pro.position if career_pro != null else "ST"

	for c_idx in range(source_clubs.size()):
		var raw_club: Dictionary = source_clubs[c_idx]
		var cid: String = str(raw_club.get("id", "club_%d" % c_idx))
		var tier: int = clampi(int(raw_club.get("tier", 1)), 1, 3)
		var rating: int = clampi(int(raw_club.get("rating", 60)), 45, 90)
		var country: String = str(raw_club.get("country", "Indonesia"))
		var rep: int = clampi(25 + (tier - 1) * 22 + (rating - 55) * 2, 20, 95)

		var transfer_budget: int = _default_transfer_budget(tier, rating)
		var wage_budget: int = _default_wage_budget(tier, rating)
		var fin_health: float = clampf(0.45 + float(tier) * 0.16 + float(rating - 58) * 0.01, 0.35, 0.95)

		clubs_by_id[cid] = {
			"id": cid,
			"name": str(raw_club.get("name", cid)),
			"short_name": str(raw_club.get("short_name", cid.substr(0, 3).to_upper())),
			"league": str(raw_club.get("league", "Youth League")),
			"country": country,
			"tier": tier,
			"rating": rating,
			"reputation": rep,
			"transfer_budget": transfer_budget,
			"wage_budget": wage_budget,
			"financial_health": fin_health,
			"weekly_wage_base": maxi(100, int(raw_club.get("weekly_wage", 150)))
		}

		# Seeded deterministic generator per club (identical across restarts for identical club data!)
		var rng := RandomNumberGenerator.new()
		rng.seed = _deterministic_club_seed(cid)

		var replaced_pro_slot: bool = false
		for s_idx in range(SQUAD_TEMPLATE.size()):
			var tpl: Dictionary = SQUAD_TEMPLATE[s_idx]
			var slot_key: String = str(tpl["slot"])
			var slot_pos: String = str(tpl["pos"])
			var slot_role: int = int(tpl["role"])
			var shirt: int = int(tpl["shirt"])
			var is_youth_slot: bool = bool(tpl["youth"])

			if career_pro != null and cid == pro_club_id and not replaced_pro_slot and slot_pos == pro_pos:
				replaced_pro_slot = true
				_register_career_pro_listing(career_pro, cid, shirt, current_season, current_week, int(raw_club.get("weekly_wage", 150)))
				continue

			var pid: String = "%s_%s" % [cid, slot_key]
			var p_name: String = _generate_deterministic_name(country, c_idx, s_idx, rng)
			var age: int = rng.randi_range(16, 19) if is_youth_slot else rng.randi_range(19, 30)
			var foot_roll: int = rng.randi_range(0, 9)
			var foot: String = "Left" if foot_roll <= 2 else ("Both" if foot_roll == 9 else "Right")

			var pd: PlayerData = PlayerData.create_new(p_name, age, country, slot_pos, foot)
			pd.current_club_id = cid
			pd.season = current_season
			pd.week = current_week
			var target_ovr: int = clampi(rating + rng.randi_range(-4, 4) - (4 if is_youth_slot else 0), 48, 86)
			var delta: int = target_ovr - pd.calculate_overall()
			for g_keys in PlayerData.ATTRIBUTE_GROUPS.values():
				for a_key in g_keys:
					pd.modify_attribute(String(a_key), delta + rng.randi_range(-2, 2))
			pd.potential = clampi(pd.calculate_overall() + (rng.randi_range(10, 20) if age <= 21 else rng.randi_range(1, 7)), pd.calculate_overall(), 94)
			pd.reputation = clampi(int(round(float(pd.calculate_overall() - 40) * 1.4)) + (tier - 1) * 8, 10, 92)
			pd.squad_status = TransferPlayerListing.get_role_label(slot_role)

			var listing := TransferPlayerListing.new()
			listing.player_id = pid
			listing.club_id = cid
			listing.player_data = pd
			listing.squad_role = slot_role
			listing.is_youth = is_youth_slot
			listing.is_career_pro = false
			listing.is_available = true
			listing.shirt_number = shirt
			listing.refresh_market_value()

			# Deterministic transfer listing: ~2-3 players per club actively listed, key stars harder to pry
			if s_idx == 12 or s_idx == 13 or (s_idx == 6 and c_idx % 2 == 1):
				listing.transfer_listed = true
				listing.availability = TransferPlayerListing.Availability.LISTED
			elif slot_role == TransferPlayerListing.SquadRole.KEY_PLAYER and tier == 3 and s_idx == 8:
				listing.availability = TransferPlayerListing.Availability.NOT_FOR_SALE
			else:
				listing.availability = TransferPlayerListing.Availability.AVAILABLE

			players_by_id[pid] = listing

			# Deterministic contract creation (intentionally include 2 expiring contracts per club for gameplay!)
			var dur: int = 1 if (s_idx == 2 or s_idx == 12) else rng.randi_range(1, 3)
			var c_data := ContractData.new()
			c_data.contract_id = allocate_contract_id()
			c_data.player_id = pid
			c_data.club_id = cid
			c_data.start_season = current_season
			c_data.start_week = current_week
			c_data.duration_seasons = dur
			if s_idx == 2 or s_idx == 12:
				# Expiring within 8 weeks so contract renewal alerts are immediately actionable
				var exp_d: Vector2i = ContractData.add_weeks_to_date(current_season, current_week, 6 + (s_idx % 4))
				c_data.expiration_season = exp_d.x
				c_data.expiration_week = exp_d.y
				c_data.status = ContractData.ContractStatus.EXPIRING
			else:
				var exp_s: Vector2i = ContractData.add_seasons_to_date(current_season, current_week, dur)
				c_data.expiration_season = exp_s.x
				c_data.expiration_week = exp_s.y
				c_data.status = ContractData.ContractStatus.ACTIVE
			c_data.weekly_wage = TransferPlayerListing.compute_fair_weekly_wage(pd, slot_role)
			c_data.squad_role = slot_role
			c_data.release_clause = int(round(float(listing.market_value) * 1.45 / 50.0)) * 50
			c_data.signing_bonus = 0
			contracts_by_id[c_data.contract_id] = c_data
			active_contract_by_player[pid] = c_data.contract_id

		# Guarantee Career Pro is registered even if position didn't match first pass
		if career_pro != null and cid == pro_club_id and not replaced_pro_slot:
			_register_career_pro_listing(career_pro, cid, 99, current_season, current_week, int(raw_club.get("weekly_wage", 150)))

	# Ensure every club has comfortable wage headroom over its initial squad bill
	for cid in clubs_by_id.keys():
		var bill: int = compute_club_weekly_wage_bill(String(cid))
		var club: Dictionary = clubs_by_id[cid]
		if int(club["wage_budget"]) < int(round(float(bill) * 1.38)):
			club["wage_budget"] = int(round(float(bill) * 1.45 / 50.0)) * 50

	is_initialized = true
	mark_dirty()


func _register_career_pro_listing(
	career_pro: PlayerData,
	cid: String,
	shirt: int,
	current_season: int,
	current_week: int,
	base_wage: int
) -> void:
	var listing := TransferPlayerListing.new()
	listing.player_id = CAREER_PRO_ID
	listing.club_id = cid
	listing.player_data = career_pro
	listing.squad_role = TransferPlayerListing.parse_role_name(career_pro.squad_status)
	listing.is_youth = (career_pro.age <= 19)
	listing.is_career_pro = true
	listing.is_available = true
	listing.shirt_number = shirt
	listing.availability = TransferPlayerListing.Availability.AVAILABLE
	listing.refresh_market_value()
	players_by_id[CAREER_PRO_ID] = listing

	var c_data := ContractData.new()
	c_data.contract_id = allocate_contract_id()
	c_data.player_id = CAREER_PRO_ID
	c_data.club_id = cid
	c_data.start_season = current_season
	c_data.start_week = current_week
	c_data.duration_seasons = 2
	var exp_s: Vector2i = ContractData.add_seasons_to_date(current_season, current_week, 2)
	c_data.expiration_season = exp_s.x
	c_data.expiration_week = exp_s.y
	c_data.weekly_wage = maxi(100, base_wage)
	c_data.squad_role = listing.squad_role
	c_data.release_clause = int(round(float(listing.market_value) * 1.60 / 50.0)) * 50
	c_data.signing_bonus = 0
	c_data.status = ContractData.ContractStatus.ACTIVE
	contracts_by_id[c_data.contract_id] = c_data
	active_contract_by_player[CAREER_PRO_ID] = c_data.contract_id


static func _default_transfer_budget(tier: int, rating: int) -> int:
	match tier:
		1: return 16000 + maxi(0, rating - 58) * 1600
		2: return 48000 + maxi(0, rating - 64) * 3500
		_: return 135000 + maxi(0, rating - 70) * 6000


static func _default_wage_budget(tier: int, rating: int) -> int:
	match tier:
		1: return 4400 + maxi(0, rating - 58) * 260
		2: return 9200 + maxi(0, rating - 64) * 450
		_: return 18500 + maxi(0, rating - 70) * 750


static func _deterministic_club_seed(club_id: String) -> int:
	var h: int = 2166136261
	for i in range(club_id.length()):
		h = int(((h ^ club_id.unicode_at(i)) * 16777619) & 0x7FFFFFFF)
	return maxi(1, h)


static func _generate_deterministic_name(country: String, club_idx: int, slot_idx: int, rng: RandomNumberGenerator) -> String:
	var firsts: Array = FIRST_NAMES_BY_COUNTRY.get(country, FIRST_NAMES_BY_COUNTRY["Indonesia"])
	var lasts: Array = LAST_NAMES_BY_COUNTRY.get(country, LAST_NAMES_BY_COUNTRY["Indonesia"])
	var f_idx: int = (slot_idx + club_idx * 3 + rng.randi_range(0, firsts.size() - 1)) % firsts.size()
	var l_idx: int = (slot_idx * 2 + club_idx * 5 + rng.randi_range(0, lasts.size() - 1)) % lasts.size()
	return "%s %s" % [str(firsts[f_idx]), str(lasts[l_idx])]


func get_club(club_id: String) -> Dictionary:
	return clubs_by_id.get(club_id, {}) as Dictionary


func has_club(club_id: String) -> bool:
	return clubs_by_id.has(club_id)


func get_player(player_id: String) -> TransferPlayerListing:
	return players_by_id.get(player_id, null) as TransferPlayerListing


func get_active_contract(player_id: String) -> ContractData:
	if not active_contract_by_player.has(player_id):
		return null
	var cid: String = str(active_contract_by_player[player_id])
	return contracts_by_id.get(cid, null) as ContractData


func get_club_players(club_id: String) -> Array[TransferPlayerListing]:
	var out: Array[TransferPlayerListing] = []
	for pid in players_by_id.keys():
		var listing: TransferPlayerListing = players_by_id[pid] as TransferPlayerListing
		if listing != null and listing.club_id == club_id:
			out.append(listing)
	out.sort_custom(func(a: TransferPlayerListing, b: TransferPlayerListing) -> bool:
		if a.is_career_pro != b.is_career_pro:
			return a.is_career_pro
		if a.get_overall() != b.get_overall():
			return a.get_overall() > b.get_overall()
		return a.player_id < b.player_id
	)
	return out


func compute_club_weekly_wage_bill(club_id: String) -> int:
	var total: int = 0
	for pid in active_contract_by_player.keys():
		var cid: String = str(active_contract_by_player[pid])
		var c: ContractData = contracts_by_id.get(cid, null) as ContractData
		if c != null and c.club_id == club_id and c.is_active_commitment():
			total += c.weekly_wage
	return total


func has_processed_tx(tx_id: String) -> bool:
	return (not tx_id.is_empty()) and processed_tx_ids.has(tx_id)


func record_processed_tx(tx_id: String, meta: Dictionary) -> void:
	if tx_id.is_empty():
		return
	processed_tx_ids[tx_id] = meta.duplicate(true)
	mark_dirty()


func to_dict() -> Dictionary:
	var players_arr: Array[Dictionary] = []
	var pid_keys: Array = players_by_id.keys()
	pid_keys.sort()
	for pid in pid_keys:
		var listing: TransferPlayerListing = players_by_id[pid] as TransferPlayerListing
		if listing != null:
			players_arr.append(listing.to_dict())

	var contracts_arr: Array[Dictionary] = []
	var cid_keys: Array = contracts_by_id.keys()
	cid_keys.sort()
	for cid in cid_keys:
		var c: ContractData = contracts_by_id[cid] as ContractData
		if c != null:
			contracts_arr.append(c.to_dict())

	var offers_arr: Array[Dictionary] = []
	var oid_keys: Array = offers_by_id.keys()
	oid_keys.sort()
	for oid in oid_keys:
		var o: TransferOfferData = offers_by_id[oid] as TransferOfferData
		if o != null:
			offers_arr.append(o.to_dict())

	return {
		"schema_version": 1,
		"next_contract_seq": next_contract_seq,
		"next_offer_seq": next_offer_seq,
		"next_tx_seq": next_tx_seq,
		"clubs": clubs_by_id.duplicate(true),
		"players": players_arr,
		"contracts": contracts_arr,
		"active_contract_by_player": active_contract_by_player.duplicate(true),
		"offers": offers_arr,
		"transfer_history": transfer_history.duplicate(true),
		"contract_history": contract_history.duplicate(true),
		"processed_tx_ids": processed_tx_ids.duplicate(true)
	}


static func from_dict(data: Dictionary, career_pro_ref: PlayerData = null) -> TransferMarketRepository:
	var repo := TransferMarketRepository.new()
	if data.is_empty():
		return repo

	repo.next_contract_seq = maxi(1, int(data.get("next_contract_seq", 1)))
	repo.next_offer_seq = maxi(1, int(data.get("next_offer_seq", 1)))
	repo.next_tx_seq = maxi(1, int(data.get("next_tx_seq", 1)))

	var raw_clubs: Variant = data.get("clubs", {})
	if raw_clubs is Dictionary:
		for cid in (raw_clubs as Dictionary).keys():
			var c_val: Variant = (raw_clubs as Dictionary)[cid]
			if c_val is Dictionary:
				repo.clubs_by_id[String(cid)] = (c_val as Dictionary).duplicate(true)

	var raw_players: Variant = data.get("players", [])
	if raw_players is Array:
		for item in raw_players:
			if item is Dictionary:
				var listing: TransferPlayerListing = TransferPlayerListing.from_dict(item as Dictionary, career_pro_ref)
				if not listing.player_id.is_empty() and not repo.players_by_id.has(listing.player_id):
					repo.players_by_id[listing.player_id] = listing

	var raw_contracts: Variant = data.get("contracts", [])
	if raw_contracts is Array:
		for item in raw_contracts:
			if item is Dictionary:
				var c: ContractData = ContractData.from_dict(item as Dictionary)
				if not c.contract_id.is_empty():
					repo.contracts_by_id[c.contract_id] = c

	var raw_active: Variant = data.get("active_contract_by_player", {})
	if raw_active is Dictionary:
		for pid in (raw_active as Dictionary).keys():
			var cid_str: String = str((raw_active as Dictionary)[pid])
			if repo.contracts_by_id.has(cid_str):
				repo.active_contract_by_player[String(pid)] = cid_str

	var raw_offers: Variant = data.get("offers", [])
	if raw_offers is Array:
		for item in raw_offers:
			if item is Dictionary:
				var o: TransferOfferData = TransferOfferData.from_dict(item as Dictionary)
				if not o.transfer_id.is_empty():
					repo.offers_by_id[o.transfer_id] = o

	var raw_th: Variant = data.get("transfer_history", [])
	if raw_th is Array:
		for item in raw_th:
			if item is Dictionary:
				repo.transfer_history.append((item as Dictionary).duplicate(true))

	var raw_ch: Variant = data.get("contract_history", [])
	if raw_ch is Array:
		for item in raw_ch:
			if item is Dictionary:
				repo.contract_history.append((item as Dictionary).duplicate(true))

	var raw_tx: Variant = data.get("processed_tx_ids", {})
	if raw_tx is Dictionary:
		repo.processed_tx_ids = (raw_tx as Dictionary).duplicate(true)

	repo.is_initialized = (not repo.clubs_by_id.is_empty() and not repo.players_by_id.is_empty())
	repo.mark_dirty()
	return repo
