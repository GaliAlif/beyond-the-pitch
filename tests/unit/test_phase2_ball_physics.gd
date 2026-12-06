extends SceneTree

## Phase 2 Dedicated Ball Physics Automated Test Suite (18 Categories).
## Run via: godot --headless --path . --script res://tests/unit/test_phase2_ball_physics.gd

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	print("=== PHASE 2 UNIT TESTS: ADVANCED 2.5D BALL PHYSICS ===")
	_test_01_velocity_initialization()
	_test_02_ground_friction()
	_test_03_stopping_threshold()
	_test_04_collision_response()
	_test_05_aerial_trajectory()
	_test_06_gravity()
	_test_07_bounce_energy_loss()
	_test_08_spin_behavior()
	_test_09_ground_and_through_passes()
	_test_10_lofted_pass()
	_test_11_shooting_variants()
	_test_12_first_touch_attributes()
	_test_13_ball_trapping_height_rules()
	_test_14_possession_and_independent_dribbling()
	_test_15_loose_ball_recovery()
	_test_16_pitch_boundary_and_goal_interactions()
	_test_17_numerical_stability()
	_test_18_deterministic_simulation()
	print("=== PHASE 2 BALL PHYSICS RESULTS: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)


class StubFootballer extends Node2D:
	var player_id: String = ""
	var team_id: int = 0
	var attack_direction: int = 1
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var velocity: Vector2 = Vector2.ZERO
	var facing_dir: Vector2 = Vector2.RIGHT
	var pickup_block_timer: float = 0.0
	var stun_timer: float = 0.0
	var pace_attr: int = 65
	var stamina_attr: int = 65
	var strength_attr: int = 65
	var agility_attr: int = 65
	var shooting_attr: int = 65
	var passing_attr: int = 65
	var dribbling_attr: int = 65
	var first_touch_attr: int = 65
	var vision_attr: int = 65
	var composure_attr: int = 65
	var decisions_attr: int = 65
	var tackling_attr: int = 65
	var interceptions_attr: int = 65
	var reflexes_attr: int = 75
	var handling_attr: int = 75
	var preferred_foot: String = "Right"
	var player_data: PlayerData = null


func _make_player_stub(pos: Vector2, team_id: int, is_gk: bool, attrs: Dictionary = {}) -> StubFootballer:
	var fb := StubFootballer.new()
	fb.player_id = "stub_%d_%d" % [team_id, randi()]
	fb.team_id = team_id
	fb.attack_direction = 1 if team_id == 0 else -1
	fb.is_goalkeeper = is_gk
	fb.global_position = pos
	fb.facing_dir = Vector2(float(fb.attack_direction), 0.0)
	fb.first_touch_attr = int(attrs.get("first_touch", 65))
	fb.dribbling_attr = int(attrs.get("dribbling", 65))
	fb.agility_attr = int(attrs.get("agility", 65))
	fb.composure_attr = int(attrs.get("composure", 65))
	fb.interceptions_attr = int(attrs.get("interceptions", 65))
	fb.reflexes_attr = int(attrs.get("reflexes", 75))
	fb.handling_attr = int(attrs.get("handling", 75))
	return fb


func _test_01_velocity_initialization() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(400.0, -120.0), 0.0, Vector3.ZERO, 0.0, cfg)
	_check(phys.velocity.is_equal_approx(Vector2(400.0, -120.0)), "01: Ball velocity initializes cleanly")
	_check(not phys.is_airborne and is_equal_approx(phys.height, 0.0), "01: Ground impulse stays grounded")


func _test_02_ground_friction() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(420.0, 0.0), 0.0, Vector3.ZERO, 0.0, cfg)
	var v0: float = phys.velocity.length()
	for _i in range(30):
		phys.step(1.0 / 60.0, cfg)
	var v1: float = phys.velocity.length()
	_check(v1 < v0 and v1 > 100.0, "02: Ground friction & rolling drag decelerate ball smoothly (%.1f -> %.1f)" % [v0, v1])
	_check(phys.position.x > PitchGeometry.CENTER_SPOT.x + 120.0, "02: Grounded ball travels independently across turf")


func _test_03_stopping_threshold() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(180.0, 0.0), 0.0, Vector3(0.3, 0.2, 0.0), 0.0, cfg)
	var stopped_ev: bool = false
	for _i in range(180):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		if bool(ev.get("stopped", false)):
			stopped_ev = true
			break
	_check(stopped_ev and phys.velocity == Vector2.ZERO and phys.spin == Vector3.ZERO, "03: Ball hits stop_speed_threshold and comes to exact rest")


func _test_04_collision_response() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	# Direct strike onto right top goalpost
	var post := Vector2(PitchGeometry.PITCH_RECT.end.x, PitchGeometry.GOAL_Y_MIN)
	phys.reset(post + Vector2(-24.0, 0.0))
	phys.apply_impulse(Vector2(600.0, 0.0), 10.0, Vector3.ZERO, 10.0, cfg)
	var hit_post: bool = false
	for _i in range(10):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		if bool(ev.get("hit_post", false)):
			hit_post = true
			break
	_check(hit_post and phys.velocity.x < 0.0, "04: Goalpost collision rebounds ball back into pitch (vx=%.1f)" % phys.velocity.x)

	# Body deflection test
	var phys2 := BallPhysicsComponent.new()
	phys2.reset(PitchGeometry.CENTER_SPOT)
	phys2.apply_impulse(Vector2(700.0, 0.0), 0.0, Vector3.ZERO, 0.0, cfg)
	phys2.apply_deflection(Vector2(-1.0, 0.4).normalized(), cfg.player_deflection_restitution, Vector2.ZERO, 40.0, cfg)
	_check(phys2.velocity.x < 0.0 and phys2.is_airborne, "04: Deflection reverses velocity and lifts ball slightly")


func _test_05_aerial_trajectory() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(360.0, 0.0), 340.0, Vector3.ZERO, 0.0, cfg)
	var peak_h: float = 0.0
	for _i in range(60):
		phys.step(1.0 / 60.0, cfg)
		peak_h = maxf(peak_h, phys.height)
	_check(peak_h > 45.0, "05: Aerial trajectory climbs to clear apex (peak_h=%.1f)" % peak_h)


func _test_06_gravity() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2.ZERO, 200.0, Vector3.ZERO, 20.0, cfg)
	var vz0: float = phys.vertical_velocity
	phys.step(1.0 / 60.0, cfg)
	_check(phys.vertical_velocity < vz0 - 14.0, "06: Gravity reduces vertical velocity each tick (%.1f -> %.1f)" % [vz0, phys.vertical_velocity])


func _test_07_bounce_energy_loss() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(300.0, 0.0), 320.0, Vector3.ZERO, 0.0, cfg)
	var impact_vzs: Array[float] = []
	for _i in range(220):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		if bool(ev.get("bounced", false)):
			impact_vzs.append(float(ev.get("impact_vz", 0.0)))
	_check(impact_vzs.size() >= 2 and impact_vzs[1] < impact_vzs[0] * 0.75, "07: Sequential bounces lose vertical energy cleanly (%.1f -> %.1f)" % [
		impact_vzs[0] if impact_vzs.size() > 0 else 0.0,
		impact_vzs[1] if impact_vzs.size() > 1 else 0.0
	])
	_check(not phys.is_airborne and is_equal_approx(phys.height, 0.0), "07: Bouncing ball eventually settles cleanly on ground")


func _test_08_spin_behavior() -> void:
	var cfg := BallPhysicsConfig.new()
	# Sidespin Magnus curve
	var p_curve := BallPhysicsComponent.new()
	p_curve.reset(PitchGeometry.CENTER_SPOT)
	p_curve.apply_impulse(Vector2(560.0, 0.0), 120.0, Vector3(0.0, 0.9, 0.0), 5.0, cfg)
	for _i in range(30):
		p_curve.step(1.0 / 60.0, cfg)
	_check(p_curve.position.y > PitchGeometry.CENTER_SPOT.y + 12.0, "08: Positive sidespin curves ball laterally via Magnus effect (dy=%.1f)" % (p_curve.position.y - PitchGeometry.CENTER_SPOT.y))

	# Topspin vs Backspin flight & bounce comparison
	var p_top := BallPhysicsComponent.new()
	var p_back := BallPhysicsComponent.new()
	p_top.reset(PitchGeometry.CENTER_SPOT)
	p_back.reset(PitchGeometry.CENTER_SPOT)
	p_top.apply_impulse(Vector2(420.0, 0.0), 260.0, Vector3(0.9, 0.0, 0.0), 0.0, cfg)
	p_back.apply_impulse(Vector2(420.0, 0.0), 260.0, Vector3(-0.9, 0.0, 0.0), 0.0, cfg)
	var top_peak: float = 0.0
	var back_peak: float = 0.0
	for _i in range(70):
		p_top.step(1.0 / 60.0, cfg)
		p_back.step(1.0 / 60.0, cfg)
		top_peak = maxf(top_peak, p_top.height)
		back_peak = maxf(back_peak, p_back.height)
	_check(back_peak > top_peak + 4.0, "08: Backspin floats higher than dipping topspin (back=%.1f vs top=%.1f)" % [back_peak, top_peak])
	_check(p_top.velocity.length() > p_back.velocity.length(), "08: Topspin kicks forward faster after bounce than checking backspin (%.1f vs %.1f)" % [p_top.velocity.length(), p_back.velocity.length()])


func _test_09_ground_and_through_passes() -> void:
	var cfg := BallPhysicsConfig.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var high_attrs: Dictionary = {"passing": 90, "vision": 88, "decisions": 85, "composure": 88, "first_touch": 85, "preferred_foot": "Both"}
	var low_attrs: Dictionary = {"passing": 40, "vision": 40, "decisions": 40, "composure": 40, "first_touch": 40, "preferred_foot": "Right"}

	var origin: Vector2 = PitchGeometry.CENTER_SPOT
	var target: Vector2 = origin + Vector2(260.0, 0.0)
	var gp: Dictionary = BallTrajectory.calculate_pass(BallTrajectory.KickType.GROUND_PASS, origin, target, Vector2.ZERO, high_attrs, cfg, rng)
	var tb: Dictionary = BallTrajectory.calculate_pass(BallTrajectory.KickType.THROUGH_BALL, origin, target, Vector2(180.0, 0.0), high_attrs, cfg, rng)
	var dp: Dictionary = BallTrajectory.calculate_pass(BallTrajectory.KickType.DRIVEN_PASS, origin, target, Vector2.ZERO, high_attrs, cfg, rng)

	_check(is_equal_approx(float(gp["vz"]), 0.0) and (gp["velocity"] as Vector2).length() > 300.0, "09: Ground pass stays flat with crisp pace")
	_check((tb["aim_point"] as Vector2).x > target.x + 40.0, "09: Through ball leads runner into space ahead")
	_check((dp["velocity"] as Vector2).length() > (gp["velocity"] as Vector2).length(), "09: Driven pass travels faster than standard ground pass")

	# Attribute precision check over 40 samples (higher passing -> smaller angular error!)
	var high_err_sum: float = 0.0
	var low_err_sum: float = 0.0
	var rng_h := RandomNumberGenerator.new()
	rng_h.seed = 101
	var rng_l := RandomNumberGenerator.new()
	rng_l.seed = 101
	for _k in range(40):
		var th: Dictionary = BallTrajectory.calculate_pass(BallTrajectory.KickType.GROUND_PASS, origin, target, Vector2.ZERO, high_attrs, cfg, rng_h)
		var tl: Dictionary = BallTrajectory.calculate_pass(BallTrajectory.KickType.GROUND_PASS, origin, target, Vector2.ZERO, low_attrs, cfg, rng_l)
		high_err_sum += absf((th["velocity"] as Vector2).angle())
		low_err_sum += absf((tl["velocity"] as Vector2).angle())
	_check(high_err_sum < low_err_sum * 0.5, "09: High passing attribute improves accuracy/consistency (%.3f vs %.3f rad)" % [high_err_sum, low_err_sum])


func _test_10_lofted_pass() -> void:
	var cfg := BallPhysicsConfig.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var attrs: Dictionary = {"passing": 82, "vision": 80, "first_touch": 78, "preferred_foot": "Both"}
	var origin: Vector2 = PitchGeometry.CENTER_SPOT + Vector2(-200.0, 0.0)
	var target: Vector2 = PitchGeometry.CENTER_SPOT + Vector2(220.0, 0.0)
	var lp: Dictionary = BallTrajectory.calculate_pass(BallTrajectory.KickType.LOFTED_PASS, origin, target, Vector2.ZERO, attrs, cfg, rng)

	var phys := BallPhysicsComponent.new()
	phys.reset(origin)
	phys.apply_impulse(lp["velocity"] as Vector2, float(lp["vz"]), lp["spin"] as Vector3, 0.0, cfg)
	var peak_h: float = 0.0
	for _i in range(90):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		peak_h = maxf(peak_h, phys.height)
		if bool(ev.get("bounced", false)):
			break
	_check(peak_h > cfg.trap_max_height, "10: Lofted pass arcs above outfielder trap height (peak=%.1f > %.1f)" % [peak_h, cfg.trap_max_height])
	_check(phys.position.distance_to(target) < 110.0, "10: Lofted pass lands near intended target (dist=%.1f)" % phys.position.distance_to(target))


func _test_11_shooting_variants() -> void:
	var cfg := BallPhysicsConfig.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var attrs: Dictionary = {"shooting": 80, "composure": 78, "dribbling": 78, "first_touch": 75, "strength": 72, "agility": 74, "preferred_foot": "Right"}
	var origin := Vector2(PitchGeometry.RIGHT_PENALTY_RECT.position.x - 40.0, PitchGeometry.CENTER_SPOT.y)
	var target := Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x, PitchGeometry.GOAL_Y_MIN + 28.0)

	var s_norm: Dictionary = BallTrajectory.calculate_shot(BallTrajectory.KickType.NORMAL_SHOT, origin, target, attrs, cfg, 1, rng)
	var s_pow: Dictionary = BallTrajectory.calculate_shot(BallTrajectory.KickType.POWER_SHOT, origin, target, attrs, cfg, 1, rng)
	var s_fin: Dictionary = BallTrajectory.calculate_shot(BallTrajectory.KickType.FINESSE_SHOT, origin, target, attrs, cfg, 1, rng)
	var s_ft: Dictionary = BallTrajectory.calculate_shot(BallTrajectory.KickType.FIRST_TIME_SHOT, origin, target, attrs, cfg, 1, rng)

	_check((s_pow["velocity"] as Vector2).length() > (s_norm["velocity"] as Vector2).length(), "11: Power shot exceeds normal shot speed")
	_check(absf((s_fin["spin"] as Vector3).y) > 0.5, "11: Finesse shot applies pronounced sidespin curve (%.2f)" % (s_fin["spin"] as Vector3).y)
	_check(bool(s_ft["is_shot"]) and (s_ft["velocity"] as Vector2).length() > 550.0, "11: First-time shot generates valid strike velocity")


func _test_12_first_touch_attributes() -> void:
	var ctrl := BallControlSystem.new()
	var elite: Dictionary = {"first_touch": 92, "dribbling": 88, "composure": 85, "agility": 86}
	var raw: Dictionary = {"first_touch": 38, "dribbling": 40, "composure": 40, "agility": 42}
	var q_elite: float = ctrl.compute_first_touch_quality(elite, 520.0, 18.0)
	var q_raw: float = ctrl.compute_first_touch_quality(raw, 520.0, 18.0)
	_check(q_elite > q_raw + 0.15, "12: Higher first_touch/dribbling/composure yields superior touch quality (%.2f vs %.2f)" % [q_elite, q_raw])


func _test_13_ball_trapping_height_rules() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	var ctrl := BallControlSystem.new()
	var outfielder: StubFootballer = _make_player_stub(PitchGeometry.CENTER_SPOT, 0, false)

	# Too high for outfielder
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(200.0, 0.0), 0.0, Vector3.ZERO, cfg.trap_max_height + 20.0, cfg)
	var high_res: Dictionary = ctrl.attempt_trap(phys, outfielder, {"first_touch": 75}, cfg, false)
	_check(not bool(high_res["trapped"]), "13: Outfielder cannot trap ball flying overhead above trap_max_height")

	# Reachable height traps cleanly
	phys.height = 12.0
	var low_res: Dictionary = ctrl.attempt_trap(phys, outfielder, {"first_touch": 75}, cfg, false)
	_check(bool(low_res["trapped"]) and ctrl.owner_player == outfielder and is_equal_approx(phys.height, 0.0), "13: Reachable ball traps cleanly onto turf")
	outfielder.free()


func _test_14_possession_and_independent_dribbling() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	var ctrl := BallControlSystem.new()
	var p: StubFootballer = _make_player_stub(PitchGeometry.CENTER_SPOT, 0, false, {"dribbling": 75, "agility": 75})
	p.velocity = Vector2(180.0, 0.0)

	phys.reset(PitchGeometry.CENTER_SPOT + Vector2(12.0, 0.0))
	ctrl.attempt_trap(phys, p, {"first_touch": 75, "dribbling": 75}, cfg, true)
	_check(ctrl.owner_player == p and ctrl.control_state == BallControlSystem.ControlState.CONTROLLED, "14: Possession acquired cleanly")

	# Step independent dribble: ball rolls under physics and receives discrete dribble touch
	var touched: bool = false
	for _i in range(15):
		var dr: Dictionary = ctrl.step_controlled_dribble(phys, 1.0 / 60.0, cfg)
		if bool(dr["dribble_touched"]):
			touched = true
		phys.step(1.0 / 60.0, cfg)
		p.global_position += p.velocity * (1.0 / 60.0)
	_check(touched and ctrl.owner_player == p, "14: Independent dribbling keeps ball in stride via discrete touches")

	# Separate ball past max control distance -> automatically releases to LOOSE!
	phys.position = p.global_position + Vector2(cfg.dribble_max_control_distance + 20.0, 0.0)
	var lost: Dictionary = ctrl.step_controlled_dribble(phys, 1.0 / 60.0, cfg)
	_check(bool(lost["lost_control"]) and ctrl.owner_player == null and ctrl.control_state == BallControlSystem.ControlState.LOOSE, "14: Ball separates cleanly into LOOSE state when beyond control radius")
	p.free()


func _test_15_loose_ball_recovery() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	var ctrl := BallControlSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12

	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(60.0, 0.0), 0.0, Vector3.ZERO, 0.0, cfg)

	var p_close: StubFootballer = _make_player_stub(PitchGeometry.CENTER_SPOT + Vector2(8.0, 0.0), 0, false, {"first_touch": 75})
	var p_far: StubFootballer = _make_player_stub(PitchGeometry.CENTER_SPOT + Vector2(22.0, 0.0), 1, false, {"first_touch": 60})
	var players: Array = [p_close, p_far]

	var res: Dictionary = BallInteractionSystem.resolve_loose_ball_interactions(phys, ctrl, players, null, null, false, cfg, rng)
	_check(str(res["action"]) == "trapped" and res["player"] == p_close and ctrl.owner_player == p_close, "15: Closest eligible player wins loose-ball recovery with single ownership")
	p_close.free()
	p_far.free()


func _test_16_pitch_boundary_and_goal_interactions() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()

	# Top touchline bounce
	phys.reset(Vector2(PitchGeometry.CENTER_SPOT.x, PitchGeometry.PITCH_RECT.position.y + 12.0))
	phys.apply_impulse(Vector2(0.0, -300.0), 0.0, Vector3.ZERO, 0.0, cfg)
	var bounced_line: bool = false
	for _i in range(10):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		if bool(ev["hit_boundary"]):
			bounced_line = true
			break
	_check(bounced_line and phys.velocity.y > 0.0, "16: Top touchline rebounds ball back onto pitch")

	# Goal entry under crossbar
	phys.reset(Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 16.0, PitchGeometry.CENTER_SPOT.y))
	phys.apply_impulse(Vector2(600.0, 0.0), 0.0, Vector3.ZERO, 20.0, cfg)
	var scored: int = 0
	for _i in range(10):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		if int(ev["goal_side"]) != 0:
			scored = int(ev["goal_side"])
			break
	_check(scored == 1, "16: Shot under crossbar inside goal mouth registers Home goal (+1)")

	# Shot over crossbar does NOT score!
	phys.reset(Vector2(PitchGeometry.RIGHT_GOAL_CENTER.x - 16.0, PitchGeometry.CENTER_SPOT.y))
	phys.apply_impulse(Vector2(600.0, 0.0), 0.0, Vector3.ZERO, cfg.crossbar_height + 28.0, cfg)
	var over_bar_goal: int = 0
	for _i in range(10):
		var ev: Dictionary = phys.step(1.0 / 60.0, cfg)
		if int(ev["goal_side"]) != 0:
			over_bar_goal = int(ev["goal_side"])
			break
	_check(over_bar_goal == 0, "16: Shot flying above crossbar height does not register a goal")


func _test_17_numerical_stability() -> void:
	var cfg := BallPhysicsConfig.new()
	var phys := BallPhysicsComponent.new()
	phys.reset(PitchGeometry.CENTER_SPOT)
	phys.apply_impulse(Vector2(99999.0, -99999.0), 99999.0, Vector3(50.0, -50.0, 0.0), 9999.0, cfg)
	_check(phys.velocity.length() <= cfg.max_horizontal_speed + 0.1, "17: Extreme horizontal speed clamped safely")
	_check(phys.height <= cfg.max_height + 0.1, "17: Extreme altitude clamped safely")
	phys.velocity = Vector2(NAN, INF)
	phys.step(2.5, cfg) # huge delta + NaN input
	_check(not is_nan(phys.position.x) and not is_inf(phys.position.x) and not is_nan(phys.velocity.x), "17: NaN/Inf and large delta sanitized without divergence")


func _test_18_deterministic_simulation() -> void:
	var cfg := BallPhysicsConfig.new()
	var origin: Vector2 = PitchGeometry.CENTER_SPOT + Vector2(-180.0, 40.0)
	var target: Vector2 = PitchGeometry.RIGHT_GOAL_CENTER + Vector2(0.0, -32.0)
	var attrs: Dictionary = {"shooting": 78, "composure": 74, "dribbling": 76, "strength": 70, "preferred_foot": "Right"}

	var results: Array[Dictionary] = []
	for _run in range(2):
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261203
		var traj: Dictionary = BallTrajectory.calculate_shot(BallTrajectory.KickType.FINESSE_SHOT, origin, target, attrs, cfg, 1, rng)
		var phys := BallPhysicsComponent.new()
		phys.reset(origin)
		phys.apply_impulse(traj["velocity"] as Vector2, float(traj["vz"]), traj["spin"] as Vector3, 0.0, cfg)
		for _step in range(90):
			phys.step(1.0 / 60.0, cfg)
		results.append({
			"pos": phys.position,
			"vel": phys.velocity,
			"h": phys.height,
			"vz": phys.vertical_velocity,
			"bounces": phys.bounce_count
		})

	var same_pos: bool = (results[0]["pos"] as Vector2).is_equal_approx(results[1]["pos"] as Vector2)
	var same_vel: bool = (results[0]["vel"] as Vector2).is_equal_approx(results[1]["vel"] as Vector2)
	var same_h: bool = is_equal_approx(float(results[0]["h"]), float(results[1]["h"]))
	var same_b: bool = int(results[0]["bounces"]) == int(results[1]["bounces"])
	_check(same_pos and same_vel and same_h and same_b, "18: Seeded 2.5D simulation is 100% deterministic across runs")
