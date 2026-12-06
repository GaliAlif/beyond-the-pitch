extends SceneTree

## Phase 6 Headless Unit Test Suite — Specialized Goalkeeper AI
## Covers all 22 required categories deterministically with zero leaks.

var _passed: int = 0
var _failed: int = 0


class MockActor extends Node2D:
	var team_id: int = 0
	var attack_direction: int = 1
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var position_code: String = "GK"
	var role_tag: String = "GK"
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var is_diving: bool = false
	var dive_recovery_timer: float = 0.0
	var dive_reach_bonus: float = 0.0
	var dive_height_bonus: float = 0.0
	var pickup_block_timer: float = 0.0
	var stun_timer: float = 0.0
	var match_stamina: float = 100.0
	var pace_attr: int = 58
	var stamina_attr: int = 75
	var strength_attr: int = 68
	var agility_attr: int = 68
	var shooting_attr: int = 35
	var passing_attr: int = 62
	var dribbling_attr: int = 45
	var first_touch_attr: int = 58
	var vision_attr: int = 60
	var composure_attr: int = 66
	var decisions_attr: int = 66
	var positioning_attr: int = 70
	var tackling_attr: int = 45
	var interceptions_attr: int = 55
	var reflexes_attr: int = 72
	var handling_attr: int = 70
	var preferred_foot: String = "Right"


func _initialize() -> void:
	print("=== BEYOND THE PITCH: Phase 6 Specialized Goalkeeper AI Unit Tests ===")

	_test_01_initialization()
	_test_02_goal_line_boundary_constraints()
	_test_03_angle_bisection_positioning()
	_test_04_lateral_ball_movement()
	_test_05_ground_shot_prediction()
	_test_06_aerial_shot_prediction()
	_test_07_shot_outside_goal_frame()
	_test_08_reaction_delay_scaling()
	_test_09_reflex_attribute_influence()
	_test_10_agility_influence()
	_test_11_dive_direction()
	_test_12_dive_commitment()
	_test_13_physical_reach()
	_test_14_catch_decision()
	_test_15_parry_decision()
	_test_16_safe_zone_parrying()
	_test_17_rebound_recovery()
	_test_18_distribution_selection()
	_test_19_team_tactical_integration()
	_test_20_numerical_stability()
	_test_21_multiple_consecutive_shots()
	_test_22_full_11v11_compatibility()

	print("=== Phase 6 Unit Test Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		printerr("  [FAIL] " + msg)


func _make_actor(pos: Vector2, team: int, atk: int, is_gk: bool, code: String = "GK") -> MockActor:
	var a := MockActor.new()
	a.global_position = pos
	a.team_id = team
	a.attack_direction = atk
	a.is_goalkeeper = is_gk
	a.position_code = code
	a.role_tag = code
	a.facing_dir = Vector2(float(atk), 0.0)
	return a


func _test_01_initialization() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var gk_ai := GoalkeeperAI.new()
	_check(gk_ai.decision != null and gk_ai.decision.state == GoalkeeperAI.GKState.POSITIONING, "1: GoalkeeperAI initializes cleanly in POSITIONING state")
	_check(cfg.decision_interval > 0.0 and cfg.reaction_delay_min < cfg.reaction_delay_max, "1: GoalkeeperAIConfig initializes valid bounded intervals")


func _test_02_goal_line_boundary_constraints() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var attrs := {"positioning": 80, "decisions": 78}
	var extremes: Array[Vector2] = [
		Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 2.0, PitchGeometry.PITCH_RECT.position.y + 5.0),
		Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 15.0, PitchGeometry.PITCH_RECT.end.y - 5.0),
		Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 10.0, PitchGeometry.CENTER_SPOT.y),
		Vector2(-200.0, -200.0)
	]
	var all_inside_home: bool = true
	for b in extremes:
		var pos: Vector2 = GoalkeeperAI.compute_angle_bisection_position(b, 1, attrs, cfg)
		if not PitchGeometry.LEFT_PENALTY_RECT.has_point(pos):
			all_inside_home = false
		if pos.x < PitchGeometry.LEFT_GOAL_CENTER.x + cfg.min_line_depth - 0.1:
			all_inside_home = false
	_check(all_inside_home, "2: Home GK positioning stays strictly inside own goal-line and penalty area bounds")

	var away_pos: Vector2 = GoalkeeperAI.compute_angle_bisection_position(Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 12.0, PitchGeometry.PITCH_RECT.position.y + 10.0), -1, attrs, cfg)
	_check(
		PitchGeometry.RIGHT_PENALTY_RECT.has_point(away_pos) and away_pos.x <= PitchGeometry.RIGHT_GOAL_CENTER.x - cfg.min_line_depth + 0.1,
		"2: Away GK positioning respects mirrored right goal-line and penalty area bounds"
	)


func _test_03_angle_bisection_positioning() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var attrs := {"positioning": 82, "decisions": 80}
	var center_ball := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 360.0, PitchGeometry.CENTER_SPOT.y)
	var pos_center: Vector2 = GoalkeeperAI.compute_angle_bisection_position(center_ball, 1, attrs, cfg)
	_check(absf(pos_center.y - PitchGeometry.CENTER_SPOT.y) < 3.0, "3: Central ball yields centered angle-bisection position (y=%.1f)" % pos_center.y)

	var top_ball := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 280.0, PitchGeometry.CENTER_SPOT.y - 260.0)
	var bot_ball := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 280.0, PitchGeometry.CENTER_SPOT.y + 260.0)
	var pos_top: Vector2 = GoalkeeperAI.compute_angle_bisection_position(top_ball, 1, attrs, cfg)
	var pos_bot: Vector2 = GoalkeeperAI.compute_angle_bisection_position(bot_ball, 1, attrs, cfg)
	_check(
		pos_top.y < PitchGeometry.CENTER_SPOT.y - 20.0 and pos_bot.y > PitchGeometry.CENTER_SPOT.y + 20.0
		and absf((PitchGeometry.CENTER_SPOT.y - pos_top.y) - (pos_bot.y - PitchGeometry.CENTER_SPOT.y)) < 2.0,
		"3: Angled threats shift GK symmetrically along the goal-post angle bisector (top=%.1f, bot=%.1f)" % [pos_top.y, pos_bot.y]
	)


func _test_04_lateral_ball_movement() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 48.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	var ctx := TeamTacticalAI.TeamTacticalContext.new()
	ctx.state = TeamTacticalAI.TacticalState.DEFENDING

	# Ball shifts smoothly from top flank to bottom flank
	var dec_top: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(460.0, 420.0), Vector2(0.0, 180.0), 0.0, 0.0, Vector3.ZERO, null, false, [gk], [], ctx, 0.05, cfg, b_cfg)
	var y_start: float = dec_top.target_pos.y
	var last_y: float = y_start
	for i in range(1, 9):
		var dec_step: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(460.0, 420.0 + float(i) * 90.0), Vector2(0.0, 180.0), 0.0, 0.0, Vector3.ZERO, null, false, [gk], [], ctx, 0.05, cfg, b_cfg)
		last_y = dec_step.target_pos.y
	_check(last_y > y_start + 35.0, "4: Lateral ball movement smoothly repositions GK across goal mouth (%.1f -> %.1f)" % [y_start, last_y])

	# Settle anchor at current ball position, then verify small jitter stays suppressed by deadzone
	for _s in range(16):
		gk_ai.update(gk, Vector2(460.0, 1140.0), Vector2.ZERO, 0.0, 0.0, Vector3.ZERO, null, false, [gk], [], ctx, 0.05, cfg, b_cfg)
	var stable_anchor: Vector2 = gk_ai.decision.target_pos
	var dec_jitter: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(460.0, 1140.0 + 3.0), Vector2.ZERO, 0.0, 0.0, Vector3.ZERO, null, false, [gk], [], ctx, 0.05, cfg, b_cfg)
	_check(dec_jitter.target_pos.distance_to(stable_anchor) < 0.01, "4: Anti-oscillation deadzone suppresses micro-jitter on minor ball shifts (delta=%.3f)" % dec_jitter.target_pos.distance_to(stable_anchor))
	gk.free()


func _test_05_ground_shot_prediction() -> void:
	var b_cfg := BallPhysicsConfig.new()
	var scratch := BallPhysicsComponent.new()
	var plane_x: float = PitchGeometry.LEFT_GOAL_CENTER.x + 42.0
	var origin := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 360.0, PitchGeometry.CENTER_SPOT.y - 20.0)
	var vel := Vector2(-720.0, 65.0)
	var pred: Dictionary = BallTrajectory.predict_intercept_at_x(origin, vel, 0.0, 0.0, Vector3.ZERO, plane_x, PitchGeometry.LEFT_GOAL_CENTER.x, 1, b_cfg, scratch)
	_check(
		bool(pred["reaches_plane"]) and bool(pred["on_target"]) and float(pred["plane_height"]) < 5.0 and float(pred["time_to_plane"]) > 0.25 and float(pred["time_to_plane"]) < 0.75,
		"5: Ground shot prediction computes on-target plane intercept, low height, and arrival ETA (t=%.2fs, y=%.1f)" % [float(pred["time_to_plane"]), (pred["plane_pos"] as Vector2).y]
	)


func _test_06_aerial_shot_prediction() -> void:
	var b_cfg := BallPhysicsConfig.new()
	var scratch := BallPhysicsComponent.new()
	var plane_x: float = PitchGeometry.LEFT_GOAL_CENTER.x + 42.0
	var origin := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 340.0, PitchGeometry.CENTER_SPOT.y)
	# Aerial shot arriving under crossbar (~42-55 height)
	var pred_under: Dictionary = BallTrajectory.predict_intercept_at_x(origin, Vector2(-640.0, 30.0), 14.0, 325.0, Vector3(0.15, 0.0, 0.0), plane_x, PitchGeometry.LEFT_GOAL_CENTER.x, 1, b_cfg, scratch)
	_check(
		bool(pred_under["reaches_plane"]) and bool(pred_under["on_target"]) and float(pred_under["plane_height"]) >= 28.0 and float(pred_under["plane_height"]) <= b_cfg.crossbar_height,
		"6: Aerial shot under crossbar predicted accurately with altitude (h=%.1f)" % float(pred_under["plane_height"])
	)
	# Sky-high blast sailing well over crossbar -> NOT on target
	var pred_over: Dictionary = BallTrajectory.predict_intercept_at_x(origin, Vector2(-620.0, 0.0), 40.0, 560.0, Vector3.ZERO, plane_x, PitchGeometry.LEFT_GOAL_CENTER.x, 1, b_cfg, scratch)
	_check(not bool(pred_over["on_target"]), "6: Aerial shot sailing over crossbar is classified as off-target (h=%.1f)" % float(pred_over["goal_line_height"]))


func _test_07_shot_outside_goal_frame() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	var ctx := TeamTacticalAI.TeamTacticalContext.new()

	# Shot flying 220 units wide of the top goalpost
	var wide_origin := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 340.0, PitchGeometry.CENTER_SPOT.y - 40.0)
	var wide_vel := Vector2(-680.0, -480.0)
	var dec: GoalkeeperAI.GKDecision = gk_ai.update(gk, wide_origin, wide_vel, 4.0, 30.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.25, cfg, b_cfg)
	_check(not dec.shot_on_target and not dec.should_commit_dive, "7: Wide shot outside goal frame does not trigger wasted committed dive")
	gk.free()


func _test_08_reaction_delay_scaling() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var low_delay: float = GoalkeeperAI.compute_reaction_delay({"reflexes": 35, "positioning": 35, "decisions": 35}, cfg)
	var mid_delay: float = GoalkeeperAI.compute_reaction_delay({"reflexes": 65, "positioning": 65, "decisions": 65}, cfg)
	var elite_delay: float = GoalkeeperAI.compute_reaction_delay({"reflexes": 95, "positioning": 92, "decisions": 90}, cfg)
	_check(
		elite_delay < mid_delay and mid_delay < low_delay
		and elite_delay >= cfg.reaction_delay_min and low_delay <= cfg.reaction_delay_max,
		"8: Reaction delay scales monotonically within bounds (elite=%.3fs < mid=%.3fs < low=%.3fs)" % [elite_delay, mid_delay, low_delay]
	)


func _test_09_reflex_attribute_influence() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var low_ref := {"reflexes": 38, "handling": 60, "composure": 60, "agility": 60}
	var high_ref := {"reflexes": 94, "handling": 60, "composure": 60, "agility": 60}
	var low_saves: int = 0
	var high_saves: int = 0
	var rng_l := RandomNumberGenerator.new()
	var rng_h := RandomNumberGenerator.new()
	rng_l.seed = 609
	rng_h.seed = 609
	for _i in range(120):
		var rl: Dictionary = GoalkeeperAI.decide_catch_or_parry(Vector2(180, 800), low_ref, 1, Vector2(195, 810), Vector2(-680, 35), 14.0, true, 0.72, [], cfg, rng_l)
		var rh: Dictionary = GoalkeeperAI.decide_catch_or_parry(Vector2(180, 800), high_ref, 1, Vector2(195, 810), Vector2(-680, 35), 14.0, true, 0.72, [], cfg, rng_h)
		if str(rl["outcome"]) != "miss":
			low_saves += 1
		if str(rh["outcome"]) != "miss":
			high_saves += 1
	_check(high_saves > low_saves and low_saves >= 35, "9: Higher reflexes improves save rate while low-rated GK remains viable (high=%d/120, low=%d/120)" % [high_saves, low_saves])


func _test_10_agility_influence() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var low_a := {"agility": 38, "reflexes": 65}
	var high_a := {"agility": 94, "reflexes": 65}
	var reach_low: float = GoalkeeperAI.compute_physical_dive_reach(low_a, cfg)
	var reach_high: float = GoalkeeperAI.compute_physical_dive_reach(high_a, cfg)
	var spd_low: float = GoalkeeperAI.compute_dive_speed(low_a, cfg)
	var spd_high: float = GoalkeeperAI.compute_dive_speed(high_a, cfg)
	var rec_low: float = GoalkeeperAI.compute_dive_recovery(low_a, cfg)
	var rec_high: float = GoalkeeperAI.compute_dive_recovery(high_a, cfg)
	_check(
		reach_high > reach_low + 12.0 and spd_high > spd_low + 30.0 and rec_high < rec_low - 0.08,
		"10: Higher agility increases reach (%.1f vs %.1f), dive speed (%.1f vs %.1f), and cuts recovery (%.2fs vs %.2fs)" % [reach_high, reach_low, spd_high, spd_low, rec_high, rec_low]
	)


func _test_11_dive_direction() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var attrs := {"agility": 80, "reflexes": 80}
	var gk_pos := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y)
	# Home GK (attack_dir = +1): top (-Y) is GK's left, bottom (+Y) is GK's right
	var left_cls: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, -52.0), 16.0, 560.0, 1, attrs, cfg)
	var right_cls: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, 52.0), 16.0, 560.0, 1, attrs, cfg)
	var high_cls: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, 62.0), 46.0, 620.0, 1, attrs, cfg)
	var low_cls: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, -68.0), 2.0, 640.0, 1, attrs, cfg)
	var air_cls: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, 10.0), 42.0, 380.0, 1, attrs, cfg)
	_check(int(left_cls["action"]) == GoalkeeperAI.SaveAction.DIVE_LEFT and (left_cls["dive_dir"] as Vector2).y < -0.5, "11: Shot to top corner triggers DIVE_LEFT with upward world vector")
	_check(int(right_cls["action"]) == GoalkeeperAI.SaveAction.DIVE_RIGHT and (right_cls["dive_dir"] as Vector2).y > 0.5, "11: Shot to bottom corner triggers DIVE_RIGHT with downward world vector")
	_check(int(high_cls["action"]) == GoalkeeperAI.SaveAction.DIVE_HIGH and float(high_cls["height_bonus"]) > 0.0, "11: Elevated corner shot triggers DIVE_HIGH with aerial reach bonus")
	_check(int(low_cls["action"]) == GoalkeeperAI.SaveAction.DIVE_LOW and int(air_cls["action"]) == GoalkeeperAI.SaveAction.AERIAL_CATCH, "11: Low corner strike triggers DIVE_LOW; central lofted ball triggers AERIAL_CATCH")


func _test_12_dive_commitment() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	gk.reflexes_attr = 92
	gk.agility_attr = 88
	var ctx := TeamTacticalAI.TeamTacticalContext.new()

	# Incoming low shot to bottom corner -> after reaction delay, commits to dive downward
	var dec: GoalkeeperAI.GKDecision = null
	for _i in range(6):
		dec = gk_ai.update(gk, Vector2(360.0, PitchGeometry.CENTER_SPOT.y + 45.0), Vector2(-680.0, 45.0), 4.0, 0.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
		if dec.should_commit_dive:
			break
	var committed_dir: Vector2 = dec.dive_dir
	_check(dec.should_commit_dive and committed_dir.y > 0.5, "12: On-target corner shot commits GK to dive in predicted direction")

	# Simulate GK currently mid-dive while ball deflects to opposite top corner -> MUST NOT reverse mid-dive!
	gk.is_diving = true
	var dec_mid: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(300.0, PitchGeometry.CENTER_SPOT.y - 60.0), Vector2(-700.0, -90.0), 10.0, 0.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
	_check(
		dec_mid.state == GoalkeeperAI.GKState.DIVING and not dec_mid.should_commit_dive and dec_mid.dive_dir.is_equal_approx(committed_dir),
		"12: Committed mid-dive preserves dive direction and blocks instant reversal"
	)

	# Simulate recovery phase after landing -> refuses immediate second dive until recovered
	gk.is_diving = false
	gk.dive_recovery_timer = 0.32
	var dec_rec: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(320.0, PitchGeometry.CENTER_SPOT.y - 55.0), Vector2(-700.0, -75.0), 8.0, 0.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
	_check(not dec_rec.should_commit_dive, "12: Post-dive recovery delay prevents immediate second dive commitment")
	gk.free()


func _test_13_physical_reach() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var attrs := {"agility": 75, "reflexes": 75}
	var gk_pos := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y)
	var max_reach: float = GoalkeeperAI.compute_physical_dive_reach(attrs, cfg)
	var in_reach: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, max_reach * 0.85), 10.0, 600.0, 1, attrs, cfg)
	var far_out: Dictionary = GoalkeeperAI.classify_save_action(gk_pos, gk_pos + Vector2(0.0, max_reach + 80.0), 10.0, 600.0, 1, attrs, cfg)
	_check(bool(in_reach["reachable"]) and not bool(far_out["reachable"]), "13: Physical reach estimation accurately distinguishes reachable vs unreachable shots (reach=%.1f)" % max_reach)


func _test_14_catch_decision() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var elite_h := {"reflexes": 88, "handling": 92, "composure": 90, "agility": 82}
	var catches: int = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 614
	for _i in range(80):
		var res: Dictionary = GoalkeeperAI.decide_catch_or_parry(Vector2(180, 800), elite_h, 1, Vector2(188, 804), Vector2(-390, 10), 18.0, false, 0.20, [], cfg, rng)
		if str(res["outcome"]) == "catch":
			catches += 1
	_check(catches >= 55, "14: High-handling GK cleanly catches moderate central shots (%d/80 caught)" % catches)


func _test_15_parry_decision() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var avg_gk := {"reflexes": 86, "handling": 54, "composure": 60, "agility": 84}
	var parries: int = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 615
	for _i in range(80):
		var res: Dictionary = GoalkeeperAI.decide_catch_or_parry(Vector2(180, 800), avg_gk, 1, Vector2(205, 860), Vector2(-810, 120), 42.0, true, 0.96, [], cfg, rng)
		var o: String = str(res["outcome"])
		if o == "parry_safe" or o == "emergency_deflect":
			parries += 1
	_check(parries >= 50, "15: High-velocity full-stretch diving shots trigger parry/emergency deflection instead of unrealistic clean catch (%d/80 parried)" % parries)


func _test_16_safe_zone_parrying() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var gk_pos := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y)
	# Place opposing striker waiting centrally in penalty box AND another on bottom flank
	var opp_center: MockActor = _make_actor(Vector2(gk_pos.x + 170.0, PitchGeometry.CENTER_SPOT.y), 1, -1, false, "ST")
	var opp_bot: MockActor = _make_actor(Vector2(gk_pos.x + 115.0, PitchGeometry.CENTER_SPOT.y + 185.0), 1, -1, false, "RW")
	var parry_dir: Vector2 = GoalkeeperAI.compute_safe_parry_direction(
		gk_pos,
		gk_pos + Vector2(12.0, 0.0),
		Vector2(-700.0, 0.0),
		1,
		[opp_center, opp_bot],
		cfg
	)
	var proj: Vector2 = gk_pos + parry_dir * 210.0
	_check(
		absf(proj.y - PitchGeometry.CENTER_SPOT.y) >= cfg.parry_safe_flank_min_y_offset
		and parry_dir.x > 0.0 and parry_dir.y < -0.5,
		"16: Safe-zone parry pushes ball wide away from central danger and opposing striker (dir=(%.2f, %.2f))" % [parry_dir.x, parry_dir.y]
	)
	opp_center.free()
	opp_bot.free()


func _test_17_rebound_recovery() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 45.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	var def_close: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 135.0, PitchGeometry.CENTER_SPOT.y + 95.0), 0, 1, false, "CB")
	var opp_far: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 360.0, PitchGeometry.CENTER_SPOT.y), 1, -1, false, "ST")
	var ctx := TeamTacticalAI.TeamTacticalContext.new()
	ctx.state = TeamTacticalAI.TacticalState.DEFENDING

	# 17a. Loose rebound close to GK (no closer defender) -> GK claims rebound
	gk_ai.notify_parry(cfg)
	var loose_near := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 95.0, PitchGeometry.CENTER_SPOT.y - 60.0)
	var dec_claim: GoalkeeperAI.GKDecision = gk_ai.update(gk, loose_near, Vector2(20.0, -15.0), 0.0, 0.0, Vector3.ZERO, null, false, [gk], [opp_far], ctx, 0.05, cfg, b_cfg)
	_check(dec_claim.state == GoalkeeperAI.GKState.REBOUND_RECOVERY and dec_claim.claiming_rebound, "17: Post-parry reachable loose ball in box triggers GK REBOUND_CLAIM")

	# 17b. Teammate defender is right next to the loose ball -> GK yields and recovers goal angle (no conflict!)
	gk_ai.notify_parry(cfg)
	var loose_by_def := Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 145.0, PitchGeometry.CENTER_SPOT.y + 98.0)
	var dec_yield: GoalkeeperAI.GKDecision = gk_ai.update(gk, loose_by_def, Vector2(10.0, 5.0), 0.0, 0.0, Vector3.ZERO, null, false, [gk, def_close], [opp_far], ctx, 0.05, cfg, b_cfg)
	_check(dec_yield.state == GoalkeeperAI.GKState.REBOUND_RECOVERY and not dec_yield.claiming_rebound, "17: GK yields loose rebound to closer defender and recovers goal position without conflict")

	# 17c. Fast unreachable ball flying away -> GK does NOT chase endlessly
	gk_ai.notify_parry(cfg)
	var dec_abort: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 210.0, PitchGeometry.CENTER_SPOT.y + 180.0), Vector2(360.0, 120.0), 0.0, 0.0, Vector3.ZERO, null, false, [gk], [opp_far], ctx, 0.05, cfg, b_cfg)
	_check(not dec_abort.claiming_rebound, "17: GK aborts chase on fast fleeing unreachable rebound and resets position")

	gk.free()
	def_close.free()
	opp_far.free()


func _test_18_distribution_selection() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 55.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	var cb_open: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 290.0, PitchGeometry.CENTER_SPOT.y - 140.0), 0, 1, false, "CB")
	var cm_mid: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 580.0, PitchGeometry.CENTER_SPOT.y + 80.0), 0, 1, false, "CM")
	var st_long: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 920.0, PitchGeometry.CENTER_SPOT.y - 60.0), 0, 1, false, "ST")
	var opp_far: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 760.0, PitchGeometry.CENTER_SPOT.y + 260.0), 1, -1, false, "ST")

	# BUILD_UP with open CB -> selects SHORT_PASS (GROUND_PASS)
	var ctx_build := TeamTacticalAI.TeamTacticalContext.new()
	ctx_build.state = TeamTacticalAI.TacticalState.BUILD_UP
	var d_short: Dictionary = GoalkeeperAI.select_distribution(gk, [gk, cb_open, cm_mid, st_long], [opp_far], ctx_build, cfg)
	_check(
		int(d_short["type"]) == GoalkeeperAI.DistributionType.SHORT_PASS and int(d_short["kick_type"]) == int(BallTrajectory.KickType.GROUND_PASS) and d_short["target"] == cb_open,
		"18: BUILD_UP with open defender selects SHORT_PASS (GROUND_PASS) to CB"
	)

	# Heavy pressure right on CB & box -> selects LONG_KICK (LOFTED_PASS) to striker
	var opp_p1: MockActor = _make_actor(cb_open.global_position + Vector2(22.0, 10.0), 1, -1, false, "ST")
	var opp_p2: MockActor = _make_actor(gk.global_position + Vector2(180.0, -40.0), 1, -1, false, "LW")
	var opp_p3: MockActor = _make_actor(gk.global_position + Vector2(195.0, 50.0), 1, -1, false, "RW")
	var opp_p4: MockActor = _make_actor(cm_mid.global_position + Vector2(-45.0, 0.0), 1, -1, false, "CM")
	var d_long: Dictionary = GoalkeeperAI.select_distribution(gk, [gk, cb_open, cm_mid, st_long], [opp_p1, opp_p2, opp_p3, opp_p4], ctx_build, cfg)
	_check(
		int(d_long["type"]) == GoalkeeperAI.DistributionType.LONG_KICK and int(d_long["kick_type"]) == int(BallTrajectory.KickType.LOFTED_PASS),
		"18: Heavy pressing near box switches GK distribution safely to LONG_KICK (LOFTED_PASS)"
	)

	for n in [gk, cb_open, cm_mid, st_long, opp_far, opp_p1, opp_p2, opp_p3, opp_p4]:
		n.free()


func _test_19_team_tactical_integration() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 55.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	var cb: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 280.0, PitchGeometry.CENTER_SPOT.y - 120.0), 0, 1, false, "CB")
	var rw: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 860.0, PitchGeometry.CENTER_SPOT.y + 180.0), 0, 1, false, "RW")
	rw.velocity = Vector2(240.0, 0.0)
	var cm: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 540.0, PitchGeometry.CENTER_SPOT.y - 40.0), 0, 1, false, "CM")

	var ctx_counter := TeamTacticalAI.TeamTacticalContext.new()
	ctx_counter.state = TeamTacticalAI.TacticalState.COUNTER_ATTACK
	var d_counter: Dictionary = GoalkeeperAI.select_distribution(gk, [gk, cb, cm, rw], [], ctx_counter, cfg)
	_check(
		d_counter["target"] == rw and int(d_counter["type"]) == GoalkeeperAI.DistributionType.LONG_KICK,
		"19: COUNTER_ATTACK tactical state launches direct distribution to advanced attacking winger"
	)

	var ctx_atk := TeamTacticalAI.TeamTacticalContext.new()
	ctx_atk.state = TeamTacticalAI.TacticalState.ATTACKING
	var d_atk: Dictionary = GoalkeeperAI.select_distribution(gk, [gk, cb, cm], [], ctx_atk, cfg)
	_check(
		d_atk["target"] == cm and int(d_atk["type"]) == GoalkeeperAI.DistributionType.MEDIUM_PASS,
		"19: ATTACKING tactical state selects progressive MEDIUM_PASS to open midfielder"
	)

	for n in [gk, cb, rw, cm]:
		n.free()


func _test_20_numerical_stability() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	var ctx := TeamTacticalAI.TeamTacticalContext.new()

	var dec: GoalkeeperAI.GKDecision = gk_ai.update(
		gk,
		Vector2(NAN, INF),
		Vector2(-INF, NAN),
		NAN,
		INF,
		Vector3(NAN, INF, NAN),
		null,
		true,
		[gk],
		[],
		ctx,
		NAN,
		cfg,
		b_cfg
	)
	var valid: bool = (
		not is_nan(dec.target_pos.x) and not is_nan(dec.target_pos.y)
		and not is_inf(dec.target_pos.x) and not is_inf(dec.target_pos.y)
		and not is_nan(dec.dive_dir.x) and not is_nan(dec.dive_dir.y)
	)
	_check(valid, "20: GoalkeeperAI sanitizes NaN/Inf ball positions, velocities, heights, spin, and delta safely")
	gk.free()


func _test_21_multiple_consecutive_shots() -> void:
	var cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var gk_ai := GoalkeeperAI.new()
	var gk: MockActor = _make_actor(Vector2(PitchGeometry.LEFT_GOAL_CENTER.x + 42.0, PitchGeometry.CENTER_SPOT.y), 0, 1, true)
	gk.reflexes_attr = 90
	gk.agility_attr = 88
	var ctx := TeamTacticalAI.TeamTacticalContext.new()

	# Shot 1: top corner
	var d1: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(480.0, PitchGeometry.CENTER_SPOT.y - 30.0), Vector2(-680.0, -70.0), 6.0, 20.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
	# Elapse reaction delay
	for _i in range(4):
		d1 = gk_ai.update(gk, Vector2(440.0, PitchGeometry.CENTER_SPOT.y - 34.0), Vector2(-680.0, -70.0), 6.0, 20.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
	var reacted_s1: bool = d1.shot_threat_active and d1.save_action != GoalkeeperAI.SaveAction.NONE

	# Parry -> Rebound -> Shot 2 deflected sharply to opposite bottom corner!
	gk_ai.notify_parry(cfg)
	var d2: GoalkeeperAI.GKDecision = gk_ai.update(gk, Vector2(460.0, PitchGeometry.CENTER_SPOT.y + 40.0), Vector2(-710.0, 65.0), 38.0, 80.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
	for _i in range(4):
		d2 = gk_ai.update(gk, Vector2(420.0, PitchGeometry.CENTER_SPOT.y + 44.0), Vector2(-710.0, 65.0), 38.0, 80.0, Vector3.ZERO, null, true, [gk], [], ctx, 0.05, cfg, b_cfg)
	var reacted_s2: bool = d2.shot_threat_active and d2.predicted_intercept.y > PitchGeometry.CENTER_SPOT.y
	_check(reacted_s1 and reacted_s2, "21: Multiple consecutive shots & sharp deflection re-trigger trajectory prediction cleanly")
	gk.free()


func _test_22_full_11v11_compatibility() -> void:
	var home_form: FormationData = FormationData.get_formation("4-3-3")
	var away_form: FormationData = FormationData.get_formation("4-4-2")
	var home_roster: TeamRoster = TeamRoster.build_for_club(0, {"name": "Home FC", "rating": 72}, home_form.id, 1, null)
	var away_roster: TeamRoster = TeamRoster.build_for_club(1, {"name": "Away FC", "rating": 72}, away_form.id, -1, null)

	var t_cfg := TacticalAIConfig.new()
	var gk_cfg := GoalkeeperAIConfig.new()
	var b_cfg := BallPhysicsConfig.new()
	var home_team_ai := TeamTacticalAI.new()
	var away_team_ai := TeamTacticalAI.new()
	home_team_ai.configure(0, 1, home_form.id)
	away_team_ai.configure(1, -1, away_form.id)
	var indiv_ai := IndividualAI.new()
	var home_gk_ai := GoalkeeperAI.new()
	var away_gk_ai := GoalkeeperAI.new()

	var home_actors: Array = []
	var away_actors: Array = []
	var home_gk: MockActor = null
	var away_gk: MockActor = null
	for entry in home_roster.starters:
		var a: MockActor = _make_actor(home_form.get_slot_world_position(entry.formation_slot, 1), 0, 1, entry.is_goalkeeper, entry.position)
		home_actors.append(a)
		if entry.is_goalkeeper:
			home_gk = a
	for entry in away_roster.starters:
		var a: MockActor = _make_actor(away_form.get_slot_world_position(entry.formation_slot, -1), 1, -1, entry.is_goalkeeper, entry.position)
		away_actors.append(a)
		if entry.is_goalkeeper:
			away_gk = a

	var ball_pos: Vector2 = PitchGeometry.CENTER_SPOT
	var ball_vel := Vector2(180.0, 40.0)
	for _i in range(18):
		home_team_ai.update(home_actors, away_actors, ball_pos, ball_vel, null, 0.05, t_cfg, null)
		away_team_ai.update(away_actors, home_actors, ball_pos, ball_vel, null, 0.05, t_cfg, null)
		indiv_ai.evaluate_team(home_team_ai.context, home_actors, away_actors, ball_pos, ball_vel, null, null, null, t_cfg)
		indiv_ai.evaluate_team(away_team_ai.context, away_actors, home_actors, ball_pos, ball_vel, null, null, null, t_cfg)
		home_gk_ai.update(home_gk, ball_pos, ball_vel, 0.0, 0.0, Vector3.ZERO, null, false, home_actors, away_actors, home_team_ai.context, 0.05, gk_cfg, b_cfg)
		away_gk_ai.update(away_gk, ball_pos, ball_vel, 0.0, 0.0, Vector3.ZERO, null, false, away_actors, home_actors, away_team_ai.context, 0.05, gk_cfg, b_cfg)
		ball_pos += ball_vel * 0.05

	_check(
		home_actors.size() == 11 and away_actors.size() == 11
		and home_gk_ai.decision_update_count >= 18 and away_gk_ai.decision_update_count >= 18
		and PitchGeometry.LEFT_PENALTY_RECT.has_point(home_gk_ai.decision.target_pos)
		and PitchGeometry.RIGHT_PENALTY_RECT.has_point(away_gk_ai.decision.target_pos),
		"22: Full 22-player 11v11 simulation runs both independent GoalkeeperAIs cleanly alongside TeamTacticalAI & IndividualAI"
	)

	for a in home_actors:
		(a as Node).free()
	for a in away_actors:
		(a as Node).free()
