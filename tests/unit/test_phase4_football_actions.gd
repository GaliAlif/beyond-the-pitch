extends SceneTree

## Phase 4 Automated Unit Test Suite — Unified Football Action System
## Covers all 25 required passing, shooting, charge, foot/orientation, defending,
## interception, physical duel, loose-ball contest, stamina, AI/user parity,
## cooldown/validation, possession consistency, determinism, and numerical stability tests.
## Run via: Godot --headless --path . --script res://tests/unit/test_phase4_football_actions.gd

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % label)


class MockActor extends Node2D:
	var team_id: int = 0
	var attack_direction: int = 1
	var is_goalkeeper: bool = false
	var is_substitute: bool = false
	var is_shielding: bool = false
	var facing_dir: Vector2 = Vector2.RIGHT
	var velocity: Vector2 = Vector2.ZERO
	var match_stamina: float = 100.0
	var stun_timer: float = 0.0
	var slide_recovery_timer: float = 0.0
	var pickup_block_timer: float = 0.0
	var player_data: PlayerData = null


class MockBall extends Node2D:
	var config: BallPhysicsConfig = BallPhysicsConfig.new()
	var velocity: Vector2 = Vector2.ZERO
	var height: float = 0.0
	var owner_player: Node = null
	var last_touch_player: Node = null
	var pending_pass_sender: Node = null
	var last_kick_was_shot: bool = false
	var steal_lock_timer: float = 0.0
	var is_active: bool = true
	var is_goal_scored: bool = false


func _make_actor(
	pos: Vector2,
	team: int = 0,
	atk_dir: int = 1,
	pos_code: String = "CM",
	foot: String = "Right"
) -> MockActor:
	var a := MockActor.new()
	a.position = pos
	a.team_id = team
	a.attack_direction = atk_dir
	a.facing_dir = Vector2(float(atk_dir), 0.0)
	a.player_data = PlayerData.create_new("Test_" + pos_code, 19, "Indonesia", pos_code, foot)
	return a


func _free_all(nodes: Array) -> void:
	for n in nodes:
		if n != null and is_instance_valid(n):
			n.free()


func _initialize() -> void:
	print("=== BEYOND THE PITCH: Phase 4 Unified Football Action Tests ===")
	_test_01_ground_passing()
	_test_02_driven_passing()
	_test_03_lofted_passing()
	_test_04_through_balls()
	_test_05_one_touch_passing()
	_test_06_normal_shooting()
	_test_07_power_shooting()
	_test_08_finesse_shooting()
	_test_09_charge_mechanics()
	_test_10_first_time_shooting()
	_test_11_preferred_foot_influence()
	_test_12_body_orientation()
	_test_13_standing_tackles()
	_test_14_sliding_tackles()
	_test_15_interception()
	_test_16_shoulder_challenges()
	_test_17_shielding_contests()
	_test_18_loose_ball_contests()
	_test_19_stamina_interaction()
	_test_20_ai_action_execution()
	_test_21_user_action_execution()
	_test_22_cooldown_and_validation()
	_test_23_possession_consistency()
	_test_24_deterministic_behavior()
	_test_25_numerical_stability()

	print("=== Phase 4 Unit Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_01_ground_passing() -> void:
	print("-- 01. Ground Passing --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var p1 := _make_actor(Vector2(900, 680), 0, 1, "CM")
	var mate := _make_actor(Vector2(1140, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = p1.position + Vector2(16, 0)
	ball.owner_player = p1

	var res: Dictionary = sys.execute_pass(p1, ball, [p1, mate], [], Vector2.RIGHT, 0.05, false, -1, rng)
	var traj: Dictionary = res.get("trajectory", {}) as Dictionary
	var vel: Vector2 = traj.get("velocity", Vector2.ZERO) as Vector2
	_assert(bool(res.get("ok", false)) and int(res.get("kick_type", -1)) == int(BallTrajectory.KickType.GROUND_PASS), "Quick tap selects and executes GROUND_PASS")
	_assert(vel.x > 260.0 and float(traj.get("vz", 1.0)) == 0.0, "Ground pass stays flat with crisp pace (vx=%.1f)" % vel.x)
	_free_all([p1, mate, ball])


func _test_02_driven_passing() -> void:
	print("-- 02. Driven Passing --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 102
	var p1 := _make_actor(Vector2(900, 680), 0, 1, "CM")
	var mate := _make_actor(Vector2(1260, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = p1.position + Vector2(16, 0)
	ball.owner_player = p1

	var g_res: Dictionary = sys.execute_pass(p1, ball, [p1, mate], [], Vector2.RIGHT, 0.05, false, -1, rng)
	sys.reset()
	var d_res: Dictionary = sys.execute_pass(p1, ball, [p1, mate], [], Vector2.RIGHT, 0.50, false, -1, rng)
	var g_spd: float = (g_res["trajectory"]["velocity"] as Vector2).length()
	var d_spd: float = (d_res["trajectory"]["velocity"] as Vector2).length()
	_assert(int(d_res.get("kick_type", -1)) == int(BallTrajectory.KickType.DRIVEN_PASS), "Medium charge (0.50) selects DRIVEN_PASS")
	_assert(d_spd > g_spd + 90.0, "Driven pass travels noticeably faster than ground pass (%.1f vs %.1f)" % [d_spd, g_spd])
	_free_all([p1, mate, ball])


func _test_03_lofted_passing() -> void:
	print("-- 03. Lofted Passing --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 103
	var p1 := _make_actor(Vector2(820, 680), 0, 1, "CM")
	var mate := _make_actor(Vector2(1320, 680), 0, 1, "RW")
	var opp := _make_actor(Vector2(1070, 680), 1, -1, "CDM")
	var ball := MockBall.new()
	ball.position = p1.position + Vector2(16, 0)
	ball.owner_player = p1

	# High charge OR blocked long lane automatically selects LOFTED_PASS
	var res_charge: Dictionary = sys.execute_pass(p1, ball, [p1, mate], [], Vector2.RIGHT, 0.80, false, -1, rng)
	sys.reset()
	var res_blocked: Dictionary = sys.execute_pass(p1, ball, [p1, mate], [opp], Vector2.RIGHT, 0.10, false, -1, rng)
	_assert(int(res_charge.get("kick_type", -1)) == int(BallTrajectory.KickType.LOFTED_PASS) and float(res_charge["trajectory"]["vz"]) > 180.0, "High charge selects LOFTED_PASS with aerial vz")
	_assert(int(res_blocked.get("kick_type", -1)) == int(BallTrajectory.KickType.LOFTED_PASS), "Long pass with blocked ground lane contextually elevates to LOFTED_PASS")
	_free_all([p1, mate, opp, ball])


func _test_04_through_balls() -> void:
	print("-- 04. Through Balls --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 104
	var p1 := _make_actor(Vector2(900, 680), 0, 1, "CAM")
	var runner := _make_actor(Vector2(1140, 620), 0, 1, "ST")
	runner.velocity = Vector2(220, 0)
	var ball := MockBall.new()
	ball.position = p1.position + Vector2(16, 0)
	ball.owner_player = p1

	var res: Dictionary = sys.execute_pass(p1, ball, [p1, runner], [], Vector2(1, -0.2).normalized(), 0.2, true, -1, rng)
	var aim_pt: Vector2 = res["trajectory"].get("aim_point", Vector2.ZERO) as Vector2
	_assert(int(res.get("kick_type", -1)) == int(BallTrajectory.KickType.THROUGH_BALL), "Sprint + Pass selects THROUGH_BALL")
	_assert(aim_pt.x > runner.position.x + 40.0, "Through ball leads runner into open space ahead (aim_x=%.1f vs runner_x=%.1f)" % [aim_pt.x, runner.position.x])
	_free_all([p1, runner, ball])


func _test_05_one_touch_passing() -> void:
	print("-- 05. One-Touch Passing --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 105
	var p1 := _make_actor(Vector2(950, 680), 0, 1, "CAM")
	var mate := _make_actor(Vector2(1180, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.owner_player = null
	ball.position = p1.position + Vector2(22, 0) # Reachable loose/incoming ball!

	var res: Dictionary = sys.execute_pass(p1, ball, [p1, mate], [], Vector2.RIGHT, 0.1, false, -1, rng)
	_assert(bool(res.get("ok", false)) and bool(res.get("is_one_touch", false)), "One-touch pass executes cleanly on reachable loose/incoming ball without prior ownership")
	_free_all([p1, mate, ball])


func _test_06_normal_shooting() -> void:
	print("-- 06. Normal Shooting --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 106
	var st := _make_actor(Vector2(2040, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = st.position + Vector2(16, 0)
	ball.owner_player = st

	var res: Dictionary = sys.execute_shoot(st, ball, [], Vector2.RIGHT, 0.25, false, false, -1, rng)
	var vel: Vector2 = res["trajectory"]["velocity"] as Vector2
	_assert(bool(res.get("ok", false)) and int(res.get("kick_type", -1)) == int(BallTrajectory.KickType.NORMAL_SHOT), "Standard shoot selects NORMAL_SHOT")
	_assert(vel.x > 480.0 and bool(res.get("on_target", false)), "Normal shot from box launches cleanly on target (vx=%.1f)" % vel.x)
	_free_all([st, ball])


func _test_07_power_shooting() -> void:
	print("-- 07. Power Shooting --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	var st := _make_actor(Vector2(1980, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = st.position + Vector2(16, 0)
	ball.owner_player = st

	var norm: Dictionary = sys.execute_shoot(st, ball, [], Vector2.RIGHT, 0.25, false, false, -1, rng)
	sys.reset()
	var pwr: Dictionary = sys.execute_shoot(st, ball, [], Vector2.RIGHT, 0.72, false, false, -1, rng)
	var n_spd: float = (norm["trajectory"]["velocity"] as Vector2).length()
	var p_spd: float = (pwr["trajectory"]["velocity"] as Vector2).length()
	_assert(int(pwr.get("kick_type", -1)) == int(BallTrajectory.KickType.POWER_SHOT), "High charge (0.72) selects POWER_SHOT")
	_assert(p_spd > n_spd + 120.0, "Power shot exceeds normal shot speed clearly (%.1f vs %.1f)" % [p_spd, n_spd])
	_free_all([st, ball])


func _test_08_finesse_shooting() -> void:
	print("-- 08. Finesse Shooting --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 108
	var st := _make_actor(Vector2(2010, 540), 0, 1, "ST")
	st.player_data.shooting = 82
	st.player_data.dribbling = 82
	var ball := MockBall.new()
	ball.position = st.position + Vector2(16, 0)
	ball.owner_player = st

	var res: Dictionary = sys.execute_shoot(st, ball, [], Vector2(1, 0.3).normalized(), 0.30, false, true, -1, rng)
	var spin: Vector3 = res["trajectory"].get("spin", Vector3.ZERO) as Vector3
	_assert(int(res.get("kick_type", -1)) == int(BallTrajectory.KickType.FINESSE_SHOT), "Finesse modifier selects FINESSE_SHOT")
	_assert(absf(spin.y) > 0.55, "Finesse shot imparts strong sidespin curve (spin.y=%.2f)" % spin.y)
	_free_all([st, ball])


func _test_09_charge_mechanics() -> void:
	print("-- 09. Charge Mechanics (Power vs Accuracy Trade-Off) --")
	var cfg := FootballActionConfig.new()
	var attrs: Dictionary = {"shooting": 62, "composure": 60, "dribbling": 60, "first_touch": 60, "strength": 60, "agility": 60, "preferred_foot": "Right"}
	var goal_c: Vector2 = PitchGeometry.RIGHT_GOAL_CENTER
	var low_m: Dictionary = ShootingSystem.compute_shot_modifiers(Vector2(1980, 680), goal_c, Vector2.RIGHT, Vector2.ZERO, Vector2.RIGHT, [], attrs, 0.20, false, cfg)
	var mid_m: Dictionary = ShootingSystem.compute_shot_modifiers(Vector2(1980, 680), goal_c, Vector2.RIGHT, Vector2.ZERO, Vector2.RIGHT, [], attrs, 0.65, false, cfg)
	var over_m: Dictionary = ShootingSystem.compute_shot_modifiers(Vector2(1980, 680), goal_c, Vector2.RIGHT, Vector2.ZERO, Vector2.RIGHT, [], attrs, 0.98, false, cfg)

	_assert(float(mid_m["power_mult"]) > float(low_m["power_mult"]) and float(over_m["power_mult"]) <= 1.32, "Charge power increases monotonically and stays strictly bounded")
	_assert(bool(over_m["is_overcharged"]) and float(over_m["spread_mult"]) > float(low_m["spread_mult"]) * 1.45, "Overcharged shot incurs clear accuracy penalty (spread=%.2f vs %.2f)" % [float(over_m["spread_mult"]), float(low_m["spread_mult"])])


func _test_10_first_time_shooting() -> void:
	print("-- 10. First-Time Shooting --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 110
	var st := _make_actor(Vector2(2040, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.owner_player = null
	ball.position = st.position + Vector2(20, 0)

	var res: Dictionary = sys.execute_shoot(st, ball, [], Vector2.RIGHT, 0.35, false, false, -1, rng)
	_assert(bool(res.get("ok", false)) and bool(res.get("is_first_time", false)) and int(res.get("kick_type", -1)) == int(BallTrajectory.KickType.FIRST_TIME_SHOT), "Reachable loose ball triggers FIRST_TIME_SHOT")
	_free_all([st, ball])


func _test_11_preferred_foot_influence() -> void:
	print("-- 11. Preferred-Foot Influence --")
	var cfg := FootballActionConfig.new()
	var right_attrs: Dictionary = {"passing": 70, "vision": 70, "dribbling": 65, "first_touch": 65, "composure": 65, "agility": 65, "preferred_foot": "Right"}
	var both_attrs: Dictionary = right_attrs.duplicate()
	both_attrs["preferred_foot"] = "Both"

	# Kicking sharply across to the left side (-Y in screen coords) stresses a Right-footed player
	var kick_left := Vector2(0.4, -0.92).normalized()
	var r_mod: Dictionary = PassingSystem.compute_pass_modifiers(Vector2(1000, 680), Vector2.RIGHT, Vector2.ZERO, kick_left, [], right_attrs, 0.2, false, cfg)
	var b_mod: Dictionary = PassingSystem.compute_pass_modifiers(Vector2(1000, 680), Vector2.RIGHT, Vector2.ZERO, kick_left, [], both_attrs, 0.2, false, cfg)
	_assert(bool(r_mod["is_weak_foot"]) and not bool(b_mod["is_weak_foot"]), "Weak-foot angle detected for single-footed player and zero penalty for Both-footed")
	_assert(float(r_mod["spread_mult"]) > float(b_mod["spread_mult"]) and float(r_mod["power_mult"]) < float(b_mod["power_mult"]), "Weak foot increases spread and slightly lowers power")


func _test_12_body_orientation() -> void:
	print("-- 12. Body Orientation --")
	var cfg := FootballActionConfig.new()
	var attrs: Dictionary = {"passing": 70, "vision": 65, "dribbling": 65, "first_touch": 65, "composure": 65, "agility": 60, "preferred_foot": "Both"}
	var aligned: Dictionary = PassingSystem.compute_pass_modifiers(Vector2(1000, 680), Vector2.RIGHT, Vector2.ZERO, Vector2.RIGHT, [], attrs, 0.2, false, cfg)
	var backwards: Dictionary = PassingSystem.compute_pass_modifiers(Vector2(1000, 680), Vector2.LEFT, Vector2.ZERO, Vector2.RIGHT, [], attrs, 0.2, false, cfg)

	_assert(float(aligned["quality"]) > float(backwards["quality"]) + 0.15, "Facing target yields higher pass quality than passing behind back (%.2f vs %.2f)" % [float(aligned["quality"]), float(backwards["quality"])])
	_assert(float(backwards["spread_mult"]) > float(aligned["spread_mult"]) + 0.25 and (backwards["reasons"] as Array).has("off_balance_orientation"), "Misaligned body orientation explains accuracy drop deterministically")


func _test_13_standing_tackles() -> void:
	print("-- 13. Standing Tackles --")
	var cfg := FootballActionConfig.new()
	var bcfg := BallPhysicsConfig.new()
	var def_attrs: Dictionary = {"tackling": 86, "strength": 80, "agility": 72, "decisions": 76}
	var car_attrs: Dictionary = {"dribbling": 48, "strength": 50, "agility": 52, "composure": 50}

	# Out-of-range challenge must whiff (no magnetic steal!)
	var far_res: Dictionary = DefendingSystem.evaluate_standing_tackle(Vector2(1000, 680), Vector2.RIGHT, def_attrs, 100.0, Vector2(1110, 680), Vector2.LEFT, car_attrs, false, Vector2(1095, 680), 0.0, false, cfg, bcfg)
	# Wrong-facing challenge must whiff
	var back_res: Dictionary = DefendingSystem.evaluate_standing_tackle(Vector2(1000, 680), Vector2.LEFT, def_attrs, 100.0, Vector2(1024, 680), Vector2.LEFT, car_attrs, false, Vector2(1018, 680), 0.0, false, cfg, bcfg)

	# Close front-on high-tackling challenge wins consistently across seeded trials
	var rng := RandomNumberGenerator.new()
	rng.seed = 113
	var wins: int = 0
	for _i in range(20):
		var r: Dictionary = DefendingSystem.evaluate_standing_tackle(Vector2(1000, 680), Vector2.RIGHT, def_attrs, 100.0, Vector2(1022, 680), Vector2.LEFT, car_attrs, false, Vector2(1016, 680), 0.0, false, cfg, bcfg, rng)
		if str(r["outcome"]) == "won_clean" or str(r["outcome"]) == "deflected_loose":
			wins += 1

	_assert(str(far_res["outcome"]) == "whiff" and str(back_res["outcome"]) == "whiff", "Standing tackle requires range and facing arc (no magnetic ball steal)")
	_assert(wins >= 12, "Skilled standing tackle wins cleanly in close range (%d/20)" % wins)


func _test_14_sliding_tackles() -> void:
	print("-- 14. Sliding Tackles --")
	var cfg := FootballActionConfig.new()
	var bcfg := BallPhysicsConfig.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 114
	var def_attrs: Dictionary = {"tackling": 82, "pace": 78, "strength": 76, "agility": 72, "decisions": 75}
	var car_attrs: Dictionary = {"dribbling": 52, "agility": 54, "strength": 54}

	# Sliding reach covers 54 units forward (beyond standing tackle range 42)
	var r: Dictionary = DefendingSystem.evaluate_sliding_tackle(Vector2(1000, 680), Vector2.RIGHT, def_attrs, 90.0, Vector2(1054, 680), Vector2.RIGHT, car_attrs, false, Vector2(1050, 680), 0.0, false, cfg, bcfg, rng)
	_assert(float(r["slide_speed"]) > 290.0 and float(r["slide_duration"]) > 0.2 and float(r["recovery_delay"]) > 0.3, "Sliding tackle commits forward momentum, duration, and recovery delay")
	_assert(str(r["outcome"]) != "whiff" and float(r["foul_risk"]) > 0.30, "Sliding tackle reaches extended forward corridor and records foul-risk metadata (outcome=%s, foul_risk=%.2f)" % [str(r["outcome"]), float(r["foul_risk"])])


func _test_15_interception() -> void:
	print("-- 15. Interception --")
	var cfg := FootballActionConfig.new()
	var bcfg := BallPhysicsConfig.new()
	var elite_def: Dictionary = {"interceptions": 92, "decisions": 88, "positioning": 86, "agility": 84, "first_touch": 82}
	var weak_def: Dictionary = {"interceptions": 32, "decisions": 35, "positioning": 35, "agility": 38, "first_touch": 35}

	# Far defender outside reach cannot magnetically intercept
	var far_eval: Dictionary = InterceptionSystem.evaluate_passing_lane_interception(Vector2(1200, 790), Vector2.ZERO, Vector2.UP, elite_def, Vector2(1150, 680), Vector2(400, 0), 0.0, cfg, bcfg)
	# Overhead lofted pass clears defender
	var high_eval: Dictionary = InterceptionSystem.evaluate_passing_lane_interception(Vector2(1180, 686), Vector2.ZERO, Vector2.LEFT, elite_def, Vector2(1155, 680), Vector2(360, 0), 75.0, cfg, bcfg)

	var rng_e := RandomNumberGenerator.new()
	rng_e.seed = 115
	var rng_w := RandomNumberGenerator.new()
	rng_w.seed = 115
	var e_hits: int = 0
	var w_hits: int = 0
	for _i in range(25):
		var re: Dictionary = InterceptionSystem.evaluate_passing_lane_interception(Vector2(1182, 686), Vector2(0, -120), Vector2.LEFT, elite_def, Vector2(1158, 680), Vector2(360, 0), 0.0, cfg, bcfg, rng_e)
		var rw: Dictionary = InterceptionSystem.evaluate_passing_lane_interception(Vector2(1182, 686), Vector2(0, 120), Vector2.RIGHT, weak_def, Vector2(1158, 680), Vector2(360, 0), 0.0, cfg, bcfg, rng_w)
		if bool(re["intercepted"]):
			e_hits += 1
		if bool(rw["intercepted"]):
			w_hits += 1

	_assert(not bool(far_eval["intercepted"]) and not bool(high_eval["intercepted"]), "Interception respects reach & aerial clearance (no magnetic steals)")
	_assert(e_hits > w_hits + 5, "High interceptions + anticipation + facing ball beats low skill facing away (%d vs %d)" % [e_hits, w_hits])


func _test_16_shoulder_challenges() -> void:
	print("-- 16. Shoulder Challenges (Multi-Attribute Balance) --")
	var cfg := FootballActionConfig.new()
	# Agile, quick, composed player with moderate strength vs sluggish strong player with low stamina
	var agile_ch: Dictionary = {"strength": 66, "agility": 92, "pace": 90, "tackling": 84, "composure": 85}
	var sluggish_ca: Dictionary = {"strength": 78, "agility": 36, "pace": 40, "dribbling": 42, "composure": 40}

	var res: Dictionary = PhysicalDuelSystem.resolve_shoulder_challenge(
		Vector2(1000, 680), Vector2(210, 0), agile_ch, 95.0,
		Vector2(1022, 680), Vector2(140, 0), sluggish_ca, 25.0,
		false, cfg
	)
	_assert(bool(res.get("ok", false)) and float(res["challenger_win_prob"]) > 0.55, "Agility/pace/stamina/technique overcome raw strength alone (win_prob=%.2f)" % float(res["challenger_win_prob"]))
	_assert((res["carrier_push_vel"] as Vector2).length() > 40.0 and float(res["challenger_stun"]) > 0.0, "Shoulder challenge outputs physical push impulses and recovery timers")


func _test_17_shielding_contests() -> void:
	print("-- 17. Shielding Contests --")
	var cfg := FootballActionConfig.new()
	var ca_attrs: Dictionary = {"strength": 76, "agility": 74, "dribbling": 78, "composure": 75}
	var ch_attrs: Dictionary = {"strength": 70, "tackling": 70, "agility": 68, "decisions": 68}

	# Challenger behind carrier's back vs in front of carrier
	var behind: Dictionary = PhysicalDuelSystem.resolve_shielding_contest(Vector2(980, 680), ch_attrs, 80.0, Vector2(1004, 680), Vector2.RIGHT, ca_attrs, 85.0, cfg)
	var front: Dictionary = PhysicalDuelSystem.resolve_shielding_contest(Vector2(1028, 680), ch_attrs, 80.0, Vector2(1004, 680), Vector2.RIGHT, ca_attrs, 85.0, cfg)
	_assert(bool(behind["ok"]) and float(behind["protect_prob"]) > float(front["protect_prob"]) + 0.08, "Shielding with back to defender yields higher ball protection (%.2f vs %.2f)" % [float(behind["protect_prob"]), float(front["protect_prob"])])


func _test_18_loose_ball_contests() -> void:
	print("-- 18. Loose-Ball Contests --")
	var cfg := FootballActionConfig.new()
	var bcfg := BallPhysicsConfig.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 118

	var p_close := _make_actor(Vector2(1010, 680), 0, 1, "CM")
	p_close.player_data.pace = 82
	p_close.player_data.agility = 84
	p_close.facing_dir = Vector2.RIGHT
	var p_far := _make_actor(Vector2(1046, 680), 1, -1, "CM")
	p_far.facing_dir = Vector2.RIGHT # facing away!

	var t_close: float = BallContestSystem.estimate_arrival_time(p_close.position, Vector2(150, 0), p_close.facing_dir, Vector2(1024, 680), Vector2.ZERO, 82, 84)
	var t_far: float = BallContestSystem.estimate_arrival_time(p_far.position, Vector2.ZERO, p_far.facing_dir, Vector2(1024, 680), Vector2.ZERO, 55, 55)
	_assert(t_close < t_far, "Arrival-time estimator favors closer, faster, properly oriented player (%.3fs vs %.3fs)" % [t_close, t_far])

	var res: Dictionary = BallContestSystem.resolve_loose_ball_contest([p_close, p_far], Vector2(1024, 680), Vector2.ZERO, 0.0, null, null, false, 0.0, cfg, bcfg, rng)
	_assert(str(res["outcome"]) == "winner" and res["winner"] == p_close, "Loose-ball contest awards single physical winner without teleportation")
	_free_all([p_close, p_far])


func _test_19_stamina_interaction() -> void:
	print("-- 19. Stamina Interaction --")
	var sys := FootballActionSystem.new()
	var p := _make_actor(Vector2(1000, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = p.position + Vector2(16, 0)
	ball.owner_player = p

	var before_sta: float = p.match_stamina
	sys.execute_shoot(p, ball, [], Vector2.RIGHT, 0.75, true, false)
	var after_shot: float = p.match_stamina
	sys.reset()
	ball.owner_player = null
	sys.execute_sliding_tackle(p, ball, Vector2.RIGHT)
	var after_slide: float = p.match_stamina

	_assert(after_shot < before_sta and after_slide < after_shot - 4.0, "Power shot and sliding tackle consume appropriate stamina (100 -> %.1f -> %.1f)" % [after_shot, after_slide])
	_free_all([p, ball])


func _test_20_ai_action_execution() -> void:
	print("-- 20. AI Action Execution Shared System --")
	var sys := FootballActionSystem.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 120
	var ai_att := _make_actor(Vector2(2000, 680), 1, -1, "ST")
	var ai_mate := _make_actor(Vector2(1740, 640), 1, -1, "CAM")
	var ball := MockBall.new()
	ball.position = ai_att.position + Vector2(-16, 0)
	ball.owner_player = ai_att

	var pass_res: Dictionary = sys.execute_pass(ai_att, ball, [ai_att, ai_mate], [], Vector2.LEFT, 0.25, false, -1, rng)
	_assert(bool(pass_res.get("ok", false)) and (pass_res["trajectory"]["velocity"] as Vector2).x < -200.0, "AI executes pass cleanly through shared FootballActionSystem")
	_free_all([ai_att, ai_mate, ball])


func _test_21_user_action_execution() -> void:
	print("-- 21. User Input Charge & Contextual Modifiers --")
	var inp := MatchInput.new()
	inp.start_virtual_shoot_charge()
	inp._process(0.55) # charge 0.55 / 0.85 ~= 0.647
	_assert(inp.is_charging_shoot() and inp.get_active_charge_ratio() > 0.60, "MatchInput tracks live shoot charge ratio accurately (%.2f)" % inp.get_active_charge_ratio())
	inp.release_virtual_shoot_charge()
	_assert(inp.consume_shoot() and inp.get_last_shoot_charge() > 0.60, "Releasing charged shoot buffers shot with captured charge ratio")

	inp.set_virtual_shield(true)
	_assert(inp.is_finesse_modifier(), "Holding shield modifier activates contextual finesse modifier")
	inp.clear_buffers()
	_assert(not inp.is_charging_shoot() and not inp.is_finesse_modifier(), "clear_buffers resets charge and modifier state")
	inp.free()


func _test_22_cooldown_and_validation() -> void:
	print("-- 22. Cooldown & Action Validation --")
	var sys := FootballActionSystem.new()
	var p := _make_actor(Vector2(1000, 680), 0, 1, "CM")
	var mate := _make_actor(Vector2(1200, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = p.position + Vector2(16, 0)
	ball.owner_player = p

	var r1: Dictionary = sys.execute_pass(p, ball, [p, mate], [], Vector2.RIGHT, 0.1, false)
	var r2: Dictionary = sys.execute_pass(p, ball, [p, mate], [], Vector2.RIGHT, 0.1, false)
	_assert(bool(r1["ok"]) and not bool(r2["ok"]) and str(r2["reason"]) == "on_cooldown", "Immediate repeat pass rejected by cooldown guard")

	for _t in range(6):
		sys.tick_cooldowns(0.05)
	p.stun_timer = 0.25
	var r3: Dictionary = sys.execute_pass(p, ball, [p, mate], [], Vector2.RIGHT, 0.1, false)
	_assert(not bool(r3["ok"]) and str(r3["reason"]) == "actor_stunned", "Stunned player blocked by action validation")

	p.stun_timer = 0.0
	var r4: Dictionary = sys.execute_pass(p, ball, [p, mate], [], Vector2.RIGHT, 0.1, false)
	_assert(bool(r4["ok"]), "Action succeeds cleanly once cooldown expires and stun clears")
	_free_all([p, mate, ball])


func _test_23_possession_consistency() -> void:
	print("-- 23. Possession Consistency --")
	var sys := FootballActionSystem.new()
	var p_home := _make_actor(Vector2(1000, 680), 0, 1, "CM")
	var p_away := _make_actor(Vector2(1022, 680), 1, -1, "CM")
	var ball := MockBall.new()
	ball.position = Vector2(1012, 680)
	ball.owner_player = p_home

	# Teammate cannot tackle own carrier
	var mate := _make_actor(Vector2(1010, 690), 0, 1, "CDM")
	var own_tackle: Dictionary = sys.execute_standing_tackle(mate, ball)
	_assert(not bool(own_tackle["ok"]) and str(own_tackle["reason"]) == "teammate_owns_ball", "Teammate cannot tackle own ball carrier")

	# Loose-ball contest selects at most one winner (never dual ownership)
	ball.owner_player = null
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var step_res: Dictionary = sys.step_match_actions([p_home, p_away, mate], ball, 0.016, rng)
	var c_dict: Dictionary = step_res.get("contest", {}) as Dictionary
	var single_winner_or_ricochet: bool = (str(c_dict.get("outcome", "")) == "winner" and c_dict.get("winner") != null) or str(c_dict.get("outcome", "")) == "contested_ricochet"
	_assert(single_winner_or_ricochet, "Loose-ball contest resolves cleanly to single winner or ricochet")
	_free_all([p_home, p_away, mate, ball])


func _test_24_deterministic_behavior() -> void:
	print("-- 24. Deterministic Behavior --")
	var sys_a := FootballActionSystem.new()
	var sys_b := FootballActionSystem.new()
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 424242
	rng_b.seed = 424242

	var a1 := _make_actor(Vector2(1960, 640), 0, 1, "ST")
	var b1 := _make_actor(Vector2(1960, 640), 0, 1, "ST")
	var opp_a := _make_actor(Vector2(1982, 646), 1, -1, "CB")
	var opp_b := _make_actor(Vector2(1982, 646), 1, -1, "CB")
	var ball_a := MockBall.new()
	var ball_b := MockBall.new()
	ball_a.position = a1.position + Vector2(16, 0)
	ball_b.position = b1.position + Vector2(16, 0)
	ball_a.owner_player = a1
	ball_b.owner_player = b1

	var sa: Dictionary = sys_a.execute_shoot(a1, ball_a, [opp_a], Vector2(1, 0.2).normalized(), 0.65, false, true, -1, rng_a)
	var sb: Dictionary = sys_b.execute_shoot(b1, ball_b, [opp_b], Vector2(1, 0.2).normalized(), 0.65, false, true, -1, rng_b)
	var da: Dictionary = sys_a.execute_shoulder_challenge(opp_a, a1, rng_a)
	var db: Dictionary = sys_b.execute_shoulder_challenge(opp_b, b1, rng_b)

	_assert(sa["trajectory"]["velocity"] == sb["trajectory"]["velocity"] and sa["trajectory"]["spin"] == sb["trajectory"]["spin"], "Seeded shooting produces bit-identical velocity and spin")
	_assert(da["winner"] == db["winner"] and da["challenger_win_prob"] == db["challenger_win_prob"], "Seeded physical duels produce bit-identical outcomes")
	_free_all([a1, b1, opp_a, opp_b, ball_a, ball_b])


func _test_25_numerical_stability() -> void:
	print("-- 25. Numerical Stability --")
	var sys := FootballActionSystem.new()
	var p := _make_actor(Vector2(1000, 680), 0, 1, "ST")
	var ball := MockBall.new()
	ball.position = p.position + Vector2(16, 0)
	ball.owner_player = p
	p.velocity = Vector2(NAN, INF)
	p.facing_dir = Vector2.ZERO

	sys.tick_cooldowns(-1.0)
	sys.tick_cooldowns(NAN)
	sys.tick_cooldowns(99.0)

	var res_p: Dictionary = sys.execute_pass(p, ball, [p], [], Vector2(NAN, INF), 99.0, false)
	sys.reset()
	var res_s: Dictionary = sys.execute_shoot(p, ball, [], Vector2.ZERO, -5.0, true, true)

	var pv: Vector2 = res_p["trajectory"]["velocity"] as Vector2
	var sv: Vector2 = res_s["trajectory"]["velocity"] as Vector2
	var finite_p: bool = not (is_nan(pv.x) or is_nan(pv.y) or is_inf(pv.x) or is_inf(pv.y)) and pv.length() <= ball.config.max_horizontal_speed + 0.1
	var finite_s: bool = not (is_nan(sv.x) or is_nan(sv.y) or is_inf(sv.x) or is_inf(sv.y)) and sv.length() <= ball.config.max_horizontal_speed + 0.1
	_assert(finite_p and finite_s, "Extreme/NaN/Inf inputs remain strictly finite and speed-capped")
	_free_all([p, ball])
