extends Node

## Phase 13.1 Live OpenGL Runtime Integration QA Suite
## Verifies:
## 1. Career fixture with valid managed squad + newly signed Phase 12 player spawning live on pitch
## 2. Career fixture with invalid managed squad (< 11 players) halting FootballMatch cleanly
##    (no partial MatchManager state, 0 spawned players, explicit ERR_INSUFFICIENT_PLAYERS, 0 orphans)
## 3. Exhibition mode with cleared repo falling back cleanly to generic TeamRoster (used_fallback == true)
## 4. Selling-club operational minimum squad enforcement live through CareerManager

const MATCH_SCENE: PackedScene = preload("res://scenes/match/football_match.tscn")

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % msg)


func _ready() -> void:
	call_deferred("_run_all")


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _run_all() -> void:
	print("=== PHASE 13.1 LIVE OPENGL RUNTIME QA: SQUADMATCHBRIDGE & SQUAD INTEGRITY ===")
	AudioManager.set_muted(true)

	# 1. Start career, complete a real Phase 12 signing, and launch CAREER_FIXTURE match
	var pro: PlayerData = CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")
	var target_pid: String = "persibaya_united_cb3"
	var ask: int = CareerManager.get_player_asking_price(target_pid)
	var b_res: Dictionary = CareerManager.submit_transfer_offer(target_pid, ask)
	_assert(bool(b_res.get("ok", false)), "1a. Submitted transfer offer for signing test")
	var offer: TransferOfferData = b_res["offer"] as TransferOfferData
	var _p_res: Dictionary = CareerManager.propose_transfer_player_contract(offer.transfer_id, 550, 2, TransferPlayerListing.SquadRole.KEY_PLAYER, 7000, 0)
	var c_res: Dictionary = CareerManager.complete_transfer_deal(offer.transfer_id)
	_assert(bool(c_res.get("ok", false)), "1b. Completed permanent transfer signing into player club")

	var prep: Dictionary = CareerManager.prepare_career_match()
	_assert(bool(prep.get("ok", false)), "1c. CareerManager.prepare_career_match() approves valid managed squads")

	var match_ok: Node = MATCH_SCENE.instantiate()
	add_child(match_ok)
	await _wait_frames(4)
	_assert(bool(match_ok.get("initialization_ok")), "1d. CAREER_FIXTURE FootballMatch initialized cleanly")
	_assert(int(match_ok.get("active_match_mode")) == SquadMatchBridge.MatchMode.CAREER_FIXTURE, "1e. Active mode recorded as CAREER_FIXTURE")
	_assert(not bool(match_ok.get("home_roster_used_fallback")) and not bool(match_ok.get("away_roster_used_fallback")), "1f. Neither roster used generic fallback in CAREER_FIXTURE")

	var home_players: Array = match_ok.get("_home_players")
	var all_players: Array = match_ok.get("_all_players")
	_assert(all_players.size() == 22 and home_players.size() == 11, "1g. Exactly 22 footballers spawned (11 home, 11 away)")

	var found_signing: bool = false
	var found_pro_ref: bool = false
	for p in home_players:
		var fb: MatchFootballer = p as MatchFootballer
		if fb.player_id == target_pid:
			found_signing = true
		if fb.is_career_pro and fb.player_data == pro:
			found_pro_ref = true
	_assert(found_signing, "1h. Newly signed Phase 12 player (%s) spawned live as MatchFootballer on pitch!" % target_pid)
	_assert(found_pro_ref, "1i. Spawned Career Pro MatchFootballer references canonical CareerManager.player")

	MatchManager.reset_match()
	remove_child(match_ok)
	match_ok.queue_free()
	await _wait_frames(3)

	# 2. Invalid managed squad (< 11 available players) MUST halt CAREER_FIXTURE initialization cleanly!
	var club_id: String = pro.current_club_id
	var disabled_ids: Array[String] = []
	var home_listings: Array[TransferPlayerListing] = CareerManager.management_repo.get_club_players(club_id)
	var avail_cnt: int = home_listings.size()
	for l in home_listings:
		if avail_cnt <= 10:
			break
		if not l.is_career_pro and l.get_position() != "GK":
			l.is_available = false
			disabled_ids.append(l.player_id)
			avail_cnt -= 1

	var check_bad: Dictionary = CareerManager.can_play_match()
	_assert(not bool(check_bad.get("allowed", true)), "2a. CareerManager.can_play_match() blocks kickoff when club has < 11 available players")

	# Even if FootballMatch is instantiated directly in CAREER_FIXTURE mode, it MUST halt cleanly with 0 partial state!
	MatchManager.reset_match()
	var match_bad: Node = MATCH_SCENE.instantiate()
	match_bad.set("default_match_mode", SquadMatchBridge.MatchMode.CAREER_FIXTURE)
	add_child(match_bad)
	await _wait_frames(3)
	_assert(not bool(match_bad.get("initialization_ok")), "2b. Invalid CAREER_FIXTURE FootballMatch halts initialization cleanly")
	_assert((match_bad.get("last_init_error_codes") as Array).has(SquadMatchBridge.ERR_INSUFFICIENT_PLAYERS), "2c. Explicit ERR_INSUFFICIENT_PLAYERS recorded")
	_assert(MatchManager.state == MatchManager.MatchState.IDLE and MatchManager.current_stats == null, "2d. Zero partial MatchManager state left active after halted career init")
	_assert((match_bad.get("_all_players") as Array).is_empty(), "2e. Zero footballers spawned after halted career init")

	remove_child(match_bad)
	match_bad.queue_free()
	await _wait_frames(3)

	# 3. Exhibition mode with cleared repository falls back cleanly to generic TeamRoster (used_fallback == true)
	CareerManager.management_repo.clear()
	var match_exh: Node = MATCH_SCENE.instantiate()
	match_exh.set("default_match_mode", SquadMatchBridge.MatchMode.EXHIBITION)
	add_child(match_exh)
	await _wait_frames(4)
	_assert(bool(match_exh.get("initialization_ok")), "3a. EXHIBITION FootballMatch initializes cleanly via fallback when repo cleared")
	_assert(bool(match_exh.get("home_roster_used_fallback")) and bool(match_exh.get("away_roster_used_fallback")), "3b. Exhibition fallback sets used_fallback == true on both rosters")
	_assert((match_exh.get("_all_players") as Array).size() == 22, "3c. Exhibition fallback spawns full 22 players cleanly")

	MatchManager.reset_match()
	remove_child(match_exh)
	match_exh.queue_free()
	await _wait_frames(4)

	# 4. Live selling-club operational minimum squad enforcement via CareerManager
	CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")
	var seller_id: String = "persibaya_united"
	var s_players: Array[TransferPlayerListing] = CareerManager.management_repo.get_club_players(seller_id)
	# Trim seller to 12 available players
	var s_avail: int = s_players.size()
	for sp in s_players:
		if s_avail <= 12:
			break
		if sp.get_position() != "GK":
			sp.is_available = false
			s_avail -= 1
	var blocked_pid: String = ""
	for sp in s_players:
		if sp.is_available and sp.get_position() != "GK":
			blocked_pid = sp.player_id
			break
	var blocked_bid: Dictionary = CareerManager.submit_transfer_offer(blocked_pid, 4000)
	_assert(not bool(blocked_bid.get("ok", false)) and str(blocked_bid.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_SQUAD,
		"4. Live CareerManager transfer offer rejected when selling club would drop below 12 operational minimum")

	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(orphans == 0, "5. Zero orphan nodes after all Phase 13.1 runtime checks (orphans=%d)" % orphans)

	print("=== PHASE 13.1 LIVE QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
