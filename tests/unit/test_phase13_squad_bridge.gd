extends SceneTree

## Phase 13.1 Headless Unit Test Suite (Autoload-Free)
## Covers:
## - SquadMatchBridge (all 16 required CAREER_FIXTURE & EXHIBITION scenarios)
## - Squad Integrity Validator (LEGAL >= 11 + 1 GK vs OPERATIONAL >= 12 + 1 GK)
## - Selling-Club Minimum Squad Transfer & Removal Protection (all 12 scenarios)

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _load_clubs() -> Array[Dictionary]:
	var text: String = FileAccess.get_file_as_string("res://data/clubs.json")
	var parsed: Variant = JSON.parse_string(text)
	var out: Array[Dictionary] = []
	if parsed is Dictionary and (parsed as Dictionary).get("clubs", []) is Array:
		for c in (parsed as Dictionary)["clubs"]:
			if c is Dictionary:
				out.append(c as Dictionary)
	return out


func _create_fixture_repo() -> Dictionary:
	var clubs: Array[Dictionary] = _load_clubs()
	var pro: PlayerData = PlayerData.create_new("Bima Pratama", 17, "Indonesia", "ST", "Right")
	pro.current_club_id = "garuda_youth_fc"
	pro.season = 1
	pro.week = 1
	var repo := TransferMarketRepository.new()
	repo.initialize_deterministic(clubs, pro, 1, 1)
	return {"repo": repo, "pro": pro, "clubs": clubs}


## Helper: deterministically trim a club down to target_total available players (keeping target_gks GKs)
func _trim_club_to(repo: TransferMarketRepository, club_id: String, target_total: int, target_gks: int) -> void:
	var gks: Array[TransferPlayerListing] = []
	var outfield: Array[TransferPlayerListing] = []
	for p in repo.get_club_players(club_id):
		if p.get_position() == "GK":
			gks.append(p)
		else:
			outfield.append(p)

	while gks.size() > target_gks:
		var drop_gk: TransferPlayerListing = gks.pop_back()
		drop_gk.is_available = false
	var target_outfield: int = maxi(0, target_total - gks.size())
	while outfield.size() > target_outfield:
		var drop_p: TransferPlayerListing = outfield.pop_back()
		if drop_p.is_career_pro and outfield.size() > 0:
			var alt: TransferPlayerListing = outfield.pop_back()
			alt.is_available = false
			outfield.append(drop_p)
		else:
			drop_p.is_available = false


func _initialize() -> void:
	print("=== PHASE 13.1 UNIT TEST SUITE: SQUADMATCHBRIDGE & SQUAD INTEGRITY ===")
	_test_squad_match_bridge()
	_test_squad_integrity_and_transfer_protection()
	print("=== PHASE 13.1 UNIT SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_squad_match_bridge() -> void:
	print("-- [1/2] SquadMatchBridge Tests --")
	var fx: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx["repo"]
	var pro: PlayerData = fx["pro"]
	var club_id: String = "garuda_youth_fc"
	var club: Dictionary = repo.get_club(club_id)

	# Snapshot canonical repo JSON before bridge calls to verify zero mutation
	var canonical_before: String = JSON.stringify(repo.to_dict())

	# 1-4: Valid career squad -> 11 starters, Career Pro ref preserved, 1 GK, valid subs
	var res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE
	)
	_assert(bool(res.get("ok", false)) and not bool(res.get("used_fallback", true)), "1. Valid career squad builds cleanly with used_fallback == false")
	var roster: TeamRoster = res.get("roster", null) as TeamRoster
	_assert(roster != null and roster.starters.size() == 11, "1b. Valid career squad produces exactly 11 starters")
	_assert(bool(roster.validate().get("ok", false)), "1c. Built TeamRoster passes TeamRoster.validate()")

	var pro_entry: TeamRoster.RosterEntry = roster.get_career_pro_entry()
	_assert(pro_entry != null and pro_entry.player_data == pro and pro_entry.player_id == TransferMarketRepository.CAREER_PRO_ID,
		"2. Career Pro canonical PlayerData reference is preserved (strict reference equality)")

	var gk_entry: TeamRoster.RosterEntry = roster.get_goalkeeper_entry()
	_assert(gk_entry != null and gk_entry.is_goalkeeper and gk_entry.position == "GK" and gk_entry.formation_slot == 0,
		"3. Correct goalkeeper is assigned to GK slot 0")

	_assert(roster.substitutes.size() == 5, "4. Valid substitutes (5) are included within bench limit")

	# 16: Building a simulation roster does not mutate canonical squad data
	var canonical_after: String = JSON.stringify(repo.to_dict())
	_assert(canonical_before == canonical_after, "16. Building simulation roster does not mutate canonical managed squad data")

	# Helper lists of valid starter & sub IDs for explicit validation tests
	var valid_starters: Array[String] = []
	for e in roster.starters:
		valid_starters.append(e.player_id)
	var valid_subs: Array[String] = []
	for s in roster.substitutes:
		valid_subs.append(s.player_id)

	# 5: Duplicate starter IDs rejected
	var dup_starters: Array[String] = valid_starters.duplicate()
	dup_starters[2] = dup_starters[1]
	var dup_s_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE, dup_starters, valid_subs
	)
	_assert(not bool(dup_s_res.get("ok", false)) and (dup_s_res["error_codes"] as Array).has(SquadMatchBridge.ERR_DUPLICATE_PLAYER_ID),
		"5. Duplicate starter player IDs are rejected with ERR_DUPLICATE_PLAYER_ID")
	_assert(not bool(dup_s_res.get("used_fallback", true)) and dup_s_res.get("roster", null) == null,
		"5b. Failed duplicate-starter career validation never invokes generic fallback")

	# 6: Duplicate starter/substitute IDs rejected
	var dup_subs: Array[String] = valid_subs.duplicate()
	dup_subs[0] = valid_starters[0]
	var dup_sub_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE, valid_starters, dup_subs
	)
	_assert(not bool(dup_sub_res.get("ok", false)) and (dup_sub_res["error_codes"] as Array).has(SquadMatchBridge.ERR_DUPLICATE_PLAYER_ID),
		"6. Duplicate starter/substitute player IDs are rejected with ERR_DUPLICATE_PLAYER_ID")

	# 7: Missing goalkeeper rejected (no GK in starting XI)
	var no_gk_starters: Array[String] = valid_starters.duplicate()
	for i in range(no_gk_starters.size()):
		if repo.get_player(no_gk_starters[i]).get_position() == "GK":
			# Swap GK starter with an outfield sub
			for sid in valid_subs:
				if repo.get_player(sid).get_position() != "GK":
					no_gk_starters[i] = sid
					break
	var no_gk_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE, no_gk_starters, []
	)
	_assert(not bool(no_gk_res.get("ok", false)) and (no_gk_res["error_codes"] as Array).has(SquadMatchBridge.ERR_NO_GOALKEEPER),
		"7. Missing goalkeeper in starting XI is rejected with ERR_NO_GOALKEEPER")

	# 8: Fewer than 11 starters rejected
	var short_starters: Array[String] = valid_starters.slice(0, 10)
	var short_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE, short_starters, []
	)
	_assert(not bool(short_res.get("ok", false)) and (short_res["error_codes"] as Array).has(SquadMatchBridge.ERR_INSUFFICIENT_PLAYERS),
		"8. Fewer than 11 starters is rejected with ERR_INSUFFICIENT_PLAYERS")

	# 9: Invalid formation rejected
	var bad_form_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "9-9-9", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE
	)
	_assert(not bool(bad_form_res.get("ok", false)) and (bad_form_res["error_codes"] as Array).has(SquadMatchBridge.ERR_INVALID_FORMATION),
		"9. Invalid formation is rejected with ERR_INVALID_FORMATION")

	# 10: Wrong club ownership rejected
	var foreign_starters: Array[String] = valid_starters.duplicate()
	foreign_starters[5] = "persibaya_united_cm1"
	var foreign_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE, foreign_starters, []
	)
	_assert(not bool(foreign_res.get("ok", false)) and (foreign_res["error_codes"] as Array).has(SquadMatchBridge.ERR_WRONG_CLUB_OWNERSHIP),
		"10. Wrong club ownership is rejected with ERR_WRONG_CLUB_OWNERSHIP")

	# 11: Missing / uninitialized career repository rejected in CAREER_FIXTURE
	var empty_repo := TransferMarketRepository.new()
	var no_repo_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, empty_repo, pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE
	)
	_assert(not bool(no_repo_res.get("ok", false)) and (no_repo_res["error_codes"] as Array).has(SquadMatchBridge.ERR_REPO_UNINITIALIZED),
		"11. Missing/uninitialized career repository is rejected with ERR_REPO_UNINITIALIZED")
	_assert(not bool(no_repo_res.get("used_fallback", true)) and no_repo_res.get("roster", null) == null,
		"13. Failed career validation never invokes generic fallback")

	# 12: Invalid Career Pro reference rejected (cloned non-canonical PlayerData)
	var fake_pro: PlayerData = PlayerData.from_dict(pro.to_dict())
	var bad_pro_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, repo, fake_pro, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE
	)
	_assert(not bool(bad_pro_res.get("ok", false)) and (bad_pro_res["error_codes"] as Array).has(SquadMatchBridge.ERR_CAREER_PRO_INVALID),
		"12. Non-canonical Career Pro PlayerData reference is rejected with ERR_CAREER_PRO_INVALID")

	# Unknown club ID rejected
	var bad_club_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, {"id": "nonexistent_fc", "name": "Ghost FC"}, "4-3-3", 1, repo, null, 5, SquadMatchBridge.MatchMode.CAREER_FIXTURE
	)
	_assert(not bool(bad_club_res.get("ok", false)) and (bad_club_res["error_codes"] as Array).has(SquadMatchBridge.ERR_CLUB_NOT_FOUND),
		"Unknown club is rejected with ERR_CLUB_NOT_FOUND")

	# 14 & 15: Exhibition mode can use generic fallback and reports used_fallback == true
	var exh_res: Dictionary = SquadMatchBridge.build_team_roster(
		0, club, "4-3-3", 1, empty_repo, pro, 5, SquadMatchBridge.MatchMode.EXHIBITION
	)
	_assert(bool(exh_res.get("ok", false)) and bool(exh_res.get("used_fallback", false)),
		"14 & 15. Exhibition mode falls back cleanly to generic TeamRoster and reports used_fallback == true")
	var exh_roster: TeamRoster = exh_res.get("roster", null) as TeamRoster
	_assert(exh_roster != null and bool(exh_roster.validate().get("ok", false)) and exh_roster.starters.size() == 11,
		"14b. Exhibition fallback roster is valid 11-starter TeamRoster")


func _test_squad_integrity_and_transfer_protection() -> void:
	print("-- [2/2] Squad Integrity & Selling-Club Protection Tests --")
	var fx: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx["repo"]
	var buyer_id: String = "garuda_youth_fc"
	var seller_id: String = "persibaya_united"

	# 1: Exactly 11 players and 1 GK is LEGAL, NOT operational
	var fx11: Dictionary = _create_fixture_repo()
	var r11: TransferMarketRepository = fx11["repo"]
	_trim_club_to(r11, seller_id, 11, 1)
	var i11: Dictionary = SquadManagementSystem.evaluate_squad_integrity(r11, seller_id)
	_assert(bool(i11["is_legal"]) and not bool(i11["is_operational"]) and int(i11["available_players"]) == 11 and int(i11["available_gks"]) == 1,
		"1. Exactly 11 players and 1 GK is LEGAL (match-eligible) but NOT operational")

	# 2: Exactly 12 players and 1 GK is OPERATIONAL (and LEGAL)
	var fx12: Dictionary = _create_fixture_repo()
	var r12: TransferMarketRepository = fx12["repo"]
	_trim_club_to(r12, seller_id, 12, 1)
	var i12: Dictionary = SquadManagementSystem.evaluate_squad_integrity(r12, seller_id)
	_assert(bool(i12["is_legal"]) and bool(i12["is_operational"]) and int(i12["available_players"]) == 12 and int(i12["available_gks"]) == 1,
		"2. Exactly 12 players and 1 GK is both LEGAL and OPERATIONAL")

	# 3: Ten players is ILLEGAL
	var fx10: Dictionary = _create_fixture_repo()
	var r10: TransferMarketRepository = fx10["repo"]
	_trim_club_to(r10, seller_id, 10, 1)
	var i10: Dictionary = SquadManagementSystem.evaluate_squad_integrity(r10, seller_id)
	_assert(not bool(i10["is_legal"]) and (i10["legal_error_codes"] as Array).has(SquadManagementSystem.ERR_INSUFFICIENT_PLAYERS),
		"3. Ten available players is ILLEGAL (ERR_INSUFFICIENT_PLAYERS)")

	# 4: Zero goalkeepers is ILLEGAL (even with 14 outfielders)
	var fx0gk: Dictionary = _create_fixture_repo()
	var r0gk: TransferMarketRepository = fx0gk["repo"]
	_trim_club_to(r0gk, seller_id, 14, 0)
	var i0gk: Dictionary = SquadManagementSystem.evaluate_squad_integrity(r0gk, seller_id)
	_assert(not bool(i0gk["is_legal"]) and (i0gk["legal_error_codes"] as Array).has(SquadManagementSystem.ERR_NO_GOALKEEPER),
		"4. Zero available goalkeepers is ILLEGAL (ERR_NO_GOALKEEPER)")

	# 5: Eleven players is rejected as a transfer selling-club state (both submit_offer and remove_transferred_player)
	var out_pid_11: String = ""
	for p in r11.get_club_players(seller_id):
		if p.is_available and p.get_position() != "GK":
			out_pid_11 = p.player_id
			break
	var offer_11: Dictionary = TransferNegotiationSystem.submit_offer(r11, buyer_id, out_pid_11, 4000, 1, 1)
	_assert(not bool(offer_11.get("ok", false)) and str(offer_11.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_SQUAD,
		"5. 11-player selling club rejects outbound transfer offer with ERR_SELLING_CLUB_MIN_SQUAD")
	var rm_11: Dictionary = SquadManagementSystem.remove_transferred_player(r11, seller_id, out_pid_11, "")
	_assert(not bool(rm_11.get("ok", false)) and str(rm_11.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_SQUAD,
		"5b. 11-player club rejects remove_transferred_player with ERR_SELLING_CLUB_MIN_SQUAD")

	# 6a: 12-player club cannot drop to 11 via sale (operational post-settlement minimum is 12!)
	var out_pid_12: String = ""
	for p in r12.get_club_players(seller_id):
		if p.is_available and p.get_position() != "GK":
			out_pid_12 = p.player_id
			break
	var offer_12_to_11: Dictionary = TransferNegotiationSystem.submit_offer(r12, buyer_id, out_pid_12, 4000, 1, 1)
	_assert(not bool(offer_12_to_11.get("ok", false)) and str(offer_12_to_11.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_SQUAD,
		"6a. 12-player selling club cannot drop to 11 via transfer (post-settlement >= 12 operational floor)")

	# 6b: 13-player club CAN sell 1 non-GK and remain operational at exactly 12 players + 1 GK!
	var fx13: Dictionary = _create_fixture_repo()
	var r13: TransferMarketRepository = fx13["repo"]
	_trim_club_to(r13, seller_id, 13, 1)
	var out_pid_13: String = ""
	var buyer_budget_13: int = int(r13.get_club(buyer_id).get("transfer_budget", 0))
	for p in r13.get_club_players(seller_id):
		if p.is_available and p.get_position() != "GK" and p.availability != TransferPlayerListing.Availability.NOT_FOR_SALE:
			var p_ask: int = TransferNegotiationSystem.compute_club_asking_price(r13, p, 1, 1)
			if p_ask <= buyer_budget_13:
				out_pid_13 = p.player_id
				break
	if out_pid_13.is_empty():
		for p in r13.get_club_players(seller_id):
			if p.is_available and p.get_position() != "GK" and p.availability != TransferPlayerListing.Availability.NOT_FOR_SALE:
				out_pid_13 = p.player_id
				break
	var ask13: int = TransferNegotiationSystem.compute_club_asking_price(r13, r13.get_player(out_pid_13), 1, 1)
	if ask13 > buyer_budget_13:
		r13.get_club(buyer_id)["transfer_budget"] = ask13 + 5000
	var b13: Dictionary = TransferNegotiationSystem.submit_offer(r13, buyer_id, out_pid_13, ask13, 1, 1)
	_assert(bool(b13.get("ok", false)), "6b. 13-player club accepts valid bid for 1 non-GK (%s)" % str(b13.get("error", "")))
	var post13: Dictionary = {}
	if bool(b13.get("ok", false)):
		var o13: TransferOfferData = b13["offer"] as TransferOfferData
		var _t13: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(r13, o13.transfer_id, 600, 2, 2, 8000, 0, 1, 1)
		var c13: Dictionary = TransferNegotiationSystem.complete_transfer(r13, o13.transfer_id, 1, 1)
		post13 = SquadManagementSystem.evaluate_squad_integrity(r13, seller_id)
		_assert(bool(c13.get("ok", false)) and bool(post13["is_operational"]) and int(post13["available_players"]) == 12,
			"6c. 13-player club sells 1 non-GK and remains OPERATIONAL at 12 players + 1 GK")

		# 11: Repeated transaction ID remains idempotent
		var replay13: Dictionary = TransferNegotiationSystem.complete_transfer(r13, o13.transfer_id, 1, 1)
		_assert(not bool(replay13.get("ok", false)) and bool(replay13.get("already_processed", false)),
			"11. Repeated completion on same transaction_id remains strictly idempotent")
	else:
		_assert(false, "6c. skipped because 6b failed")
		_assert(false, "11. skipped because 6b failed")

	# 7: Selling the ONLY goalkeeper is rejected even when club has 15 available players!
	var fx1gk: Dictionary = _create_fixture_repo()
	var r1gk: TransferMarketRepository = fx1gk["repo"]
	_trim_club_to(r1gk, seller_id, 15, 1)
	var only_gk_pid: String = ""
	for p in r1gk.get_club_players(seller_id):
		if p.is_available and p.get_position() == "GK":
			only_gk_pid = p.player_id
			break
	var gk_offer: Dictionary = TransferNegotiationSystem.submit_offer(r1gk, buyer_id, only_gk_pid, 5000, 1, 1)
	_assert(not bool(gk_offer.get("ok", false)) and str(gk_offer.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_GK,
		"7. Selling the only available goalkeeper is rejected with ERR_SELLING_CLUB_MIN_GK")

	# 8: Duplicate player registrations are NOT double-counted
	var dup_listing := TransferPlayerListing.new()
	dup_listing.player_id = only_gk_pid
	dup_listing.club_id = seller_id
	dup_listing.player_data = r1gk.get_player(only_gk_pid).player_data
	dup_listing.is_available = true
	r1gk.players_by_id["__corrupt_duplicate_key__"] = dup_listing
	var dup_int: Dictionary = SquadManagementSystem.evaluate_squad_integrity(r1gk, seller_id)
	_assert(int(dup_int["available_players"]) == 15 and int(dup_int["available_gks"]) == 1 and int(dup_int["duplicate_ids_skipped"]) == 1,
		"8. Duplicate player registrations are deduplicated and never double-counted")

	# 9: Transferred-out players are excluded from selling club count
	_assert(r13.get_player(out_pid_13).club_id == buyer_id and int(post13["available_players"]) == 12,
		"9. Transferred-out player is excluded from selling club's integrity count")

	# 10: Failed settlement leaves ALL state completely unchanged (budgets, registrations, contracts, history, tx_ids)
	var fx_fail: Dictionary = _create_fixture_repo()
	var rf: TransferMarketRepository = fx_fail["repo"]
	# Open a valid offer while seller has 16 players, then shrink seller to 12 BEFORE complete_transfer!
	var p_target: String = "persibaya_united_cb3"
	var ask_f: int = TransferNegotiationSystem.compute_club_asking_price(rf, rf.get_player(p_target), 1, 1)
	var bf: Dictionary = TransferNegotiationSystem.submit_offer(rf, buyer_id, p_target, ask_f, 1, 1)
	var of: TransferOfferData = bf["offer"] as TransferOfferData
	var _tf: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(rf, of.transfer_id, 550, 2, 2, 7000, 100, 1, 1)
	# Now drop seller to 12 available players while keeping p_target available -> completing transfer would drop seller to 11!
	_trim_club_to(rf, seller_id, 12, 1)
	rf.get_player(p_target).is_available = true
	# Ensure exact 12 available players including p_target
	var avail_now: Array[TransferPlayerListing] = []
	for lp in rf.get_club_players(seller_id):
		if lp.is_available:
			avail_now.append(lp)
	while avail_now.size() > 12:
		for lp in avail_now:
			if lp.player_id != p_target and lp.get_position() != "GK":
				lp.is_available = false
				avail_now.erase(lp)
				break

	var buyer_b0: int = int(rf.get_club(buyer_id)["transfer_budget"])
	var seller_b0: int = int(rf.get_club(seller_id)["transfer_budget"])
	var hist_0: int = rf.transfer_history.size()
	var tx_0: int = rf.processed_tx_ids.size()
	var old_cid: String = rf.get_active_contract(p_target).contract_id

	var fail_complete: Dictionary = TransferNegotiationSystem.complete_transfer(rf, of.transfer_id, 1, 1)
	_assert(not bool(fail_complete.get("ok", false)) and str(fail_complete.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_SQUAD,
		"10a. Late complete_transfer violating selling-club minimum is rejected with ERR_SELLING_CLUB_MIN_SQUAD")
	_assert(int(rf.get_club(buyer_id)["transfer_budget"]) == buyer_b0 and int(rf.get_club(seller_id)["transfer_budget"]) == seller_b0,
		"10b. Failed settlement leaves both clubs' budgets unchanged")
	_assert(rf.get_player(p_target).club_id == seller_id and rf.get_active_contract(p_target).contract_id == old_cid,
		"10c. Failed settlement leaves player registration and active contract unchanged")
	_assert(rf.transfer_history.size() == hist_0 and rf.processed_tx_ids.size() == tx_0,
		"10d. Failed settlement writes zero transfer history and zero processed_tx_ids")

	# 12: Every player-removal path respects squad integrity (remove_transferred_player for GK)
	var rm_gk_fail: Dictionary = SquadManagementSystem.remove_transferred_player(r1gk, seller_id, only_gk_pid, "")
	_assert(not bool(rm_gk_fail.get("ok", false)) and str(rm_gk_fail.get("error_code", "")) == SquadManagementSystem.ERR_SELLING_CLUB_MIN_GK,
		"12. remove_transferred_player rejects removing club's only goalkeeper with ERR_SELLING_CLUB_MIN_GK")
