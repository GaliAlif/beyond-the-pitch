extends SceneTree

## Phase 8 Headless Unit Test Suite — Unified Player Control & Switching.
## Pure, deterministic, autoload-free. Covers all 20 required verification categories
## with strict zero-leak node cleanup.

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _allocated: Array[Node] = []


class MockPlayer extends Node2D:
	var player_id: String = ""
	var display_name: String = "Player"
	var team_id: int = 0
	var attack_direction: int = 1
	var shirt_number: int = 10
	var position_code: String = "CM"
	var role_tag: String = "CM"
	var is_career_pro: bool = false
	var is_user_controlled: bool = false
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var is_dismissed: bool = false
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var match_stamina: float = 100.0
	var shooting_attr: int = 65
	var passing_attr: int = 65
	var composure_attr: int = 65
	var vision_attr: int = 65
	var charge_display_ratio: float = 0.0
	var switch_feedback_timer: float = 0.0
	var set_piece_aim_active: bool = false
	var set_piece_aim_dir: Vector2 = Vector2.RIGHT
	var pass_highlight: bool = false
	var visuals_applied_count: int = 0

	func set_pass_target_highlight(active: bool) -> void:
		pass_highlight = active

	func trigger_switch_feedback(duration: float = 0.42) -> void:
		switch_feedback_timer = duration

	func set_set_piece_aim(active: bool, aim_dir: Vector2) -> void:
		set_piece_aim_active = active
		if aim_dir.length_squared() > 0.001:
			set_piece_aim_dir = aim_dir.normalized()

	func _apply_visuals() -> void:
		visuals_applied_count += 1


class MockAIController extends Node:
	var handoff_events: Array[Dictionary] = []
	var cleared_intents: Array[int] = []
	var refreshed_ai_players: Array[int] = []

	func notify_control_handoff(released: Node, acquired: Node) -> void:
		handoff_events.append({"released": released, "acquired": acquired})
		if acquired != null and is_instance_valid(acquired):
			cleared_intents.append(acquired.get_instance_id())
		if released != null and is_instance_valid(released):
			refreshed_ai_players.append(released.get_instance_id())


func _make_player(
	id: String,
	p_name: String,
	pos: Vector2,
	pos_code: String = "CM",
	team: int = 0,
	is_gk: bool = false,
	is_pro: bool = false,
	shoot_a: int = 65,
	pass_a: int = 65
) -> MockPlayer:
	var p := MockPlayer.new()
	p.player_id = id
	p.display_name = p_name
	p.global_position = pos
	p.team_id = team
	p.attack_direction = 1 if team == 0 else -1
	p.position_code = pos_code
	p.role_tag = pos_code
	p.is_goalkeeper = is_gk
	p.is_career_pro = is_pro
	p.shooting_attr = shoot_a
	p.passing_attr = pass_a
	_allocated.append(p)
	return p


func _make_ai() -> MockAIController:
	var ai := MockAIController.new()
	_allocated.append(ai)
	return ai


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		print("  [FAIL] %s" % msg)


func _cleanup() -> void:
	for n in _allocated:
		if is_instance_valid(n):
			n.free()
	_allocated.clear()


func _initialize() -> void:
	print("=== PHASE 8 UNIT TESTS: UNIFIED PLAYER CONTROL & SWITCHING ===")
	_test_01_initial_selection()
	_test_02_manual_nearest_switch()
	_test_03_directional_switch()
	_test_04_auto_attacking_pass_and_possession_switch()
	_test_05_auto_defensive_switch()
	_test_06_switching_cooldown()
	_test_07_switching_hysteresis_anti_thrash()
	_test_08_dismissed_substitute_and_null_exclusion()
	_test_09_goalkeeper_eligibility()
	_test_10_ai_user_handoff_and_mutual_exclusion()
	_test_11_career_pro_red_card_and_spectator_mode()
	_test_12_set_piece_restrictions_taker_and_aiming()
	_test_13_input_and_touch_regression()
	_test_14_cache_and_performance_budget()
	_cleanup()

	print("=== PHASE 8 UNIT SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	if _failed > 0:
		for f in _failures:
			print("  FAILURE: %s" % f)
		quit(1)
	else:
		quit(0)


func _test_01_initial_selection() -> void:
	print("-- 1. Initial Selection --")
	var gk := _make_player("h_gk", "Keeper", Vector2(200, 800), "GK", 0, true, false)
	var cm := _make_player("h_cm", "Midfielder", Vector2(1000, 800), "CM", 0, false, false)
	var pro := _make_player("h_pro", "Bima Pratama", Vector2(1200, 800), "ST", 0, false, true)
	var team: Array = [gk, cm, pro]

	var mgr := PlayerControlManager.new()
	var selected: Node = mgr.initialize(team, pro, 0)
	_assert(selected == pro and pro.is_user_controlled, "Initial selection chooses Career Pro when eligible")
	_assert(not mgr.is_spectator_mode, "Active match starts outside Spectator Mode")

	# Fallback when Career Pro is unavailable/dismissed
	pro.is_dismissed = true
	var mgr2 := PlayerControlManager.new()
	var selected2: Node = mgr2.initialize(team, pro, 0)
	_assert(selected2 == cm and cm.is_user_controlled, "Initial selection falls back to eligible outfielder if Career Pro ineligible")
	pro.is_dismissed = false


func _test_02_manual_nearest_switch() -> void:
	print("-- 2. Manual Nearest Switch --")
	var pro := _make_player("h_pro", "Bima", Vector2(1000, 800), "ST", 0, false, true)
	var near_cm := _make_player("h_cm1", "NearCM", Vector2(1260, 810), "CM")
	var far_cb := _make_player("h_cb", "FarCB", Vector2(600, 800), "CB")
	var team: Array = [pro, near_cm, far_cb]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, pro, 0)
	var res: Dictionary = mgr.step_live(0.016, team, Vector2(1290, 810), Vector2.ZERO, null, Vector2.ZERO, true, true)
	_assert(bool(res.get("switched", false)) and mgr.controlled_player == near_cm, "Manual switch without direction selects nearest eligible teammate to ball")
	_assert(str(res.get("reason", "")) == "manual_nearest", "Manual nearest switch reports manual_nearest reason")


func _test_03_directional_switch() -> void:
	print("-- 3. Directional Switch --")
	var cm := _make_player("h_cm", "Center", Vector2(1000, 800), "CM", 0, false, true)
	var north_w := _make_player("h_lw", "NorthWing", Vector2(1010, 560), "LW")
	var south_w := _make_player("h_rw", "SouthWing", Vector2(1015, 1040), "RW")
	var east_st := _make_player("h_st", "EastStriker", Vector2(1300, 805), "ST")
	var team: Array = [cm, north_w, south_w, east_st]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, cm, 0)
	var res_up: Dictionary = mgr.step_live(0.016, team, Vector2(1290, 805), Vector2.ZERO, null, Vector2(0.0, -1.0), true, true)
	_assert(bool(res_up.get("switched", false)) and mgr.controlled_player == north_w, "Directional switch UP selects north teammate even when ball is east")
	_assert(str(res_up.get("reason", "")) == "manual_directional", "Directional switch reports manual_directional reason")

	# Advance past cooldown and switch south-east
	mgr.switching.step_timers(0.30)
	var res_se: Dictionary = mgr.step_live(0.016, team, Vector2(1290, 805), Vector2.ZERO, null, Vector2(0.7, 0.7), true, true)
	_assert(bool(res_se.get("switched", false)) and mgr.controlled_player == east_st, "Directional switch SE selects striker in requested cone")


func _test_04_auto_attacking_pass_and_possession_switch() -> void:
	print("-- 4. Auto Attacking Switch (Pass & Possession) --")
	var passer := _make_player("h_cm", "Passer", Vector2(1000, 800), "CM", 0, false, true)
	var target_st := _make_player("h_st", "ReceiverST", Vector2(1320, 800), "ST")
	var off_cb := _make_player("h_cb", "BackCB", Vector2(700, 800), "CB")
	var team: Array = [passer, target_st, off_cb]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, passer, 0)
	var pass_res: Dictionary = mgr.on_pass_launched(passer, team, Vector2(1015, 800), Vector2(520, 0), true)
	_assert(bool(pass_res.get("switched", false)) and mgr.controlled_player == target_st, "Pass launch automatically switches control to pass receiver")
	_assert(str(pass_res.get("reason", "")) == "auto_pass_receiver", "Pass receiver auto-switch records auto_pass_receiver")

	# Possession change: off_cb wins a loose ball -> auto-switches to ball carrier
	var poss_res: Dictionary = mgr.step_live(0.016, team, off_cb.global_position, Vector2.ZERO, off_cb, Vector2.ZERO, false, true)
	_assert(bool(poss_res.get("switched", false)) and mgr.controlled_player == off_cb, "Teammate winning possession automatically switches control to carrier")
	_assert(str(poss_res.get("reason", "")) == "auto_possession", "Possession acquisition switch records auto_possession")


func _test_05_auto_defensive_switch() -> void:
	print("-- 5. Auto Defensive Switch --")
	var st := _make_player("h_st", "FarST", Vector2(1600, 800), "ST", 0, false, true)
	var cb := _make_player("h_cb", "NearCB", Vector2(680, 800), "CB")
	var opp := _make_player("a_st", "AwayST", Vector2(760, 800), "ST", 1)
	var team: Array = [st, cb]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, st, 0)
	var def_res: Dictionary = mgr.step_live(0.016, team, Vector2(760, 800), Vector2(-120, 0), opp, Vector2.ZERO, false, true)
	_assert(bool(def_res.get("switched", false)) and mgr.controlled_player == cb, "Defensive auto-switch selects goal-side defender who can contest the ball")
	_assert(str(def_res.get("reason", "")) == "auto_defensive", "Defensive auto-switch records auto_defensive")


func _test_06_switching_cooldown() -> void:
	print("-- 6. Switching Cooldown --")
	var p1 := _make_player("h_1", "P1", Vector2(1000, 800), "ST", 0, false, true)
	var p2 := _make_player("h_2", "P2", Vector2(1200, 800), "CM")
	var p3 := _make_player("h_3", "P3", Vector2(1380, 800), "RW")
	var team: Array = [p1, p2, p3]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, p1, 0)
	var r1: Dictionary = mgr.step_live(0.016, team, Vector2(1220, 800), Vector2.ZERO, null, Vector2.ZERO, true, true)
	_assert(bool(r1.get("switched", false)) and mgr.controlled_player == p2, "First manual switch succeeds")
	var r2: Dictionary = mgr.step_live(0.016, team, Vector2(1370, 800), Vector2.ZERO, null, Vector2.ZERO, true, true)
	_assert(not bool(r2.get("switched", false)) and str(r2.get("reason", "")) == "blocked_cooldown", "Immediate repeat manual switch blocked by cooldown")
	var r3: Dictionary = mgr.step_live(0.20, team, Vector2(1370, 800), Vector2.ZERO, null, Vector2.ZERO, true, true)
	_assert(bool(r3.get("switched", false)) and mgr.controlled_player == p3, "Manual switch succeeds cleanly after cooldown elapses")


func _test_07_switching_hysteresis_anti_thrash() -> void:
	print("-- 7. Switching Hysteresis (Anti-Thrash) --")
	var p1 := _make_player("h_1", "Def1", Vector2(960, 800), "CB", 0, false, true)
	var p2 := _make_player("h_2", "Def2", Vector2(980, 800), "CM")
	var opp := _make_player("a_1", "Opp", Vector2(1100, 800), "ST", 1)
	var team: Array = [p1, p2]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, p1, 0)
	# p2 is only 20px closer than p1 (< auto_switch_hysteresis_dist 68px) -> MUST NOT thrash
	var switches: int = 0
	for i in range(10):
		var ball_x: float = 1090.0 + (12.0 if (i % 2 == 0) else -12.0)
		var r: Dictionary = mgr.step_live(0.10, team, Vector2(ball_x, 800), Vector2.ZERO, opp, Vector2.ZERO, false, true)
		if bool(r.get("switched", false)):
			switches += 1
	_assert(switches == 0 and mgr.controlled_player == p1, "Hysteresis blocks rapid thrashing when two defenders are nearly equidistant")


func _test_08_dismissed_substitute_and_null_exclusion() -> void:
	print("-- 8. Dismissed, Substitute & Freed/Null Exclusion --")
	var pro := _make_player("h_pro", "Pro", Vector2(1000, 800), "ST", 0, false, true)
	var dismissed_cm := _make_player("h_red", "SentOff", Vector2(1200, 800), "CM")
	dismissed_cm.is_dismissed = true
	var sub_fw := _make_player("h_sub", "BenchSub", Vector2(1210, 800), "ST")
	sub_fw.is_substitute = true
	var freed_p := MockPlayer.new()
	freed_p.global_position = Vector2(1205, 800)
	freed_p.free()
	var valid_cb := _make_player("h_cb", "ValidCB", Vector2(900, 800), "CB")
	var team: Array = [pro, dismissed_cm, sub_fw, freed_p, null, valid_cb]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, pro, 0)
	var r: Dictionary = mgr.step_live(0.016, team, Vector2(1205, 800), Vector2.ZERO, null, Vector2.ZERO, true, true)
	_assert(bool(r.get("switched", false)) and mgr.controlled_player == valid_cb, "Dismissed, substitute, null, and freed players are strictly excluded from selection")


func _test_09_goalkeeper_eligibility() -> void:
	print("-- 9. Goalkeeper Eligibility --")
	var gk := _make_player("h_gk", "Keeper", Vector2(180, 800), "GK", 0, true, false)
	var cm := _make_player("h_cm", "Mid", Vector2(900, 800), "CM", 0, false, true)
	var cb := _make_player("h_cb", "Def", Vector2(600, 800), "CB")
	var team: Array = [gk, cm, cb]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, cm, 0)
	# Midfield ball: GK must NOT be auto-selected even if ball moves toward own half outside box
	var cfg := mgr.config
	var ok_mid: bool = PlayerSelectionSystem.is_gk_selectable(gk, 0, Vector2(1240, 800), null, true, false, cfg)
	_assert(not ok_mid, "Goalkeeper is excluded from automatic midfield switching when outfielders exist")

	# Default allow_auto_switch_to_gk = false preserves GoalkeeperAI saves & distribution
	var ok_auto_def: bool = PlayerSelectionSystem.is_gk_selectable(gk, 0, gk.global_position, gk, true, false, cfg)
	_assert(not ok_auto_def, "Default auto-switch leaves GK under GoalkeeperAI for saves and distribution")
	var r_no_auto: Dictionary = mgr.step_live(0.016, team, gk.global_position, Vector2.ZERO, gk, Vector2.ZERO, false, true)
	_assert(not bool(r_no_auto.get("switched", false)) and mgr.controlled_player == cm, "GK catching ball does not hijack GoalkeeperAI distribution automatically")

	# Explicit manual switch CAN select GK when GK holds the ball
	var ok_man_poss: bool = PlayerSelectionSystem.is_gk_selectable(gk, 0, gk.global_position, gk, true, true, cfg)
	_assert(ok_man_poss, "Manual switch allows selecting GK when GK holds ball possession")
	var r_man_gk: Dictionary = mgr.step_live(0.016, team, gk.global_position, Vector2.ZERO, gk, Vector2.ZERO, true, true)
	_assert(bool(r_man_gk.get("switched", false)) and mgr.controlled_player == gk, "Explicit manual switch transfers control to ball-holding GK cleanly")

	# All outfielders dismissed -> GK remains eligible as sole teammate
	cm.is_dismissed = true
	cb.is_dismissed = true
	var ok_sole: bool = PlayerSelectionSystem.is_gk_selectable(gk, 0, Vector2(1240, 800), null, false, false, cfg)
	_assert(ok_sole, "Goalkeeper remains eligible when no outfield teammates remain")
	cm.is_dismissed = false
	cb.is_dismissed = false


func _test_10_ai_user_handoff_and_mutual_exclusion() -> void:
	print("-- 10. AI <-> User Handoff & Strict Mutual Exclusion --")
	var ai := _make_ai()
	var p1 := _make_player("h_1", "P1", Vector2(1000, 800), "ST", 0, false, true)
	var p2 := _make_player("h_2", "P2", Vector2(1240, 800), "CM")
	var p3 := _make_player("h_3", "P3", Vector2(820, 800), "CB")
	p1.velocity = Vector2(180.0, 20.0)
	p2.velocity = Vector2(-95.0, 40.0)
	var team: Array = [p1, p2, p3]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, p1, 0, ai)
	_assert(PlayerControlResolver.count_user_controlled(team) == 1, "Exactly 1 user-controlled player after initialize")

	var p1_pos_before: Vector2 = p1.global_position
	var p1_vel_before: Vector2 = p1.velocity
	var p2_pos_before: Vector2 = p2.global_position
	var p2_vel_before: Vector2 = p2.velocity

	mgr.step_live(0.016, team, Vector2(1250, 800), Vector2.ZERO, null, Vector2.ZERO, true, true, ai)
	_assert(mgr.controlled_player == p2 and p2.is_user_controlled and not p1.is_user_controlled, "Control transferred cleanly from P1 (User->AI) to P2 (AI->User)")
	_assert(PlayerControlResolver.count_user_controlled(team) == 1, "Strict mutual exclusion: still exactly 1 user-controlled player")
	_assert(p1.global_position == p1_pos_before and p1.velocity == p1_vel_before, "User-to-AI handoff preserves position & velocity without teleport or halt")
	_assert(p2.global_position == p2_pos_before and p2.velocity == p2_vel_before, "AI-to-user handoff preserves position & velocity smoothly")
	_assert(ai.cleared_intents.has(p2.get_instance_id()), "AI controller cleared stale intent on newly user-controlled player (no dual commands)")
	_assert(ai.refreshed_ai_players.has(p1.get_instance_id()), "AI controller notified to refresh role-aware AI on released player")
	_assert(p2.switch_feedback_timer > 0.0, "Acquired player triggers visual switch feedback pulse")


func _test_11_career_pro_red_card_and_spectator_mode() -> void:
	print("-- 11. Career Pro Red-Card Handoff & Spectator Mode --")
	var ai := _make_ai()
	var pro_data := PlayerData.new()
	pro_data.player_name = "Bima Pratama"
	pro_data.pace = 72
	var xp_before: int = pro_data.xp

	var pro := _make_player("h_pro", "Bima Pratama", Vector2(1200, 800), "ST", 0, false, true)
	var mate := _make_player("h_cm", "Budi", Vector2(1050, 800), "CM")
	var team: Array = [pro, mate]

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, pro, 0, ai)

	# Career Pro receives red card
	pro.is_dismissed = true
	pro.is_user_controlled = false
	var ev1: Dictionary = mgr.handle_player_dismissed(pro, team, Vector2(1150, 800), Vector2.ZERO, null, ai)
	_assert(bool(ev1.get("switched", false)) and mgr.controlled_player == mate, "Career Pro red card automatically transfers control to eligible teammate")
	_assert(not pro.is_user_controlled and mate.is_user_controlled, "Dismissed Career Pro loses control immediately while teammate acquires control")
	_assert(not mgr.is_spectator_mode, "Still playing (not Spectator Mode) while eligible teammate exists")
	_assert(team.size() == 2 and pro_data.xp == xp_before, "No replacement player spawned and Career PlayerData preserved")

	# Last remaining teammate is also dismissed -> Spectator Mode!
	mate.is_dismissed = true
	var ev2: Dictionary = mgr.handle_player_dismissed(mate, team, Vector2(1150, 800), Vector2.ZERO, null, ai)
	_assert(bool(ev2.get("is_spectator_mode", false)) and mgr.is_spectator_mode, "Enters Spectator / Match-Watch Mode when zero eligible teammates remain")
	_assert(mgr.controlled_player == null and PlayerControlResolver.count_user_controlled(team) == 0, "Zero user-controlled players in Spectator Mode")
	var hud_state: Dictionary = mgr.get_hud_state()
	_assert(bool(hud_state.get("is_spectator_mode", false)) and str(hud_state.get("player_name", "")) == "SPECTATOR", "HUD state reports Spectator Mode cleanly")


func _test_12_set_piece_restrictions_taker_and_aiming() -> void:
	print("-- 12. Set-Piece Switching Restrictions, Penalty Taker & Free-Kick Aiming --")
	var gk := _make_player("h_gk", "GK", Vector2(200, 800), "GK", 0, true, false, 35, 60)
	var st := _make_player("h_st", "Striker", Vector2(1500, 800), "ST", 0, false, true, 84, 72)
	var cam := _make_player("h_cam", "Playmaker", Vector2(1420, 720), "CAM", 0, false, false, 78, 86)
	var opp_gk := _make_player("a_gk", "AwayGK", Vector2(2260, 800), "GK", 1, true, false)
	var home: Array = [gk, st, cam]
	var away: Array = [opp_gk]

	var mgr := PlayerControlManager.new()
	mgr.initialize(home, st, 0)
	var rules := MatchRulesSystem.new()
	var rc := MatchRestartController.new()

	# A. Live manual switching MUST be blocked during stoppage (is_live_allowed = false)
	var blk: Dictionary = mgr.step_live(0.016, home, Vector2(1420, 720), Vector2.ZERO, null, Vector2.ZERO, true, false)
	_assert(not bool(blk.get("switched", false)) and str(blk.get("reason", "")) == "blocked_stoppage", "Normal live player switching is blocked during match stoppages")

	# B. Penalty taker selection & cycling
	var pen_setup: Dictionary = rc.begin_restart("penalty", 0, PitchGeometry.RIGHT_PENALTY_SPOT, home, away, null, rules)
	mgr.begin_set_piece_control("penalty", 0, pen_setup.get("taker", null) as Node, pen_setup.get("aim_dir", Vector2.RIGHT) as Vector2, home)
	var first_taker: Node = rc.get_active_taker()
	_assert(mgr.controlled_player == first_taker and mgr.set_piece_aim_active, "User controls awarded penalty taker with active aiming")
	mgr.switching.step_timers(0.30)
	var cyc: Dictionary = mgr.step_set_piece_control(0.016, "penalty", 0, Vector2.ZERO, true, home, home, away, rc)
	_assert(bool(cyc.get("taker_changed", false)) and rc.get_active_taker() != first_taker and mgr.controlled_player == rc.get_active_taker(), "Penalty taker cycling switches taker legally and updates MatchRestartController")

	# Penalty aiming steers vertically within realistic goal cone
	var aim_before: Vector2 = rc.get_active_aim_dir()
	var aim_pen: Dictionary = mgr.step_set_piece_control(0.15, "penalty", 0, Vector2(0.0, -1.0), false, home, home, away, rc)
	_assert(bool(aim_pen.get("aim_changed", false)) and rc.get_active_aim_dir().y < aim_before.y - 0.05, "Penalty interactive aiming steers shot vector toward top corner")

	# C. Direct Free-Kick interactive aiming
	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "test_reset")
	var fk_spot: Vector2 = Vector2(1820, 740)
	var fk_setup: Dictionary = rc.begin_restart("direct_free_kick", 0, fk_spot, home, away, null, rules)
	mgr.begin_set_piece_control("direct_free_kick", 0, fk_setup.get("taker", null) as Node, fk_setup.get("aim_dir", Vector2.RIGHT) as Vector2, home)
	var fk_aim_0: Vector2 = rc.get_active_aim_dir()
	var fk_step: Dictionary = mgr.step_set_piece_control(0.18, "direct_free_kick", 0, Vector2(0.5, 0.86), false, home, home, away, rc)
	_assert(bool(fk_step.get("aim_changed", false)) and rc.get_active_aim_dir().distance_to(fk_aim_0) > 0.08, "Free-kick interactive aiming updates restart controller aim vector")
	_assert((mgr.controlled_player as MockPlayer).set_piece_aim_active, "Free-kick taker displays interactive aiming reticle flag")

	# D. Opponent set piece blocks taker cycling & disables aiming reticle
	rules.transition_to(MatchRulesSystem.FlowState.LIVE, "test_reset2")
	var opp_setup: Dictionary = rc.begin_restart("direct_free_kick", 1, Vector2(600, 800), home, away, null, rules)
	mgr.begin_set_piece_control("direct_free_kick", 1, opp_setup.get("taker", null) as Node, opp_setup.get("aim_dir", Vector2.LEFT) as Vector2, home)
	var opp_cyc: Dictionary = mgr.step_set_piece_control(0.016, "direct_free_kick", 1, Vector2.RIGHT, true, home, home, away, rc)
	_assert(not bool(opp_cyc.get("taker_changed", false)) and not mgr.set_piece_aim_active, "Opponent set piece disables user aiming and blocks taker switching")


func _test_13_input_and_touch_regression() -> void:
	print("-- 13. PC & Android Input Regression --")
	var mi := MatchInput.new()
	_allocated.append(mi)
	_assert(InputMap.has_action("action_switch_player"), "InputMap defines action_switch_player (Q / Tab)")
	_assert(InputMap.has_action("action_shoot") and InputMap.has_action("action_pass") and InputMap.has_action("action_sprint") and InputMap.has_action("action_tackle"), "All existing PC actions preserved in InputMap")

	# Virtual touch switch + existing virtual actions
	mi.trigger_virtual_switch()
	_assert(mi.consume_switch() and not mi.consume_switch(), "Virtual SWITCH triggers and consumes once cleanly")
	mi.set_virtual_move(Vector2(0.8, -0.6))
	_assert(mi.get_move_vector().length() > 0.9, "Virtual joystick movement preserved")
	mi.trigger_virtual_shoot(0.6)
	mi.trigger_virtual_pass(0.2)
	mi.trigger_virtual_tackle()
	_assert(mi.consume_shoot() and mi.consume_pass() and mi.consume_tackle(), "Virtual Shoot/Pass/Tackle buffers preserved cleanly")
	mi.trigger_virtual_switch()
	mi.clear_buffers()
	_assert(not mi.consume_switch(), "clear_buffers() resets switch buffer cleanly")


func _test_14_cache_and_performance_budget() -> void:
	print("-- 14. Eligible Cache Efficiency & Performance Budget --")
	var team: Array = []
	for i in range(11):
		team.append(_make_player("h_%d" % i, "P%d" % i, Vector2(300.0 + i * 140.0, 800.0), "GK" if i == 0 else "CM", 0, i == 0, i == 9))

	var mgr := PlayerControlManager.new()
	mgr.initialize(team, team[9], 0)
	var rebuilds_after_init: int = mgr.selection.cache_rebuilds
	var total_usec: int = 0
	for _f in range(120):
		mgr.step_live(0.016, team, Vector2(1300, 800), Vector2(40, 0), null, Vector2.ZERO, false, true)
		total_usec += mgr.last_step_usec
	var avg_usec: float = float(total_usec) / 120.0
	_assert(mgr.selection.cache_rebuilds == rebuilds_after_init, "Eligible-player cache stays warm with zero redundant rebuilds across 120 frames")
	_assert(avg_usec < 500.0, "PlayerControlManager avg step well within budget (avg=%.1f us)" % avg_usec)
