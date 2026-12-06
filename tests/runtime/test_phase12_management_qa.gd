extends Node

## Phase 12 Live OpenGL E2E & Visual QA Suite
## Tests Transfer Market, Multi-Stage Negotiations, Squad Management, Contracts,
## Live CareerDashboard UI views + screenshots, SaveManager v1 compatibility
## (round-trip, legacy v1, corrupt .bak recovery, future version rejection),
## and Active-Match safety lock.

const SHOT_DIR: String = "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase12_screenshots"

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	call_deferred("_run_all")


func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _capture_shot(filename: String) -> void:
	await _wait_frames(4)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		var out_path: String = "%s/%s" % [SHOT_DIR, filename]
		var err: int = img.save_png(out_path)
		_assert(err == OK, "Saved screenshot %s" % filename)
	else:
		_assert(false, "Viewport image available for %s" % filename)


func _run_all() -> void:
	print("=== PHASE 12 LIVE OPENGL E2E & VISUAL QA ===")

	# Detach onto root so change_scene_to_file() does not free this QA driver
	var tree: SceneTree = get_tree()
	var root: Window = tree.root
	if get_parent() != root:
		reparent(root)
	if tree.current_scene == self:
		tree.current_scene = null

	# 1. Start fresh career & open CareerDashboard
	var p: PlayerData = CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")
	_assert(p != null and CareerManager.management_repo.is_initialized, "Career started and Phase 12 management repo initialized")
	var start_squad_size: int = CareerManager.get_squad_overview().get("squad_size", 0)
	_assert(start_squad_size == 16, "Starter club begins with 16 players")

	tree.change_scene_to_file("res://scenes/career/career_dashboard.tscn")
	await _wait_frames(6)
	var dash: Control = tree.current_scene as Control
	_assert(dash != null, "CareerDashboard loaded cleanly")

	# Verify all existing Phase 1-10 sidebar paths remain intact + 4 new Phase 12 tabs exist
	var btn_transfers: Button = dash.get_node_or_null("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/TransfersBtn") as Button
	var btn_negotiations: Button = dash.get_node_or_null("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/NegotiationsBtn") as Button
	var btn_contracts: Button = dash.get_node_or_null("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/ContractsBtn") as Button
	var btn_squad: Button = dash.get_node_or_null("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/SquadBtn") as Button
	_assert(btn_transfers != null and btn_negotiations != null and btn_contracts != null and btn_squad != null, "All 4 Phase 12 navigation buttons present in CareerDashboard")
	_assert(dash.get_node_or_null("Margin/RootVBox/BodyHBox/NavPanel/NavVBox/ProfileBtn") != null, "Existing ProfileBtn path preserved")
	_assert(dash.get_node_or_null("Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/ProfileView") != null, "Existing ProfileView path preserved")

	# 2. TRANSFER MARKET TAB: Filter, select target, submit mid-range offer -> COUNTER_OFFER
	btn_transfers.pressed.emit()
	await _wait_frames(4)
	var market_view: TransferMarketView = dash.get_node_or_null("Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/TransferMarketView") as TransferMarketView
	_assert(market_view != null and market_view.visible, "TransferMarketView visible after clicking TRANSFERS")

	var target_pid: String = "persibaya_united_cb3"
	var asking: int = CareerManager.get_player_asking_price(target_pid)
	var mid_bid: int = maxi(500, int(round((float(asking) * 0.78) / 50.0)) * 50)
	market_view.select_player_by_id(target_pid)
	var offer_spin: SpinBox = market_view.find_child("OfferFeeSpin", true, false) as SpinBox
	var submit_btn: Button = market_view.find_child("SubmitOfferBtn", true, false) as Button
	_assert(offer_spin != null and submit_btn != null, "Transfer market offer controls present")
	offer_spin.value = mid_bid
	submit_btn.pressed.emit()
	await _wait_frames(4)

	var offers_after_bid: Array[TransferOfferData] = CareerManager.get_club_offers(false)
	_assert(offers_after_bid.size() == 1, "Submitting offer via UI created 1 active negotiation")
	var active_offer: TransferOfferData = offers_after_bid[0]
	_assert(active_offer.status == TransferOfferData.OfferStatus.COUNTER_OFFER, "Mid-range UI bid triggered COUNTER_OFFER")
	await _capture_shot("01_transfer_market.png")

	# 3. NEGOTIATIONS TAB: Accept counter -> propose personal terms -> screenshot -> complete transfer
	var open_neg_btn: Button = market_view.find_child("OpenNegotiationsBtn", true, false) as Button
	_assert(open_neg_btn != null and open_neg_btn.visible, "Open Negotiations shortcut button visible after offer")
	open_neg_btn.pressed.emit()
	await _wait_frames(4)

	var neg_view: NegotiationsView = dash.get_node_or_null("Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/NegotiationsView") as NegotiationsView
	_assert(neg_view != null and neg_view.visible, "NegotiationsView opened and visible")

	var acc_btn: Button = neg_view.find_child("AcceptCounterBtn", true, false) as Button
	_assert(acc_btn != null and acc_btn.visible, "Accept Counter button visible for COUNTER_OFFER")
	acc_btn.pressed.emit()
	await _wait_frames(4)
	_assert(active_offer.status == TransferOfferData.OfferStatus.ACCEPTED, "Accepting counter via UI moved offer to ACCEPTED")

	var propose_btn: Button = neg_view.find_child("ProposeTermsBtn", true, false) as Button
	var complete_btn: Button = neg_view.find_child("CompleteTransferBtn", true, false) as Button
	var wage_spin: SpinBox = neg_view.find_child("NegWageSpin", true, false) as SpinBox
	_assert(propose_btn != null and complete_btn != null and wage_spin != null, "Stage 2 personal contract controls present")
	wage_spin.value = maxi(420, int(wage_spin.value) + 80)
	propose_btn.pressed.emit()
	await _wait_frames(4)
	_assert(bool(active_offer.proposed_contract.get("player_accepted", false)), "Player accepted personal contract terms via UI")
	_assert(not complete_btn.disabled, "Complete Transfer button enabled once player agrees")
	await _capture_shot("02_negotiations.png")

	var budget_before: int = int(CareerManager.get_current_club_finances()["transfer_budget"])
	complete_btn.pressed.emit()
	await _wait_frames(4)
	_assert(active_offer.status == TransferOfferData.OfferStatus.COMPLETED, "Transfer completed via UI button")
	_assert(int(CareerManager.get_current_club_finances()["transfer_budget"]) < budget_before, "Club transfer budget deducted after transfer completion")
	_assert(int(CareerManager.get_squad_overview()["squad_size"]) == start_squad_size + 1, "New signing registered in squad (+1 size)")

	# 4. SQUAD MANAGEMENT TAB: Verify new signing, assign role, promote youth, toggle transfer list
	btn_squad.pressed.emit()
	await _wait_frames(4)
	var squad_view: SquadManagementView = dash.get_node_or_null("Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/SquadManagementView") as SquadManagementView
	_assert(squad_view != null and squad_view.visible, "SquadManagementView visible after clicking SQUAD")

	var prom_res: Dictionary = CareerManager.promote_squad_youth("garuda_youth_fc_lw2")
	_assert(bool(prom_res.get("ok", false)), "Youth player promoted via CareerManager facade")
	var role_res: Dictionary = CareerManager.assign_player_squad_role(target_pid, TransferPlayerListing.SquadRole.IMPORTANT_PLAYER)
	_assert(bool(role_res.get("ok", false)), "New signing assigned Important Player role")
	var list_res: Dictionary = CareerManager.toggle_player_transfer_list("garuda_youth_fc_cm2", true)
	_assert(bool(list_res.get("ok", false)), "Squad player added to transfer list")
	squad_view.refresh()
	await _capture_shot("03_squad_management.png")

	# 5. CONTRACTS TAB: Inspect expiring alerts & renew contract via UI
	btn_contracts.pressed.emit()
	await _wait_frames(4)
	var contracts_view: ContractsView = dash.get_node_or_null("Margin/RootVBox/BodyHBox/ContentPanel/ContentStack/ContractsView") as ContractsView
	_assert(contracts_view != null and contracts_view.visible, "ContractsView visible after clicking CONTRACTS")

	var exp_before: int = CareerManager.get_expiring_contract_alerts().size()
	_assert(exp_before == 2, "Club initially shows 2 expiring contract alerts")
	var exp_btn: Button = contracts_view.find_child("ExpiringContractsBtn", true, false) as Button
	exp_btn.pressed.emit()
	await _wait_frames(3)
	var renew_wage_spin: SpinBox = contracts_view.find_child("RenewWageSpin", true, false) as SpinBox
	var renew_btn: Button = contracts_view.find_child("ProposeRenewalBtn", true, false) as Button
	renew_wage_spin.value = maxi(350, int(renew_wage_spin.value) + 60)
	renew_btn.pressed.emit()
	await _wait_frames(4)
	_assert(CareerManager.get_expiring_contract_alerts().size() == exp_before - 1, "Renewing expiring contract via UI resolves expiring alert")
	await _capture_shot("04_contracts.png")

	# 6. LIVE DISK PERSISTENCE, LEGACY V1, CORRUPT BACKUP & FUTURE VERSION TESTS
	var saved_budget: int = int(CareerManager.get_current_club_finances()["transfer_budget"])
	var save_res: Dictionary = CareerManager.save_current_career()
	_assert(bool(save_res.get("ok", false)), "CareerManager saved full career + Phase 12 club_management to disk")

	# Reset in-memory repo and reload from disk
	CareerManager.management_repo.clear()
	var load_res: Dictionary = CareerManager.load_saved_career()
	_assert(bool(load_res.get("ok", false)), "CareerManager reloaded Phase 12 career from disk cleanly")
	_assert(int(CareerManager.get_current_club_finances()["transfer_budget"]) == saved_budget, "Club transfer budget persisted across live disk reload")
	_assert(int(CareerManager.get_squad_overview()["squad_size"]) == start_squad_size + 1, "Signed player persisted in squad across live disk reload")
	_assert(CareerManager.management_repo.get_player(target_pid).club_id == "garuda_youth_fc", "Transferred player club_id persisted across reload")

	# Idempotency after live disk reload
	var dup_tx_res: Dictionary = CareerManager.complete_transfer_deal(active_offer.transfer_id)
	_assert(not bool(dup_tx_res.get("ok", false)) and bool(dup_tx_res.get("already_processed", false)), "Duplicate transfer completion blocked after live disk reload")

	# Legacy pre-Phase-12 v1 save (no club_management key)
	var legacy_path: String = "user://test_p12_legacy.json"
	var legacy_save: Dictionary = SaveManager.save_career(CareerManager.player, legacy_path, {})
	_assert(bool(legacy_save.get("ok", false)), "Wrote legacy v1 save without club_management")
	var legacy_load: Dictionary = SaveManager.load_career(legacy_path)
	_assert(bool(legacy_load.get("ok", false)) and (legacy_load.get("club_management", {}) as Dictionary).is_empty(), "Legacy v1 save loads cleanly with empty club_management")
	SaveManager.delete_save(legacy_path)

	# Future save_version = 99 rejection
	var future_path: String = "user://test_p12_future.json"
	var f_file: FileAccess = FileAccess.open(future_path, FileAccess.WRITE)
	f_file.store_string('{"save_version": 99, "player": {}}')
	f_file.close()
	var future_load: Dictionary = SaveManager.load_career(future_path)
	_assert(not bool(future_load.get("ok", false)), "Future save_version = 99 save rejected safely")
	SaveManager.delete_save(future_path)

	# Corrupt primary save + valid .bak backup recovery
	var backup_save_ok: Dictionary = CareerManager.save_current_career()
	_assert(bool(backup_save_ok.get("ok", false)) and FileAccess.file_exists(SaveManager.BACKUP_PATH), "Backup .bak file exists for recovery test")
	var corrupt_f: FileAccess = FileAccess.open(SaveManager.SAVE_PATH, FileAccess.WRITE)
	corrupt_f.store_string("{CORRUPTED JSON !!!")
	corrupt_f.close()
	var rec_load: Dictionary = CareerManager.load_saved_career()
	_assert(bool(rec_load.get("ok", false)) and bool(rec_load.get("recovered_from_backup", false)), "Corrupted primary save recovered cleanly from .bak backup")
	# Restore clean primary save after backup recovery test
	CareerManager.save_current_career()

	# 7. ACTIVE-MATCH SAFETY LOCK
	MatchManager.set_state(MatchManager.MatchState.PLAYING)
	_assert(CareerManager.is_match_active(), "CareerManager detects active match state")
	_assert(not bool(CareerManager.submit_transfer_offer("persibaya_united_cm2", 3000).get("ok", false)), "Live active-match lock blocks transfer offer")
	_assert(not bool(CareerManager.renew_player_contract(target_pid, 400, 2, 2, 6000, 0).get("ok", false)), "Live active-match lock blocks contract renewal")
	_assert(not bool(CareerManager.assign_player_squad_role(target_pid, 0).get("ok", false)), "Live active-match lock blocks role assignment")
	_assert(not bool(CareerManager.toggle_player_transfer_list(target_pid, true).get("ok", false)), "Live active-match lock blocks transfer listing")
	MatchManager.reset_match()
	_assert(not CareerManager.is_match_active(), "Match lock releases cleanly after reset_match()")

	print("=== PHASE 12 LIVE QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	queue_free()
	tree.quit(0 if _failed == 0 else 1)
