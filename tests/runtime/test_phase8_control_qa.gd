extends Node

## Phase 8 Live OpenGL Visual QA & 11v11 Integration Test Suite.
## Verifies unified player control, manual/directional/auto switching,
## AI<->User handoff, Career Pro dismissal handoff, Spectator Mode,
## set-piece taker cycling & aiming reticle, TouchControls SWITCH button,
## HUD feedback, and 300-frame 11v11 performance budget with live screenshots.

const SCREENSHOT_DIR := "C:/Users/LENOVO/.gemini/antigravity/brain/70a2035b-58d4-4ead-a5db-309fa2207e0a/phase8_screenshots"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _match_scene: Node = null


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SCREENSHOT_DIR)
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		print("  [FAIL] %s" % msg)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _snap(filename: String) -> void:
	await _wait_frames(3)
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(SCREENSHOT_DIR + "/" + filename)


func _run_all() -> void:
	print("=== PHASE 8 LIVE QA: UNIFIED PLAYER CONTROL & SWITCHING ===")
	CareerManager.start_new_career("Bima Pratama", 17, "Indonesia", "ST", "Right")
	var packed: PackedScene = load("res://scenes/match/football_match.tscn") as PackedScene
	_match_scene = packed.instantiate()
	get_tree().root.add_child(_match_scene)
	await _wait_frames(6)

	var ball: MatchBall = _match_scene.get_node("MatchBall") as MatchBall
	var mi: MatchInput = _match_scene.get_node("MatchInput") as MatchInput
	var ai_ctrl: MatchAIController = _match_scene.get_node("MatchAIController") as MatchAIController
	var ctrl_mgr: PlayerControlManager = _match_scene.call("get_control_manager") as PlayerControlManager
	var ctrl_hud: PlayerControlHUD = _match_scene.call("get_control_hud") as PlayerControlHUD
	var touch_ui: Control = _match_scene.get_node("HUDLayer/HUDRoot/TouchControls") as Control
	var rc: MatchRestartController = _match_scene.call("get_restart_controller") as MatchRestartController
	var rules: MatchRulesSystem = _match_scene.call("get_rules_system") as MatchRulesSystem
	var home_players: Array = _match_scene.get("_home_players")
	var away_players: Array = _match_scene.get("_away_players")
	var all_players: Array = _match_scene.get("_all_players")

	# Enter PLAYING cleanly
	_match_scene.set("_phase_timer", 0.01)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING and ball.is_active, "11v11 Match enters PLAYING with 22 active players")

	# 1. INITIAL SELECTION & HUD VERIFICATION
	var pro: MatchFootballer = ctrl_mgr.career_pro_player as MatchFootballer
	_check(pro != null and ctrl_mgr.controlled_player == pro and pro.is_user_controlled, "Initial selection activates Career Pro (Bima Pratama)")
	_check(PlayerControlResolver.count_user_controlled(all_players) == 1, "Strict mutual exclusion: 1 user-controlled player on kickoff")
	_check(ctrl_hud != null and ctrl_hud.visible, "PlayerControlHUD is visible and bound")
	await _snap("01_initial_career_pro_hud.png")

	# 2. MANUAL NEAREST SWITCH (Q / Tab / Virtual Switch)
	var near_mate: MatchFootballer = home_players[7] as MatchFootballer
	pro.global_position = Vector2(960, 800)
	near_mate.global_position = Vector2(1310, 800)
	ball.release_owner()
	ball.global_position = Vector2(1335, 800)
	ball.velocity = Vector2.ZERO
	ctrl_mgr.switching.reset()
	mi.set_virtual_move(Vector2.ZERO)
	mi.trigger_virtual_switch()
	await _wait_physics(3)
	_check(ctrl_mgr.controlled_player != pro and ctrl_mgr.controlled_player != null, "Manual switch transfers control to nearest eligible teammate")
	_check(not pro.is_user_controlled and (ctrl_mgr.controlled_player as MatchFootballer).is_user_controlled, "User->AI and AI->User handoff updates flags cleanly")
	_check(PlayerControlResolver.count_user_controlled(all_players) == 1, "Mutual exclusion preserved after manual switch")
	await _snap("02_manual_nearest_switch.png")

	# 3. DIRECTIONAL MANUAL SWITCH
	var cur_p: MatchFootballer = ctrl_mgr.controlled_player as MatchFootballer
	var north_mate: MatchFootballer = null
	for hp in home_players:
		var fb: MatchFootballer = hp as MatchFootballer
		if fb != cur_p and not fb.is_goalkeeper and fb != pro:
			north_mate = fb
			break
	cur_p.global_position = Vector2(1240, 840)
	north_mate.global_position = Vector2(1245, 580)
	ctrl_mgr.switching.reset()
	mi.set_virtual_move(Vector2(0.0, -1.0))
	mi.trigger_virtual_switch()
	await _wait_physics(3)
	mi.set_virtual_move(Vector2.ZERO)
	_check(ctrl_mgr.controlled_player == north_mate, "Directional switch UP selects north teammate accurately")
	await _snap("03_directional_switch.png")

	# 4. AUTOMATIC PASS-RECEIVER SWITCH
	var passer: MatchFootballer = pro
	var recv: MatchFootballer = home_players[8] as MatchFootballer
	if recv == passer:
		recv = home_players[7] as MatchFootballer
	passer.global_position = Vector2(1080, 800)
	passer.facing_dir = Vector2.RIGHT
	recv.global_position = Vector2(1360, 800)
	recv.velocity = Vector2.ZERO
	# Move other home players slightly out of pass ray
	for hp in home_players:
		var fb: MatchFootballer = hp as MatchFootballer
		if fb != passer and fb != recv and not fb.is_goalkeeper:
			fb.global_position = Vector2(720, 520 + (fb.formation_slot * 45.0))
	ctrl_mgr.switching.reset()
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, passer, ai_ctrl, 0.0)
	ctrl_mgr.controlled_player = passer
	_match_scene.call("_sync_controlled_player_state")
	ball.set_owner_player(passer, true)
	mi.set_virtual_move(Vector2.RIGHT)
	mi.trigger_virtual_pass(0.15)
	await _wait_physics(3)
	mi.set_virtual_move(Vector2.ZERO)
	_check(ctrl_mgr.controlled_player == recv, "Passing automatically switches control to receiving teammate")
	await _snap("04_auto_pass_receiver_switch.png")

	# 5. AUTOMATIC DEFENSIVE SWITCH
	var opp_carrier: MatchFootballer = away_players[9] as MatchFootballer
	var def_cb: MatchFootballer = home_players[2] as MatchFootballer
	pro.global_position = Vector2(1680, 800)
	def_cb.global_position = Vector2(690, 800)
	opp_carrier.global_position = Vector2(780, 800)
	for hp in home_players:
		var fb: MatchFootballer = hp as MatchFootballer
		if fb != pro and fb != def_cb and not fb.is_goalkeeper:
			fb.global_position = Vector2(1500, 420 + fb.formation_slot * 60.0)
	ctrl_mgr.switching.reset()
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, ai_ctrl, 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	ball.steal_lock_timer = 0.0
	ball.global_position = opp_carrier.global_position
	ball.velocity = Vector2.ZERO
	ball.height = 0.0
	ball.set_owner_player(opp_carrier, true)
	await _wait_physics(4)
	_check(ctrl_mgr.controlled_player == def_cb, "Defensive auto-switch hands control to closest goal-side defender")
	await _snap("05_auto_defensive_switch.png")

	# 6. FREE-KICK INTERACTIVE AIMING RETICLE & EXECUTION
	_match_scene.call("_enter_set_piece_stoppage", "direct_free_kick", 0, Vector2(1820, 760), "FREE KICK!", "Aim with Move + Shoot/Pass")
	await _wait_physics(2)
	var fk_aim_0: Vector2 = rc.get_active_aim_dir()
	mi.set_virtual_move(Vector2(0.85, 0.52))
	await _wait_physics(10)
	mi.set_virtual_move(Vector2.ZERO)
	var fk_aim_1: Vector2 = rc.get_active_aim_dir()
	_check(ctrl_mgr.set_piece_aim_active and fk_aim_1.distance_to(fk_aim_0) > 0.05, "Free-kick interactive aiming updates restart aim vector live")
	await _snap("06_free_kick_aim_reticle.png")
	mi.trigger_virtual_shoot(0.65)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING and not ctrl_mgr.set_piece_aim_active, "Free-kick execution resumes PLAYING and clears aiming reticle")

	# 7. PENALTY TAKER CYCLING & AIMING
	_match_scene.call("_enter_set_piece_stoppage", "penalty", 0, PitchGeometry.RIGHT_PENALTY_SPOT, "PENALTY KICK!", "Q: Switch Taker | Move: Aim")
	await _wait_physics(2)
	var pen_taker_1: Node = rc.get_active_taker()
	ctrl_mgr.switching.reset()
	mi.trigger_virtual_switch()
	await _wait_physics(3)
	var pen_taker_2: Node = rc.get_active_taker()
	_check(pen_taker_2 != null and pen_taker_2 != pen_taker_1 and ctrl_mgr.controlled_player == pen_taker_2, "Penalty taker cycling switches taker cleanly during stoppage")
	mi.set_virtual_move(Vector2(0.0, -1.0))
	await _wait_physics(8)
	mi.set_virtual_move(Vector2.ZERO)
	_check(rc.get_active_aim_dir().y < -0.05, "Penalty interactive aiming steers shot toward upper corner")
	await _snap("07_penalty_taker_and_aim.png")
	mi.trigger_virtual_shoot(0.70)
	await _wait_physics(4)
	_check(MatchManager.state == MatchManager.MatchState.PLAYING, "Penalty kick executes and resumes live match")

	# 8. ANDROID TOUCH CONTROLS SWITCH BUTTON & LAYOUT
	touch_ui.visible = true
	await _wait_frames(3)
	var sw_btn: Button = touch_ui.get_node_or_null("SwitchMargin/SwitchBtn") as Button
	_check(sw_btn != null and sw_btn.visible, "TouchControls displays accessible SWITCH button")
	var before_touch_ctrl: Node = ctrl_mgr.controlled_player
	ctrl_mgr.switching.reset()
	sw_btn.pressed.emit()
	await _wait_physics(3)
	_check(ctrl_mgr.controlled_player != before_touch_ctrl and ctrl_mgr.controlled_player != null, "TouchControls SWITCH button triggers live player switch via MatchInput")
	await _snap("08_touch_controls_switch_btn.png")
	touch_ui.visible = false

	# 9. CAREER PRO RED-CARD DISMISSAL -> AUTOMATIC TEAMMATE HANDOFF
	var career_xp_before: int = CareerManager.player.xp
	ctrl_mgr.resolver.assign_control(home_players, ctrl_mgr.controlled_player, pro, ai_ctrl, 0.0)
	ctrl_mgr.controlled_player = pro
	_match_scene.call("_sync_controlled_player_state")
	var ref_sys: RefereeSystem = _match_scene.call("get_referee_system") as RefereeSystem
	ref_sys.apply_player_dismissal(pro, all_players, home_players, away_players)
	ctrl_mgr.handle_player_dismissed(pro, home_players, ball.global_position, ball.velocity, ball.owner_player, ai_ctrl)
	_match_scene.call("_sync_controlled_player_state")
	await _wait_physics(4)
	_check(pro.is_dismissed and not pro.is_user_controlled, "Dismissed Career Pro loses control immediately")
	_check(ctrl_mgr.controlled_player != null and ctrl_mgr.controlled_player != pro and not ctrl_mgr.is_spectator_mode, "Career Pro red card automatically hands control to an eligible teammate")
	_check(CareerManager.player.xp == career_xp_before and all_players.size() == 21, "Career Pro dismissal preserves Career PlayerData and never spawns a replacement")
	await _snap("09_career_pro_red_card_handoff.png")

	# 10. FULL 11v11 300-FRAME STABILITY & PERFORMANCE BENCHMARK (BEFORE SPECTATOR MODE)
	var ctrl_usec_sum: int = 0
	var ai_usec_sum: int = 0
	var max_ctrl_usec: int = 0
	var sim_frames: int = 300
	var t_bench_0: int = Time.get_ticks_usec()
	for f in range(sim_frames):
		if f % 45 == 10:
			mi.trigger_virtual_switch()
		await _wait_physics(1)
		if MatchManager.state == MatchManager.MatchState.SET_PIECE and rc.is_waiting_restart:
			mi.trigger_virtual_pass(0.2)
		var cu: int = int(_match_scene.call("get_last_control_usec"))
		ctrl_usec_sum += cu
		if cu > max_ctrl_usec:
			max_ctrl_usec = cu
		ai_usec_sum += int(_match_scene.call("get_last_ai_usec"))
		# Guarantee invariant on every single frame
		var cnt: int = PlayerControlResolver.count_user_controlled(all_players)
		if cnt > 1:
			_check(false, "INVARIANT VIOLATED: >1 user controlled player on frame %d (count=%d)" % [f, cnt])
			break
	var bench_ms: float = float(Time.get_ticks_usec() - t_bench_0) / 1000.0
	var avg_ctrl_usec: float = float(ctrl_usec_sum) / float(sim_frames)
	var avg_ai_usec: float = float(ai_usec_sum) / float(sim_frames)
	print("  [BENCH] 300-frame live match: wall=%.1f ms | Control avg=%.1f us (max=%d us) | AI avg=%.1f us" % [bench_ms, avg_ctrl_usec, max_ctrl_usec, avg_ai_usec])
	_check(avg_ctrl_usec < 500.0, "300-frame live PlayerControlManager avg %.1f us within performance budget (<500 us)" % avg_ctrl_usec)
	_check(PlayerControlResolver.count_user_controlled(all_players) <= 1, "Mutual exclusion invariant held across all 300 live frames")

	# 11. SPECTATOR MODE WHEN NO ELIGIBLE TEAMMATES REMAIN
	var remaining_home: Array = home_players.duplicate()
	for hp in remaining_home:
		var fb: MatchFootballer = hp as MatchFootballer
		if fb != null and is_instance_valid(fb) and not fb.is_dismissed:
			ref_sys.apply_player_dismissal(fb, all_players, home_players, away_players)
			ctrl_mgr.handle_player_dismissed(fb, home_players, ball.global_position, ball.velocity, ball.owner_player, ai_ctrl)
	_match_scene.call("_sync_controlled_player_state")
	await _wait_physics(6)
	_check(ctrl_mgr.is_spectator_mode and ctrl_mgr.controlled_player == null, "Match enters Spectator / Match-Watch Mode when zero eligible home players remain")
	_check(PlayerControlResolver.count_user_controlled(all_players) == 0, "Zero user-controlled players in Spectator Mode")
	var hud_st: Dictionary = ctrl_mgr.get_hud_state()
	_check(bool(hud_st.get("is_spectator_mode", false)), "PlayerControlHUD reflects Spectator Mode cleanly")
	await _snap("10_spectator_mode_match_watch.png")

	# Clean teardown
	if is_instance_valid(_match_scene):
		_match_scene.queue_free()
	await _wait_frames(4)

	print("=== PHASE 8 LIVE QA SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for fail_msg in _failures:
			print("  FAILURE: %s" % fail_msg)
		get_tree().quit(1)
	else:
		get_tree().quit(0)
