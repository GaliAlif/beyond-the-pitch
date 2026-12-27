extends Node

## Autoload CareerManager: Owns active PlayerData, club/training databases,
## training & recovery rules, fixture scheduling, and post-match progression.

signal career_started(player: PlayerData)
signal player_updated(player: PlayerData)
signal training_completed(result: Dictionary)
signal recovery_completed(result: Dictionary)
signal match_rewards_applied(stats: MatchStats, summary: Dictionary)
signal news_added(entry: Dictionary)
signal management_updated()
signal transfer_completed(record: Dictionary)
signal contract_updated(contract: ContractData)

const CLUBS_DATA_PATH: String = "res://data/clubs.json"
const TRAINING_DATA_PATH: String = "res://data/training.json"
const MIN_MATCH_ENERGY: int = 15
const MATCH_ENERGY_COST: int = 24
const MATCH_FATIGUE_GAIN: int = 16
const WEEKS_PER_SEASON: int = 20

var player: PlayerData = null
var clubs: Array[Dictionary] = []
var trainings: Array[Dictionary] = []
var recovery_options: Array[Dictionary] = []

var _applied_match_ids: Dictionary = {}
var management_repo: TransferMarketRepository = TransferMarketRepository.new()
var transfer_market: TransferMarketSystem = TransferMarketSystem.new()
var pending_match_mode: int = SquadMatchBridge.MatchMode.EXHIBITION
var last_match_init_result: Dictionary = {}


func _ready() -> void:
	_load_clubs_data()
	_load_training_data()


func _load_json_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("CareerManager: Missing data file %s" % path)
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_warning("CareerManager: Invalid JSON in %s" % path)
	return {}


func _load_clubs_data() -> void:
	clubs.clear()
	var data: Dictionary = _load_json_file(CLUBS_DATA_PATH)
	var raw_clubs: Variant = data.get("clubs", [])
	if raw_clubs is Array:
		for c in raw_clubs:
			if c is Dictionary:
				clubs.append(c as Dictionary)
	if clubs.is_empty():
		clubs.append({
			"id": "garuda_youth_fc",
			"name": "Garuda Youth FC",
			"short_name": "GYF",
			"league": "Nusantara Youth League",
			"country": "Indonesia",
			"tier": 1,
			"rating": 58,
			"primary_color": "#D62828",
			"secondary_color": "#F8F9FA",
			"weekly_wage": 150,
			"stadium": "Lapangan Merdeka",
			"is_starter": true,
			"description": "Youth academy club."
		})


func _load_training_data() -> void:
	trainings.clear()
	recovery_options.clear()
	var data: Dictionary = _load_json_file(TRAINING_DATA_PATH)
	var raw_trainings: Variant = data.get("trainings", [])
	if raw_trainings is Array:
		for t in raw_trainings:
			if t is Dictionary:
				trainings.append(t as Dictionary)
	var raw_recovery: Variant = data.get("recovery_options", [])
	if raw_recovery is Array:
		for r in raw_recovery:
			if r is Dictionary:
				recovery_options.append(r as Dictionary)


func has_active_career() -> bool:
	return player != null


func start_new_career(
	p_name: String,
	p_age: int,
	p_nationality: String,
	p_position: String,
	p_foot: String
) -> PlayerData:
	player = PlayerData.create_new(p_name, p_age, p_nationality, p_position, p_foot)
	var starter: Dictionary = get_starter_club()
	player.current_club_id = str(starter.get("id", "garuda_youth_fc"))
	player.squad_status = CareerProgressionSystem.compute_squad_status(player)
	player.club_objective = CareerProgressionSystem.create_season_objective(player, starter)
	_applied_match_ids.clear()

	add_news(
		"%s Signs Youth Contract!" % player.player_name,
		"%s (Age %d, %s) has joined %s in the %s. Every legend starts somewhere!" % [
			player.player_name,
			player.age,
			player.position,
			str(starter.get("name", "Garuda Youth FC")),
			str(starter.get("league", "Youth League"))
		],
		"Signing"
	)

	management_repo.initialize_deterministic(clubs, player, player.season, player.week)
	transfer_market.invalidate_cache()

	career_started.emit(player)
	player_updated.emit(player)
	management_updated.emit()
	SaveManager.save_career(player, SaveManager.SAVE_PATH, management_repo.to_dict())
	return player


func load_saved_career() -> Dictionary:
	var result: Dictionary = SaveManager.load_career()
	if bool(result.get("ok", false)):
		player = result["player"] as PlayerData
		_applied_match_ids.clear()
		for mid in player.applied_match_ids:
			_applied_match_ids[mid] = true
		if player.club_objective.is_empty():
			player.club_objective = CareerProgressionSystem.create_season_objective(player, get_current_club())

		var club_mgmt: Variant = result.get("club_management", {})
		if club_mgmt is Dictionary and not (club_mgmt as Dictionary).is_empty():
			management_repo = TransferMarketRepository.from_dict(club_mgmt as Dictionary, player)
			if not management_repo.is_initialized:
				management_repo.initialize_deterministic(clubs, player, player.season, player.week)
		else:
			# Legacy v1 save without club_management -> deterministic initialization
			management_repo.initialize_deterministic(clubs, player, player.season, player.week)
		_sync_career_pro_listing()
		ContractManagementSystem.refresh_contract_statuses(management_repo, player.season, player.week, player.current_club_id)
		transfer_market.invalidate_cache()

		career_started.emit(player)
		player_updated.emit(player)
		management_updated.emit()
	return result


func save_current_career() -> Dictionary:
	if player == null:
		return {"ok": false, "error": "No active career to save."}
	ensure_management_initialized()
	return SaveManager.save_career(player, SaveManager.SAVE_PATH, management_repo.to_dict())


func get_starter_club() -> Dictionary:
	for club in clubs:
		if bool(club.get("is_starter", false)):
			return club
	return clubs[0] if not clubs.is_empty() else {}


func get_club_by_id(club_id: String) -> Dictionary:
	for club in clubs:
		if str(club.get("id", "")) == club_id:
			return club
	return get_starter_club()


func get_current_club() -> Dictionary:
	if player == null:
		return get_starter_club()
	return get_club_by_id(player.current_club_id)


func get_next_opponent_club() -> Dictionary:
	var current_id: String = player.current_club_id if player != null else "garuda_youth_fc"
	var opponents: Array[Dictionary] = []
	for club in clubs:
		if str(club.get("id", "")) != current_id:
			opponents.append(club)
	if opponents.is_empty():
		return get_starter_club()
	var match_idx: int = player.matches_played if player != null else 0
	return opponents[match_idx % opponents.size()]


func get_training_by_id(training_id: String) -> Dictionary:
	for t in trainings:
		if str(t.get("id", "")) == training_id:
			return t
	return {}


func get_recovery_by_id(recovery_id: String) -> Dictionary:
	for r in recovery_options:
		if str(r.get("id", "")) == recovery_id:
			return r
	return {}


func can_train(training_id: String) -> Dictionary:
	if player == null:
		return {"allowed": false, "reason": "No active career."}
	var drill: Dictionary = get_training_by_id(training_id)
	if drill.is_empty():
		return {"allowed": false, "reason": "Training drill not found."}
	var cost: int = int(drill.get("energy_cost", 15))
	var money_cost: int = int(drill.get("money_cost", 0))
	if player.energy < cost:
		return {
			"allowed": false,
			"reason": "Not enough energy (%d/%d needed). Rest to recover!" % [player.energy, cost]
		}
	if player.money < money_cost:
		return {"allowed": false, "reason": "Not enough money ($%d needed)." % money_cost}
	if player.fatigue >= 95:
		return {"allowed": false, "reason": "Fatigue is critical (95%+). Take a recovery day first!"}
	return {"allowed": true, "reason": ""}


func perform_training(training_id: String) -> Dictionary:
	var check: Dictionary = can_train(training_id)
	if not bool(check.get("allowed", false)):
		return {"ok": false, "error": str(check.get("reason", "Cannot train."))}

	var drill: Dictionary = get_training_by_id(training_id)
	var energy_cost: int = int(drill.get("energy_cost", 15))
	var fatigue_gain: int = int(drill.get("fatigue_gain", 10))
	var xp_reward: int = int(drill.get("xp_reward", 25))
	var money_cost: int = int(drill.get("money_cost", 0))

	player.energy = maxi(0, player.energy - energy_cost)
	player.fatigue = mini(100, player.fatigue + fatigue_gain)
	player.money = maxi(0, player.money - money_cost)

	# High fatigue slightly reduces extra bonus gains, encouraging recovery management
	var fatigued_penalty: bool = player.fatigue >= 75
	var pending_gains: Dictionary = {}
	var raw_gains: Variant = drill.get("attribute_gains", {})
	if raw_gains is Dictionary:
		for attr_key in (raw_gains as Dictionary).keys():
			var base_delta: int = int((raw_gains as Dictionary)[attr_key])
			var effective_delta: int = maxi(1, base_delta - 1) if fatigued_penalty else base_delta
			pending_gains[String(attr_key)] = effective_delta
	var gains_applied: Dictionary = PlayerDevelopmentSystem.apply_bounded_attribute_gains(player, pending_gains)

	var levels_gained: Array[int] = player.add_xp(xp_reward)
	if not levels_gained.is_empty():
		AudioManager.play_sfx("level_up")
		add_news(
			"Level Up! %s Reaches Level %d" % [player.player_name, player.level],
			"Hard work on the training ground paid off. Overall rating is now %d!" % player.calculate_overall(),
			"Milestone"
		)
	else:
		AudioManager.play_sfx("ui_click")

	var result: Dictionary = {
		"ok": true,
		"training_id": training_id,
		"training_name": str(drill.get("name", "Training")),
		"energy_spent": energy_cost,
		"fatigue_gained": fatigue_gain,
		"xp_gained": xp_reward,
		"gains": gains_applied,
		"levels_gained": levels_gained,
		"fatigued_penalty": fatigued_penalty,
		"new_overall": player.calculate_overall()
	}

	training_completed.emit(result)
	player_updated.emit(player)
	return result


func perform_recovery(recovery_id: String) -> Dictionary:
	if player == null:
		return {"ok": false, "error": "No active career."}
	var option: Dictionary = get_recovery_by_id(recovery_id)
	if option.is_empty():
		return {"ok": false, "error": "Recovery option not found."}

	var cost: int = int(option.get("money_cost", 0))
	if player.money < cost:
		return {"ok": false, "error": "Insufficient funds ($%d required)." % cost}

	var base_restore: int = int(option.get("energy_restore", 30))
	var fatigue_reduce: int = int(option.get("fatigue_reduce", 20))

	# Fatigue reduces recovery efficiency slightly, making fatigue management meaningful
	var fatigue_efficiency: float = clampf(1.0 - (float(player.fatigue) / 220.0), 0.55, 1.0)
	var stamina_bonus: int = int(floor(float(player.stamina - 50) / 10.0))
	var actual_restore: int = maxi(10, int(round(float(base_restore) * fatigue_efficiency)) + maxi(0, stamina_bonus))

	player.money -= cost
	var prev_energy: int = player.energy
	var prev_fatigue: int = player.fatigue
	player.energy = mini(player.max_energy, player.energy + actual_restore)
	player.fatigue = maxi(0, player.fatigue - fatigue_reduce)
	if prev_fatigue >= 40:
		player.morale = clampi(player.morale + 2, 0, 100)

	var result: Dictionary = {
		"ok": true,
		"recovery_name": str(option.get("name", "Recovery")),
		"energy_restored": player.energy - prev_energy,
		"fatigue_reduced": prev_fatigue - player.fatigue,
		"money_spent": cost
	}

	AudioManager.play_sfx("ui_click")
	recovery_completed.emit(result)
	player_updated.emit(player)
	return result


func can_play_match(home_formation: String = "4-3-3", away_formation: String = "4-4-2") -> Dictionary:
	if player == null:
		return {"allowed": false, "reason": "No active career.", "error_codes": [SquadMatchBridge.ERR_CAREER_PRO_INVALID]}
	if player.energy < MIN_MATCH_ENERGY:
		return {
			"allowed": false,
			"reason": "Too exhausted to play! Need at least %d energy (current: %d)." % [MIN_MATCH_ENERGY, player.energy],
			"error_codes": []
		}
	var squad_check: Dictionary = validate_career_match_squads(home_formation, away_formation)
	if not bool(squad_check.get("ok", false)):
		var errs: Array = squad_check.get("errors", []) as Array
		var reason_text: String = str(errs[0]) if not errs.is_empty() else "Club squad does not meet legal matchday requirements."
		return {
			"allowed": false,
			"reason": reason_text,
			"error_codes": squad_check.get("error_codes", [])
		}
	return {"allowed": true, "reason": "", "error_codes": []}


func validate_career_match_squads(home_formation: String = "4-3-3", away_formation: String = "4-4-2") -> Dictionary:
	if player == null:
		return {
			"ok": false,
			"error_codes": [SquadMatchBridge.ERR_CAREER_PRO_INVALID],
			"errors": ["No active career player."]
		}
	var home_club: Dictionary = get_current_club()
	var away_club: Dictionary = get_next_opponent_club()
	var home_id: String = str(home_club.get("id", ""))
	var away_id: String = str(away_club.get("id", ""))

	var home_val: Dictionary = SquadMatchBridge.validate_managed_lineup(
		management_repo, home_id, home_formation, true, player
	)
	if not bool(home_val.get("ok", false)):
		return home_val

	var away_val: Dictionary = SquadMatchBridge.validate_managed_lineup(
		management_repo, away_id, away_formation, false, null
	)
	if not bool(away_val.get("ok", false)):
		return away_val

	return {"ok": true, "error_codes": [], "errors": []}


func prepare_career_match(home_formation: String = "4-3-3", away_formation: String = "4-4-2") -> Dictionary:
	var check: Dictionary = can_play_match(home_formation, away_formation)
	if not bool(check.get("allowed", false)):
		pending_match_mode = SquadMatchBridge.MatchMode.EXHIBITION
		last_match_init_result = {
			"ok": false,
			"error_codes": check.get("error_codes", []),
			"errors": [str(check.get("reason", "Cannot start career match."))]
		}
		return {"ok": false, "reason": str(check.get("reason", "")), "error_codes": check.get("error_codes", [])}
	pending_match_mode = SquadMatchBridge.MatchMode.CAREER_FIXTURE
	return {"ok": true, "reason": "", "error_codes": []}


func consume_pending_match_mode(fallback_mode: int = SquadMatchBridge.MatchMode.EXHIBITION) -> int:
	var mode: int = pending_match_mode if pending_match_mode == SquadMatchBridge.MatchMode.CAREER_FIXTURE else fallback_mode
	pending_match_mode = SquadMatchBridge.MatchMode.EXHIBITION
	return mode


func build_match_roster_for_club(
	p_team_id: int,
	club: Dictionary,
	p_formation_id: String,
	p_attack_direction: int,
	include_career_pro: bool,
	mode: int = SquadMatchBridge.MatchMode.CAREER_FIXTURE
) -> Dictionary:
	var pro_ref: PlayerData = player if include_career_pro else null
	# Authoritative managed repository is strictly used for CAREER_FIXTURE matches;
	# standalone/non-career EXHIBITION launches intentionally use the generic TeamRoster path.
	var repo_ref: TransferMarketRepository = management_repo if mode == SquadMatchBridge.MatchMode.CAREER_FIXTURE else null
	return SquadMatchBridge.build_team_roster(
		p_team_id, club, p_formation_id, p_attack_direction,
		repo_ref, pro_ref, TeamRoster.DEFAULT_BENCH_SIZE, mode
	)


func apply_match_result(stats: MatchStats) -> Dictionary:
	if player == null or stats == null:
		return {"ok": false, "error": "Invalid player or match stats."}

	# Idempotency guard (both in-memory and persisted on PlayerData across reloads!)
	if stats.rewards_applied or (not stats.match_id.is_empty() and (_applied_match_ids.has(stats.match_id) or player.has_applied_match(stats.match_id))):
		return {"ok": false, "already_applied": true}

	var club: Dictionary = get_current_club()
	var summary: Dictionary = CareerMatchSync.sync_match_to_career(player, stats, club)
	if not bool(summary.get("ok", false)):
		return summary

	if not stats.match_id.is_empty():
		_applied_match_ids[stats.match_id] = true

	if bool(summary.get("new_season_started", false)):
		add_news(
			"Season %d Begins!" % player.season,
			"%s enters Season %d at age %d with an Overall rating of %d." % [
				player.player_name, player.season, player.age, player.calculate_overall()
			],
			"Season"
		)

	if bool(summary.get("squad_promoted", false)):
		add_news(
			"Squad Role Update: %s" % player.squad_status,
			"Manager confidence (%d%%) has earned %s %s status at %s." % [
				player.manager_confidence, player.player_name, player.squad_status, str(club.get("name", "the club"))
			],
			"Career"
		)

	for ms in stats.milestones_unlocked:
		if ms is Dictionary:
			add_news(
				"Milestone: %s" % str((ms as Dictionary).get("title", "Career Milestone")),
				str((ms as Dictionary).get("description", "")),
				"Milestone"
			)

	# Generate match headline
	var headline: String = "%s %d - %d %s (%s)" % [
		stats.home_short_name,
		stats.player_team_score,
		stats.opponent_team_score,
		stats.away_short_name,
		stats.get_result_label()
	]
	var body: String = "%s (%d') rated %.1f with %dG / %dA (+%d XP, +$%d)." % [
		player.player_name,
		stats.minutes_played,
		stats.match_rating,
		stats.goals,
		stats.assists,
		stats.xp_earned,
		stats.money_earned
	]
	if stats.is_man_of_the_match:
		body += " Named Man of the Match!"
	add_news(headline, body, "Match")

	# Sync Phase 12 club management (Career Pro value & contract expiration alerts)
	ensure_management_initialized()
	_sync_career_pro_listing()
	var prev_expiring: Dictionary = {}
	for existing_c in ContractManagementSystem.get_club_contracts(management_repo, player.current_club_id, true):
		prev_expiring[existing_c.contract_id] = existing_c.status
	var alerts: Array[Dictionary] = ContractManagementSystem.refresh_contract_statuses(
		management_repo, player.season, player.week, player.current_club_id
	)
	for alert in alerts:
		var cid_str: String = str(alert.get("contract_id", ""))
		if not prev_expiring.has(cid_str):
			add_news(
				"Contract Alert: %s (%s)" % [str(alert.get("player_name", "Player")), str(alert.get("status", "EXPIRING"))],
				"Contract expires at %s (%d weeks remaining). Review in Contracts to renew." % [
					str(alert.get("expiration_label", "")), int(alert.get("remaining_weeks", 0))
				],
				"Contract"
			)

	# Auto-save progress after match (with Phase 12 club_management)
	SaveManager.save_career(player, SaveManager.SAVE_PATH, management_repo.to_dict())

	match_rewards_applied.emit(stats, summary)
	player_updated.emit(player)
	management_updated.emit()
	return summary


func add_news(headline: String, body: String, category: String = "Career") -> void:
	if player == null:
		return
	player.add_news(headline, body, category)
	if not player.news_feed.is_empty():
		news_added.emit(player.news_feed[0])


# ==============================================================================
# PHASE 12: TRANSFER MARKET, CONTRACTS, NEGOTIATIONS & SQUAD MANAGEMENT FACADE
# ==============================================================================

func is_match_active() -> bool:
	return MatchManager.state != MatchManager.MatchState.IDLE and MatchManager.state != MatchManager.MatchState.FULL_TIME


func ensure_management_initialized() -> void:
	if player == null:
		return
	if not management_repo.is_initialized:
		management_repo.initialize_deterministic(clubs, player, player.season, player.week)
		transfer_market.invalidate_cache()
	_sync_career_pro_listing()


func _sync_career_pro_listing() -> void:
	if player == null or not management_repo.is_initialized:
		return
	var pro_listing: TransferPlayerListing = management_repo.get_player(TransferMarketRepository.CAREER_PRO_ID)
	if pro_listing != null:
		pro_listing.player_data = player
		pro_listing.club_id = player.current_club_id
		pro_listing.refresh_market_value()


func get_current_club_finances() -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {}
	var club: Dictionary = management_repo.get_club(player.current_club_id)
	var wage_bill: int = management_repo.compute_club_weekly_wage_bill(player.current_club_id)
	var wage_budget: int = int(club.get("wage_budget", 0))
	return {
		"club_id": player.current_club_id,
		"club_name": str(club.get("name", "")),
		"transfer_budget": int(club.get("transfer_budget", 0)),
		"wage_budget": wage_budget,
		"weekly_wage_bill": wage_bill,
		"wage_remaining": wage_budget - wage_bill,
		"reputation": int(club.get("reputation", 40)),
		"financial_health": float(club.get("financial_health", 0.6))
	}


func browse_transfer_market(filter: TransferMarketFilter = null) -> Array[TransferPlayerListing]:
	ensure_management_initialized()
	return transfer_market.browse_players(management_repo, filter)


func get_market_player_profile(player_id: String) -> Dictionary:
	ensure_management_initialized()
	var s: int = player.season if player != null else 1
	var w: int = player.week if player != null else 1
	return TransferMarketSystem.get_player_profile(management_repo, player_id, s, w)


func get_player_asking_price(player_id: String) -> int:
	ensure_management_initialized()
	var listing: TransferPlayerListing = management_repo.get_player(player_id)
	if listing == null:
		return 0
	var s: int = player.season if player != null else 1
	var w: int = player.week if player != null else 1
	return TransferNegotiationSystem.compute_club_asking_price(management_repo, listing, s, w)


func submit_transfer_offer(player_id: String, initial_fee: int) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = TransferNegotiationSystem.submit_offer(
		management_repo, player.current_club_id, player_id, initial_fee,
		player.season, player.week, is_match_active()
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res


func revise_transfer_offer(transfer_id: String, revised_fee: int) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = TransferNegotiationSystem.submit_revised_offer(
		management_repo, transfer_id, revised_fee,
		player.season, player.week, is_match_active()
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res


func accept_transfer_counter(transfer_id: String) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = TransferNegotiationSystem.accept_counter_offer(
		management_repo, transfer_id, player.season, player.week, is_match_active()
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res


func withdraw_transfer_offer(transfer_id: String) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = TransferNegotiationSystem.withdraw_offer(
		management_repo, transfer_id, player.season, player.week
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res


func propose_transfer_player_contract(
	transfer_id: String,
	weekly_wage: int,
	duration_seasons: int,
	squad_role: int,
	release_clause: int,
	signing_bonus: int = 0
) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(
		management_repo, transfer_id, weekly_wage, duration_seasons, squad_role,
		release_clause, signing_bonus, player.season, player.week
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res


func complete_transfer_deal(transfer_id: String) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = TransferNegotiationSystem.complete_transfer(
		management_repo, transfer_id, player.season, player.week, is_match_active()
	)
	if bool(res.get("ok", false)):
		var rec: Dictionary = res.get("record", {}) as Dictionary
		AudioManager.play_sfx("level_up")
		add_news(
			"Transfer Complete: %s Signs!" % str(rec.get("player_name", "New Signing")),
			"%s (%s, OVR %d) joined %s from %s for $%d ($%d/wk)." % [
				str(rec.get("player_name", "")),
				str(rec.get("position", "")),
				int(rec.get("overall", 60)),
				str(rec.get("buying_club_name", "")),
				str(rec.get("selling_club_name", "")),
				int(rec.get("fee", 0)),
				int(rec.get("weekly_wage", 0))
			],
			"Transfer"
		)
		SaveManager.save_career(player, SaveManager.SAVE_PATH, management_repo.to_dict())
		transfer_completed.emit(rec)
		management_updated.emit()
	return res


func get_club_offers(include_closed: bool = true) -> Array[TransferOfferData]:
	ensure_management_initialized()
	var out: Array[TransferOfferData] = []
	if player == null:
		return out
	for oid in management_repo.offers_by_id.keys():
		var o: TransferOfferData = management_repo.offers_by_id[oid] as TransferOfferData
		if o == null:
			continue
		if o.buying_club_id != player.current_club_id and o.selling_club_id != player.current_club_id:
			continue
		if not include_closed and not o.is_open():
			continue
		out.append(o)
	out.sort_custom(func(a: TransferOfferData, b: TransferOfferData) -> bool:
		if a.is_open() != b.is_open():
			return a.is_open()
		return a.transfer_id > b.transfer_id
	)
	return out


func get_club_contracts(only_expiring: bool = false) -> Array[ContractData]:
	ensure_management_initialized()
	if player == null:
		return []
	return ContractManagementSystem.get_club_contracts(management_repo, player.current_club_id, only_expiring)


func get_expiring_contract_alerts() -> Array[Dictionary]:
	ensure_management_initialized()
	if player == null:
		return []
	return ContractManagementSystem.refresh_contract_statuses(
		management_repo, player.season, player.week, player.current_club_id
	)


func renew_player_contract(
	player_id: String,
	weekly_wage: int,
	duration_seasons: int,
	squad_role: int,
	release_clause: int,
	signing_bonus: int = 0
) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	if is_match_active():
		return {"ok": false, "error": "Cannot renew contracts during an active match."}
	var res: Dictionary = ContractManagementSystem.renew_contract(
		management_repo, player_id, player.current_club_id,
		weekly_wage, duration_seasons, squad_role, release_clause, signing_bonus,
		player.season, player.week
	)
	if bool(res.get("ok", false)):
		var c: ContractData = res.get("contract", null) as ContractData
		var listing: TransferPlayerListing = management_repo.get_player(player_id)
		AudioManager.play_sfx("ui_click")
		add_news(
			"Contract Renewed: %s" % (listing.get_name() if listing != null else player_id),
			"%s signed a %d-season extension ($%d/wk, %s)." % [
				listing.get_name() if listing != null else player_id,
				duration_seasons, weekly_wage, TransferPlayerListing.get_role_label(squad_role)
			],
			"Contract"
		)
		SaveManager.save_career(player, SaveManager.SAVE_PATH, management_repo.to_dict())
		if c != null:
			contract_updated.emit(c)
		management_updated.emit()
	return res


func get_squad_overview() -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {}
	return SquadManagementSystem.get_squad_overview(
		management_repo, player.current_club_id, player.season, player.week
	)


func assign_player_squad_role(player_id: String, new_role: int) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = SquadManagementSystem.assign_squad_role(
		management_repo, player.current_club_id, player_id, new_role, is_match_active()
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res


func promote_squad_youth(player_id: String) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = SquadManagementSystem.promote_youth_player(
		management_repo, player.current_club_id, player_id, is_match_active()
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("level_up")
		add_news("Youth Promotion", str(res.get("message", "Youth player promoted.")), "Squad")
		management_updated.emit()
	return res


func toggle_player_transfer_list(player_id: String, listed: bool) -> Dictionary:
	ensure_management_initialized()
	if player == null:
		return {"ok": false, "error": "No active career."}
	var res: Dictionary = SquadManagementSystem.set_transfer_listed(
		management_repo, player.current_club_id, player_id, listed, is_match_active()
	)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("ui_click")
		management_updated.emit()
	return res
